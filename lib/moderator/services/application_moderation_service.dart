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

  /// Live stream of the application review queue, ordered by most recent.
  /// Filters narrow the result set; an empty [query] matches the user's
  /// search field over scholarship title + university.
  Stream<List<ApplicationModerationRow>> watch({
    ApplicationQueueFilter filter = ApplicationQueueFilter.all,
    String query = '',
  }) {
    Query<Map<String, dynamic>> q = _db.collection('applications');
    switch (filter) {
      case ApplicationQueueFilter.inProgress:
        q = q.where('status', isEqualTo: 'IN_PROGRESS');
        break;
      case ApplicationQueueFilter.submitted:
        q = q
            .where('status', whereIn: <String>['SUBMITTED', 'AWAITING_REVIEW']);
        break;
      case ApplicationQueueFilter.escalated:
        q = q.where('escalatedToAdmin', isEqualTo: true);
        break;
      case ApplicationQueueFilter.all:
        break;
    }
    q = q.orderBy('lastUpdated', descending: true).limit(200);
    return q.snapshots().map((snapshot) {
      final rows = snapshot.docs
          .map(ApplicationModerationRow.fromDoc)
          .where((row) => _matchesQuery(row, query))
          .toList();
      return rows;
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
