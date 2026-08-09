// Service backing the moderator-side application review queue.
//
// Reads the top-level `applications` collection written by
// `ApplicationService.submit(...)`. Exposes a small set of write
// helpers that respect the moderator's restricted field set:
//
//   - setDocumentStatus  (verified / rejected / flagged per doc type)
//   - setModerationNote  (free-form note attached to the application)
//   - requestAdminReview (escalate to admin for final approval)
//
// Admin-only fields (status: APPROVED/REJECTED, verifiedBy, verifiedAt)
// are NOT writable from here — admins handle those via the admin
// console or the `approveApplication` Cloud Function.
//
// Each document also exposes `moderatorDocStatus` and `moderatorDocNote`
// sub-keys stored on the application document so the user's view of
// progress and the moderator's view of review state stay independent.
//
// All write methods are routed through the `verifyApplication` /
// `verifyDocument` Cloud Functions (see `functions/index.js`) so the
// firestore rules do not need to hand moderators direct write access to
// /applications/{id}. The functions also emit audit log entries and
// push notifications to the applicant.
//
// `escalatedToAdmin` and `moderationNote` are still written directly
// through Firestore because they ride on the application document that
// the applicant owns — the user's own update rule grants the owner
// write access. We model them with a Cloud Function-shaped update so
// the writes stay small and consistent.

library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/document_model.dart';
import '../../services/admin_cloud_functions.dart';

/// Lifecycle states written by the user side via [ApplicationService].
/// Moderators do NOT change these values directly.
const List<String> kUserStatuses = <String>[
  'IN_PROGRESS',
  'SUBMITTED',
  'AWAITING_REVIEW',
  'RESULT_DECIDED',
];

/// Statuses a moderator can stamp onto each document of an application.
enum DocumentReviewStatus { pending, verified, flagged, rejected }

extension DocumentReviewStatusX on DocumentReviewStatus {
  String get id {
    switch (this) {
      case DocumentReviewStatus.pending:
        return 'pending';
      case DocumentReviewStatus.verified:
        return 'verified';
      case DocumentReviewStatus.flagged:
        return 'flagged';
      case DocumentReviewStatus.rejected:
        return 'rejected';
    }
  }

  String get label {
    switch (this) {
      case DocumentReviewStatus.pending:
        return 'Pending';
      case DocumentReviewStatus.verified:
        return 'Verified';
      case DocumentReviewStatus.flagged:
        return 'Flagged';
      case DocumentReviewStatus.rejected:
        return 'Rejected';
    }
  }

  static DocumentReviewStatus fromId(String? id) {
    switch (id) {
      case 'verified':
        return DocumentReviewStatus.verified;
      case 'flagged':
        return DocumentReviewStatus.flagged;
      case 'rejected':
        return DocumentReviewStatus.rejected;
      default:
        return DocumentReviewStatus.pending;
    }
  }
}

/// High-level filters for the application queue.
enum ApplicationQueueFilter { all, inProgress, submitted, escalated }

extension ApplicationQueueFilterX on ApplicationQueueFilter {
  String get label {
    switch (this) {
      case ApplicationQueueFilter.all:
        return 'All';
      case ApplicationQueueFilter.inProgress:
        return 'In progress';
      case ApplicationQueueFilter.submitted:
        return 'Submitted';
      case ApplicationQueueFilter.escalated:
        return 'Escalated';
    }
  }
}

/// Snapshot of a single document row inside the application review panel.
class ApplicationDocumentReview {
  const ApplicationDocumentReview({
    required this.type,
    required this.status,
    required this.note,
  });

  final DocumentType type;
  final DocumentReviewStatus status;
  final String note;

  factory ApplicationDocumentReview.fromMap(
      DocumentType type, Map<String, dynamic>? data) {
    if (data == null) {
      return ApplicationDocumentReview(
        type: type,
        status: DocumentReviewStatus.pending,
        note: '',
      );
    }
    return ApplicationDocumentReview(
      type: type,
      status: DocumentReviewStatusX.fromId(data['status'] as String?),
      note: (data['note'] as String?) ?? '',
    );
  }

