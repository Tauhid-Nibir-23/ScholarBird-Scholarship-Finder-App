import 'package:meta/meta.dart';

/// Pure domain entities for ScholarBird content moderation & reports.

enum ReportContentType {
  scholarship('scholarship', 'Scholarship'),
  mentor('mentor', 'Mentor'),
  mentorPackage('mentor_package', 'Mentor package'),
  mentorReview('mentor_review', 'Mentor review'),
  community('community', 'Community'),
  reference('reference', 'Reference point'),
  user('user', 'User');

  const ReportContentType(this.id, this.label);

  final String id;
  final String label;

  bool get requiresContentRef => this != ReportContentType.community;

  static ReportContentType fromId(String? value) {
    for (final v in ReportContentType.values) {
      if (v.id == value) return v;
    }
    return ReportContentType.community;
  }
}

enum ReportPriority {
  low('low', 'Low', 3),
  medium('medium', 'Medium', 2),
  high('high', 'High', 1),
  urgent('urgent', 'Urgent', 0);

  const ReportPriority(this.id, this.label, this.sortWeight);

  final String id;
  final String label;
  final int sortWeight;

  static ReportPriority fromId(String? value) {
    for (final p in ReportPriority.values) {
      if (p.id == value) return p;
    }
    return ReportPriority.medium;
  }
}

enum ReportReason {
  spam('spam', 'Spam'),
  harassment('harassment', 'Harassment'),
  misinformation('misinformation', 'Misinformation'),
  inappropriate('inappropriate', 'Inappropriate content'),
  scam('scam', 'Scam / fraud'),
  impersonation('impersonation', 'Impersonation'),
  other('other', 'Other');

  const ReportReason(this.id, this.label);

  final String id;
  final String label;

  static ReportReason fromId(String? value) {
    for (final r in ReportReason.values) {
      if (r.id == value) return r;
    }
    return ReportReason.other;
  }
}

enum ReportResolution {
  noAction('no_action', 'No action'),
  contentHidden('content_hidden', 'Content hidden'),
  contentRemoved('content_removed', 'Content removed'),
  userWarned('user_warned', 'User warned'),
  userSuspended('user_suspended', 'User suspended'),
  referredToAdmin('referred_to_admin', 'Referred to admin');

  const ReportResolution(this.id, this.label);

  final String id;
  final String label;

  bool get touchesContent =>
      this == ReportResolution.contentHidden ||
      this == ReportResolution.contentRemoved;

  static ReportResolution fromId(String? value) {
    for (final r in ReportResolution.values) {
      if (r.id == value) return r;
    }
    return ReportResolution.noAction;
  }
}

enum ReportStatus {
  open('open', 'Open'),
  inReview('in_review', 'In review'),
  awaitingAdmin('awaiting_admin', 'Awaiting admin'),
  resolved('resolved', 'Resolved'),
  dismissed('dismissed', 'Dismissed');

  const ReportStatus(this.id, this.label);

  final String id;
  final String label;

  bool get isOpen =>
      this == ReportStatus.open ||
      this == ReportStatus.inReview ||
      this == ReportStatus.awaitingAdmin;

  static ReportStatus fromId(String? value) {
    for (final s in ReportStatus.values) {
      if (s.id == value) return s;
    }
    return ReportStatus.open;
  }
}

enum ModeratorGateState { signedOut, denied, moderator }

@immutable
class ContentReport {
  const ContentReport({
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
  bool get needsAdmin =>
      status == ReportStatus.awaitingAdmin || referredToAdmin;
  bool get hasContentRef => contentId != null && contentId!.isNotEmpty;
  String get displayContentId =>
      hasContentRef ? contentId! : contentType.label.toLowerCase();
}
