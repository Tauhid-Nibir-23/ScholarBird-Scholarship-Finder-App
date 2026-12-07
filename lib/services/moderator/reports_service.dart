/// Firestore-side helpers for the moderator. Wraps the
/// `content_reports` collection and exposes the small set of reads the
/// moderator UI needs.
///
/// All status / resolution / assignment writes are funnelled through the
/// `moderationApplyAction` / `moderationAssignReport` /
/// `moderationReferToAdmin` Cloud Functions (see `functions/index.js`)
/// so the audit trail stays authoritative. The user-facing "file a
/// report" path is the only write the client performs directly
/// (rules-validated).
library;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../models/moderation/content_report.dart';
import '../../models/moderation/report_content_type.dart';
import '../../models/moderation/report_priority.dart';
import '../../models/moderation/report_reason.dart';
import '../../models/moderation/report_status.dart';
import 'moderation_action_runner.dart';

class ReportsService {
  ReportsService._();
  static final ReportsService instance = ReportsService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static const String collection = 'content_reports';

  String? get _currentUid => _auth.currentUser?.uid;

  /// Live stream of every report, ordered by priority ascending then
  /// createdAt descending — i.e. the queue the moderator sees.
  Stream<List<ContentReport>> watchQueue({int? limit}) {
    final query = _db
        .collection(collection)
        .orderBy('priority')
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200);
    return query.snapshots().map(
          (snap) => snap.docs.map(ContentReport.fromDoc).toList(growable: false),
        );
  }

  /// Live stream of reports filtered by status. Used by the Reports
  /// page tab strip.
  Stream<List<ContentReport>> watchByStatus(
    ReportStatus status, {
    int? limit,
  }) {
    final query = _db
        .collection(collection)
        .where('status', isEqualTo: status.id)
        .orderBy('priority')
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200);
    return query.snapshots().map(
          (snap) => snap.docs.map(ContentReport.fromDoc).toList(growable: false),
        );
  }

  /// Live stream filtered by content type. Used by the per-tab
  /// drill-downs ("Scholarships", "Mentors", "Community"…).
  Stream<List<ContentReport>> watchByType(
    ReportContentType type, {
    int? limit,
  }) {
    final query = _db
        .collection(collection)
        .where('contentType', isEqualTo: type.id)
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200);
    return query.snapshots().map(
          (snap) => snap.docs.map(ContentReport.fromDoc).toList(growable: false),
        );
  }

  /// Stream of reports currently assigned to the logged-in moderator.
  Stream<List<ContentReport>> watchAssignedTo(String uid, {int? limit}) {
    final query = _db
        .collection(collection)
        .where('assignedTo', isEqualTo: uid)
        .orderBy('updatedAt', descending: true)
        .limit(limit ?? 200);
    return query.snapshots().map(
          (snap) => snap.docs.map(ContentReport.fromDoc).toList(growable: false),
        );
  }

  /// Stream of reports filed by the current user (used by the
  /// user-facing "My reports" list as well as moderator self-reports).
  Stream<List<ContentReport>> watchByReporter(String uid, {int? limit}) {
    final query = _db
        .collection(collection)
        .where('reporterId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200);
    return query.snapshots().map(
          (snap) => snap.docs.map(ContentReport.fromDoc).toList(growable: false),
        );
  }

  /// One-shot fetch used by the report detail page.
  Future<ContentReport?> fetch(String reportId) async {
    final doc = await _db.collection(collection).doc(reportId).get();
    if (!doc.exists) return null;
    return ContentReport.fromDoc(doc);
  }

  /// Stream of a single report — useful for the detail dialog so it
  /// updates after the Cloud Function writes back.
  Stream<ContentReport?> watchSingle(String reportId) {
    return _db
        .collection(collection)
        .doc(reportId)
        .snapshots()
        .map((doc) => doc.exists ? ContentReport.fromDoc(doc) : null);
  }

  /// File a brand-new report from the user-facing
  /// [ReportContentDialog]. The Firestore rules enforce that the
  /// reporterId equals the caller's uid and that the report starts in
  /// the `open` state.
  Future<String> submitUserReport({
    required ReportContentType contentType,
    String? contentId,
    required ReportReason reason,
    required String description,
    ReportPriority? priority,
  }) async {
    final uid = _currentUid;
    if (uid == null) {
      throw StateError('You must be signed in to file a report.');
    }
    final doc = _db.collection(collection).doc();
    final report = ContentReport(
      id: doc.id,
      reporterId: uid,
      contentType: contentType,
      contentId: contentId,
      reason: reason,
      description: description,
      createdAt: DateTime.now(),
      status: ReportStatus.open,
      priority: priority ?? ReportPriority.medium,
    );
    await doc.set(report.toCreateMap());
    return doc.id;
  }

  /// Apply a moderator action by calling the `moderationApplyAction`
  /// Cloud Function. The function performs the Firestore update plus
  /// the audit-log entry. Throws on any permission or validation
  /// failure.
  Future<void> applyAction({
    required String reportId,
    required ModerationAction action,
  }) {
    return _callFunction('moderationApplyAction', {
      'reportId': reportId,
      'targetStatus': action.targetStatus.id,
      'resolution': action.resolution?.id,
      'priority': action.priority?.id,
      'notes': action.notes,
      'assignToSelf': action.assignToSelf,
    });
  }

  /// Assign (or unassign) a report via the `moderationAssignReport`
  /// Cloud Function.
  Future<void> assign({
    required String reportId,
    String? assigneeUid,
  }) {
    return _callFunction('moderationAssignReport', {
      'reportId': reportId,
      'assigneeUid': assigneeUid,
    });
  }

  /// Escalate a report to the admin queue. This is sugar for
  /// [applyAction] with [ReportStatus.awaitingAdmin].
  Future<void> referToAdmin({
    required String reportId,
    String? notes,
  }) {
    return _callFunction('moderationReferToAdmin', {
      'reportId': reportId,
      'notes': notes,
    });
  }

  /// POST against the Cloud Function HTTPS endpoint, attaching the
  /// caller's Firebase Auth ID token. We avoid the optional
  /// `firebase_functions` SDK so this app stays lean; the function
  /// itself lives in `functions/index.js`.
  Future<void> _callFunction(String name, Map<String, dynamic> body) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('You must be signed in to perform this action.');
    }
    final token = await user.getIdToken();
    final projectId = _db.app.options.projectId;
    const region = 'us-central1';
    final uri = Uri.parse(
      'https://$region-$projectId.cloudfunctions.net/$name',
    );
    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Cloud Function $name failed (${response.statusCode}): '
        '${response.body}',
      );
    }
  }

  /// Lightweight counters for the moderator dashboard. The Cloud
  /// Functions server-side compute real counts; on the client we just
  /// read the per-status counts from the documents themselves.
  Future<ReportCounts> counts() async {
    final snap = await _db.collection(collection).get();
    final counts = ReportCounts.empty();
    for (final doc in snap.docs) {
      final data = doc.data();
      final status = ReportStatus.fromId(data['status']?.toString());
      final priority = ReportPriority.fromId(data['priority']?.toString());
      counts.add(status, priority);
    }
    return counts;
  }
}

class ReportCounts {
  ReportCounts({
    required this.total,
    required this.open,
    required this.inReview,
    required this.awaitingAdmin,
    required this.resolved,
    required this.dismissed,
    required this.urgent,
    required this.high,
  });

  factory ReportCounts.empty() => ReportCounts(
        total: 0,
        open: 0,
        inReview: 0,
        awaitingAdmin: 0,
        resolved: 0,
        dismissed: 0,
        urgent: 0,
        high: 0,
      );

  int total;
  int open;
  int inReview;
  int awaitingAdmin;
  int resolved;
  int dismissed;
  int urgent;
  int high;

  void add(ReportStatus status, ReportPriority priority) {
    total += 1;
    switch (status) {
      case ReportStatus.open:
        open += 1;
        break;
      case ReportStatus.inReview:
        inReview += 1;
        break;
      case ReportStatus.awaitingAdmin:
        awaitingAdmin += 1;
        break;
      case ReportStatus.resolved:
        resolved += 1;
        break;
      case ReportStatus.dismissed:
        dismissed += 1;
        break;
    }
    if (priority == ReportPriority.urgent) urgent += 1;
    if (priority == ReportPriority.high) high += 1;
  }
}