  ApplicationDocumentReview copyWith({
    DocumentReviewStatus? status,
    String? note,
  }) {
    return ApplicationDocumentReview(
      type: type,
      status: status ?? this.status,
      note: note ?? this.note,
    );
  }
}

/// One row in the application review queue.
class ApplicationModerationRow {
  const ApplicationModerationRow({
    required this.id,
    required this.userId,
    required this.scholarshipId,
    required this.scholarshipTitle,
    required this.university,
    required this.country,
    required this.deadline,
    required this.status,
    required this.progress,
    required this.moderationNote,
    required this.escalatedToAdmin,
    required this.documents,
    required this.appliedAt,
    required this.lastUpdated,
  });

  final String id;
  final String userId;
  final String scholarshipId;
  final String scholarshipTitle;
  final String university;
  final String country;
  final DateTime? deadline;
  final String status;
  final int progress;
  final String moderationNote;
  final bool escalatedToAdmin;
  final List<ApplicationDocumentReview> documents;
  final DateTime? appliedAt;
  final DateTime? lastUpdated;

  factory ApplicationModerationRow.fromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> d = doc.data() ?? <String, dynamic>{};
    final Map<String, dynamic> reviewMap = <String, dynamic>{
      ...Map<String, dynamic>.from(d['userChecklist'] ?? const {}),
      ...Map<String, dynamic>.from(d['moderatorDocs'] ?? const {}),
    };
    final List<ApplicationDocumentReview> docs = <ApplicationDocumentReview>[];
    for (final DocumentType type in DocumentType.values) {
      docs.add(ApplicationDocumentReview.fromMap(
        type,
        Map<String, dynamic>.from(reviewMap[type.firestoreId] ?? const {}),
      ));
    }
    return ApplicationModerationRow(
      id: doc.id,
      userId: (d['userId'] ?? '') as String,
      scholarshipId: (d['scholarshipId'] ?? '') as String,
      scholarshipTitle:
          (d['scholarshipTitle'] ?? d['title'] ?? 'Untitled') as String,
      university: (d['university'] ?? '—') as String,
      country: (d['country'] ?? '—') as String,
      deadline: ApplicationModerationService._asDate(d['deadline']),
      status: (d['status'] ?? 'IN_PROGRESS') as String,
      progress: ((d['progress'] as num?) ?? 0).toInt(),
      moderationNote: (d['moderationNote'] ?? '') as String,
      escalatedToAdmin: d['escalatedToAdmin'] == true,
      documents: docs,
      appliedAt: ApplicationModerationService._asDate(d['appliedDate']),
      lastUpdated: ApplicationModerationService._asDate(d['lastUpdated']),
    );
  }

  int get verifiedCount => documents
      .where((doc) => doc.status == DocumentReviewStatus.verified)
      .length;
  int get totalDocs => documents.length;

  /// True if every document has been verified.
  bool get fullyVerified =>
      documents.isNotEmpty &&
      documents.every((doc) => doc.status == DocumentReviewStatus.verified);

  /// True if any document is rejected or flagged — needs admin attention.
  bool get hasIssues => documents.any((doc) =>
      doc.status == DocumentReviewStatus.rejected ||
      doc.status == DocumentReviewStatus.flagged);
}

class ApplicationModerationService {
  ApplicationModerationService._();
  static final ApplicationModerationService instance =
      ApplicationModerationService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AdminCloudFunctions _functions = AdminCloudFunctions.instance;

