/// Identifies which surface the report targets.
///
/// `community` is special: the community directory itself is static
/// (no Firestore-backed posts), so `community` reports cover topic-level
/// concerns and feeds straight into the moderator queue without any
/// document reference.
library;

enum ReportContentType {
  scholarship,
  mentor,
  mentorPackage,
  mentorReview,
  community,
  reference,
  user;

  String get id {
    switch (this) {
      case ReportContentType.scholarship:
        return 'scholarship';
      case ReportContentType.mentor:
        return 'mentor';
      case ReportContentType.mentorPackage:
        return 'mentor_package';
      case ReportContentType.mentorReview:
        return 'mentor_review';
      case ReportContentType.community:
        return 'community';
      case ReportContentType.reference:
        return 'reference';
      case ReportContentType.user:
        return 'user';
    }
  }

  String get label {
    switch (this) {
      case ReportContentType.scholarship:
        return 'Scholarship';
      case ReportContentType.mentor:
        return 'Mentor';
      case ReportContentType.mentorPackage:
        return 'Mentor package';
      case ReportContentType.mentorReview:
        return 'Mentor review';
      case ReportContentType.community:
        return 'Community';
      case ReportContentType.reference:
        return 'Reference point';
      case ReportContentType.user:
        return 'User';
    }
  }

  /// Whether the [ContentReport] should carry a Firestore `contentId`
  /// pointing at the offending document. Community reports have no
  /// backing document so this returns `false` there.
  bool get requiresContentRef => this != ReportContentType.community;

  static ReportContentType fromId(String? value) {
    for (final t in ReportContentType.values) {
      if (t.id == value) return t;
    }
    return ReportContentType.community;
  }
}