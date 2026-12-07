/// Firestore-backed moderation report.
///
/// Stored at `content_reports/{reportId}`.
///
/// Fields written by the user when they file a report:
///   - reporterId         : String  (the user who filed it)
///   - contentType        : String  (ReportContentType.id)
///   - contentId          : String? (Firestore doc id of the offending item,
///                                    null for community reports)
///   - reason             : String  (ReportReason.id)
///   - description        : String  (free-text, ≤ 500 chars)
///   - createdAt          : Timestamp
///
/// Fields written by the moderator side / Cloud Functions:
///   - status             : String  (ReportStatus.id)
///   - priority           : String  (ReportPriority.id)
///   - assignedTo         : String? (moderator uid)
///   - moderatorNotes     : String  (private notes)
///   - resolution         : String? (ReportResolution.id)
///   - resolvedAt         : Timestamp?
///   - resolvedBy         : String? (moderator uid)
///   - updatedAt          : Timestamp
///   - referredToAdmin    : bool
///   - referredAt         : Timestamp?
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import 'report_content_type.dart';
import 'report_priority.dart';
import 'report_reason.dart';
import 'report_resolution.dart';
import 'report_status.dart';

class ContentReport {
  ContentReport({
    required this.id,
    required this.reporterId,
    required this.contentType,
    this.contentId,
    required this.reason,
    required this.description,
    required this.createdAt,
    required this.status,
    required this.priority,
    this.assignedTo,
    this.moderatorNotes = '',
    this.resolution,
    this.resolvedAt,
    this.resolvedBy,
    this.referredToAdmin = false,
    this.referredAt,
    this.updatedAt,
  });

  final String id;
  final String reporterId;
  final ReportContentType contentType;
  final String? contentId;
  final ReportReason reason;
  final String description;
  final DateTime? createdAt;
  final ReportStatus status;
  final ReportPriority priority;
  final String? assignedTo;
  final String moderatorNotes;
  final ReportResolution? resolution;
  final DateTime? resolvedAt;
  final String? resolvedBy;
  final bool referredToAdmin;
  final DateTime? referredAt;
  final DateTime? updatedAt;

  bool get isOpen => status.isOpen;
  bool get isResolved => status == ReportStatus.resolved;
  bool get isDismissed => status == ReportStatus.dismissed;
  bool get isClosed => isResolved || isDismissed;
  bool get needsAdmin => status == ReportStatus.awaitingAdmin || referredToAdmin;
  bool get hasContentRef => contentId != null && contentId!.isNotEmpty;

  /// Display title for the offending item. Falls back to the raw id when
  /// no cached title is present.
  String get displayContentId =>
      hasContentRef ? contentId! : (contentType.label.toLowerCase());

  factory ContentReport.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return ContentReport.fromMap(doc.id, data);
  }

  factory ContentReport.fromMap(String id, Map<String, dynamic> map) {
    return ContentReport(
      id: id,
      reporterId: (map['reporterId'] ?? '').toString(),
      contentType: ReportContentType.fromId(map['contentType']?.toString()),
      contentId: map['contentId']?.toString(),
      reason: ReportReason.fromId(map['reason']?.toString()),
      description: (map['description'] ?? '').toString(),
      createdAt: _asDate(map['createdAt']),
      status: ReportStatus.fromId(map['status']?.toString()),
      priority: ReportPriority.fromId(map['priority']?.toString()),
      assignedTo: map['assignedTo']?.toString(),
      moderatorNotes: (map['moderatorNotes'] ?? '').toString(),
      resolution: map['resolution'] == null
          ? null
          : ReportResolution.fromId(map['resolution'].toString()),
      resolvedAt: _asDate(map['resolvedAt']),
      resolvedBy: map['resolvedBy']?.toString(),
      referredToAdmin: map['referredToAdmin'] == true,
      referredAt: _asDate(map['referredAt']),
      updatedAt: _asDate(map['updatedAt']),
    );
  }

  /// Map representation suitable for `setData` from a user reporting flow.
  /// Does NOT include moderator-only fields; those are written exclusively
  /// by the Cloud Function `moderationApplyAction`.
  Map<String, dynamic> toCreateMap() {
    return <String, dynamic>{
      'reporterId': reporterId,
      'contentType': contentType.id,
      'contentId': contentId,
      'reason': reason.id,
      'description': description,
      'status': ReportStatus.open.id,
      'priority': priority.id,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'referredToAdmin': false,
      'moderatorNotes': '',
      'assignedTo': null,
      'resolution': null,
      'resolvedAt': null,
      'resolvedBy': null,
      'referredAt': null,
    };
  }

  ContentReport copyWith({
    ReportStatus? status,
    ReportPriority? priority,
    String? assignedTo,
    bool clearAssignedTo = false,
    String? moderatorNotes,
    ReportResolution? resolution,
    bool clearResolution = false,
    DateTime? resolvedAt,
    String? resolvedBy,
    bool? referredToAdmin,
    DateTime? referredAt,
    DateTime? updatedAt,
  }) {
    return ContentReport(
      id: id,
      reporterId: reporterId,
      contentType: contentType,
      contentId: contentId,
      reason: reason,
      description: description,
      createdAt: createdAt,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      assignedTo:
          clearAssignedTo ? null : (assignedTo ?? this.assignedTo),
      moderatorNotes: moderatorNotes ?? this.moderatorNotes,
      resolution:
          clearResolution ? null : (resolution ?? this.resolution),
      resolvedAt: resolvedAt ?? this.resolvedAt,
      resolvedBy: resolvedBy ?? this.resolvedBy,
      referredToAdmin: referredToAdmin ?? this.referredToAdmin,
      referredAt: referredAt ?? this.referredAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static DateTime? _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}