  /// Live stream of the application review queue.
  ///
  /// Filters narrow the result set; an empty [query] matches the user's
  /// search field over scholarship title + university + country + userId.
  ///
  /// The stream merges the top-level `/applications` subscription with
  /// a `collectionGroup('applications')` read so legacy mirror-only
  /// applications (which never reached the top-level queue) still show
  /// up. The Firestore rules already grant moderators read access to
  /// both paths. Filtering and ordering happen client-side so the
  /// underlying queries stay simple and don't require composite
  /// indexes that aren't provisioned in `firestore.indexes.json`.
  ///
  /// Note: the previous implementation added
  /// `orderBy('lastUpdated', descending: true).limit(200)`, which requires
  /// a composite (or single-field `lastUpdated DESC`) index that isn't
  /// provisioned in `firestore.indexes.json`. Without that index Firestore
  /// raises `failed-precondition` and the moderator review queue sticks at
  /// "Loading queue…" forever. We therefore leave ordering to the client
  /// (see [_applyClientSort]) and only impose the per-filter `where` clauses
  /// above, all of which are covered by their respective indexes (or by the
  /// implicit `__name__` index when no `where` is supplied).
  Stream<List<ApplicationModerationRow>> watch({
    ApplicationQueueFilter filter = ApplicationQueueFilter.all,
    String query = '',
  }) {
    final topStream = _db.collection('applications').snapshots();
    final groupStream = _db.collectionGroup('applications').snapshots();
    QuerySnapshot<Map<String, dynamic>>? lastTop;
    QuerySnapshot<Map<String, dynamic>>? lastGroup;
    late StreamController<List<ApplicationModerationRow>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? topSub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? groupSub;
    var cancelled = false;

    void emit() {
      if (cancelled) return;
      final topDocs = lastTop?.docs ??
          const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      final groupDocs = lastGroup?.docs ??
          const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      final topIds = topDocs.map((d) => d.id).toSet();
      final merged = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
        for (final doc in topDocs) doc.id: doc,
        for (final doc in groupDocs)
          if (!topIds.contains(doc.id)) doc.id: doc,
      };
      final allRows = merged.values
          .map(ApplicationModerationRow.fromDoc)
          .toList();
      final filtered = _applyFilter(allRows, filter)
          .where((row) => _matchesQuery(row, query))
          .toList();
      _applyClientSort(filtered);
      // ignore: avoid_print
      print('[ApplicationModerationService] watch($filter) -> '
          '${filtered.length} rows (top=${topDocs.length}, '
          'group=${groupDocs.length}, merged=${merged.length})');
      controller.add(filtered);
    }

    void cancelAll() {
      if (cancelled) return;
      cancelled = true;
      topSub?.cancel();
      groupSub?.cancel();
    }

