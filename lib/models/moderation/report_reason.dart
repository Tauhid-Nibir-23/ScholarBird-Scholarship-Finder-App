/// Why a piece of content was reported by a user.
///
/// The list is intentionally small. The `other` bucket is paired with the
/// free-text `description` field on [ContentReport].
library;

enum ReportReason {
  spam,
  harassment,
  misinformation,
  inappropriate,
  scam,
  impersonation,
  other;

  String get id {
    switch (this) {
      case ReportReason.spam:
        return 'spam';
      case ReportReason.harassment:
        return 'harassment';
      case ReportReason.misinformation:
        return 'misinformation';
      case ReportReason.inappropriate:
        return 'inappropriate';
      case ReportReason.scam:
        return 'scam';
      case ReportReason.impersonation:
        return 'impersonation';
      case ReportReason.other:
        return 'other';
    }
  }

  String get label {
    switch (this) {
      case ReportReason.spam:
        return 'Spam';
      case ReportReason.harassment:
        return 'Harassment';
      case ReportReason.misinformation:
        return 'Misinformation';
      case ReportReason.inappropriate:
        return 'Inappropriate content';
      case ReportReason.scam:
        return 'Scam / fraud';
      case ReportReason.impersonation:
        return 'Impersonation';
      case ReportReason.other:
        return 'Other';
    }
  }

  static ReportReason fromId(String? value) {
    for (final r in ReportReason.values) {
      if (r.id == value) return r;
    }
    return ReportReason.other;
  }
}