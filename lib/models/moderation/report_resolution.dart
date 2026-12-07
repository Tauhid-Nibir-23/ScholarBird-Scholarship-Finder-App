/// Final outcome recorded on a closed [ContentReport].
///
/// The Cloud Function `moderationApplyAction` enforces that one of these
/// is set before allowing a transition into [ReportStatus.resolved] or
/// [ReportStatus.dismissed].
library;

enum ReportResolution {
  noAction,
  contentHidden,
  contentRemoved,
  userWarned,
  userSuspended,
  referredToAdmin;

  String get id {
    switch (this) {
      case ReportResolution.noAction:
        return 'no_action';
      case ReportResolution.contentHidden:
        return 'content_hidden';
      case ReportResolution.contentRemoved:
        return 'content_removed';
      case ReportResolution.userWarned:
        return 'user_warned';
      case ReportResolution.userSuspended:
        return 'user_suspended';
      case ReportResolution.referredToAdmin:
        return 'referred_to_admin';
    }
  }

  String get label {
    switch (this) {
      case ReportResolution.noAction:
        return 'No action';
      case ReportResolution.contentHidden:
        return 'Content hidden';
      case ReportResolution.contentRemoved:
        return 'Content removed';
      case ReportResolution.userWarned:
        return 'User warned';
      case ReportResolution.userSuspended:
        return 'User suspended';
      case ReportResolution.referredToAdmin:
        return 'Referred to admin';
    }
  }

  /// Whether this resolution touches a piece of content. Used by the
  /// runner to know whether to also flip the `isHidden` flag on the
  /// underlying Firestore document.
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