    controller = StreamController<List<ApplicationModerationRow>>(
      onListen: () {
        topSub = topStream.listen(
          (event) {
            lastTop = event;
            emit();
          },
          onError: (Object error, StackTrace stackTrace) {
            // Top-level can fail with `permission-denied` if the
            // moderator's user doc is missing the `role` field. Keep
            // the collectionGroup subscription alive so the page still
            // renders from the per-user mirrors.
            controller.addError(error, stackTrace);
          },
          cancelOnError: false,
        );
        groupSub = groupStream.listen(
          (event) {
            lastGroup = event;
            emit();
          },
          onError: (Object error, StackTrace stackTrace) {
            controller.addError(error, stackTrace);
          },
          cancelOnError: false,
        );
      },
      onCancel: cancelAll,
    );
    return controller.stream;
  }

  /// Apply the selected filter to the merged row list. Runs client-side
  /// because the moderator view spans both top-level and per-user mirror
  /// sources, and the per-user mirror path does not have composite
  /// indexes covering the `where` clause.
  static List<ApplicationModerationRow> _applyFilter(
    List<ApplicationModerationRow> rows,
    ApplicationQueueFilter filter,
  ) {
    switch (filter) {
      case ApplicationQueueFilter.all:
        return rows;
      case ApplicationQueueFilter.inProgress:
        return rows.where((r) => r.status == 'IN_PROGRESS').toList();
      case ApplicationQueueFilter.submitted:
        return rows
            .where((r) =>
                r.status == 'SUBMITTED' || r.status == 'AWAITING_REVIEW')
            .toList();
      case ApplicationQueueFilter.escalated:
        return rows.where((r) => r.escalatedToAdmin).toList();
    }
  }

  /// Client-side sort: most recently updated first, falls back to the
  /// applied date when `lastUpdated` is missing. Keeps the moderator
  /// queue ordering identical to the admin's "Newest first" sort without
  /// requiring a Firestore composite index.
  static void _applyClientSort(List<ApplicationModerationRow> rows) {
    rows.sort((a, b) {
      final DateTime? ad = a.lastUpdated ?? a.appliedAt;
      final DateTime? bd = b.lastUpdated ?? b.appliedAt;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });
  }

  bool _matchesQuery(ApplicationModerationRow row, String query) {
    if (query.isEmpty) return true;
    final needle = query.toLowerCase();
    return row.scholarshipTitle.toLowerCase().contains(needle) ||
        row.university.toLowerCase().contains(needle) ||
        row.country.toLowerCase().contains(needle) ||
        row.userId.toLowerCase().contains(needle);
  }

  /// Stamp a moderator-side status onto a single document row.
  ///
  /// Routes through the `verifyDocument` Cloud Function so the
  /// privileged write on `users/{uid}/documents/{docId}` happens under
  /// the admin SDK and an audit log entry is recorded. The companion
  /// `moderatorDocs` mirror is then stamped onto the application
  /// document via `verifyApplication` so the review queue reflects the
  /// new state on the next snapshot.
  Future<void> setDocumentStatus({
    required String applicationId,
    required String userId,
    required String documentId,
    required DocumentReviewStatus status,
    required String moderatorUid,
    String? note,
  }) async {
    if (userId.isEmpty) {
      throw StateError('userId is required to verify a document.');
    }
    final docOk = await _functions.verifyDocument(
      userId: userId,
      documentId: documentId,
      status: status.id,
      note: note,
    );
    if (!docOk) {
      throw StateError('Document verification was rejected by the server.');
    }
    final appOk = await _functions.verifyApplication(
      applicationId: applicationId,
      // 'reviewing' is a no-op for the user-facing status, so the
      // student doesn't see a notification for an internal document
      // update. The function still writes the moderator-side mirror.
      status: 'reviewing',
      moderatorDocs: <String, Map<String, String>>{
        documentId: <String, String>{
          'status': status.id,
          'note': note ?? '',
        },
      },
    );
    if (!appOk) {
      throw StateError('Document mirror update was rejected by the server.');
    }
  }

  /// Persist a free-form moderation note on the application. Routes
  /// through `verifyApplication` so the privileged write happens under
  /// the admin SDK and an audit log entry is recorded. The status
  /// passes through as `reviewing` so the user isn't notified of an
  /// internal-only note.
  Future<void> setModerationNote({
    required String applicationId,
    required String note,
    required String moderatorUid,
  }) async {
    final ok = await _functions.verifyApplication(
      applicationId: applicationId,
      status: 'reviewing',
      moderationNote: note,
    );
    if (!ok) {
      throw StateError('Moderation note was rejected by the server.');
    }
  }

  /// Escalate an application for admin final approval. Sets the
  /// `escalatedToAdmin` flag and bumps status to AWAITING_REVIEW so
  /// admins see it in their queue. Routes through `verifyApplication`
  /// so the escalation write happens under the admin SDK.
  Future<void> requestAdminReview({
    required String applicationId,
    required String moderatorUid,
    String? note,
  }) async {
    final ok = await _functions.verifyApplication(
      applicationId: applicationId,
      status: 'reviewing',
      escalatedToAdmin: true,
      escalationNote: note,
    );
    if (!ok) {
      throw StateError('Escalation was rejected by the server.');
    }
  }

  static DateTime? _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.tryParse('${value ?? ''}');
  }
}
