/// Maps a user-submitted [ReportReason] to a default
/// [ReportPriority].
///
/// The mapping is intentionally conservative — `scam`, `harassment` and
/// `impersonation` jump straight to `high` so they surface at the top
/// of the moderator queue. The Cloud Function `moderationApplyAction`
/// may override this classification if the moderator manually picks a
/// different priority.
library;

import '../../models/moderation/report_priority.dart';
import '../../models/moderation/report_reason.dart';

class ModeratorClassification {
  const ModeratorClassification._();

  static ReportPriority defaultPriority(ReportReason reason) {
    switch (reason) {
      case ReportReason.scam:
      case ReportReason.harassment:
      case ReportReason.impersonation:
        return ReportPriority.high;
      case ReportReason.misinformation:
      case ReportReason.inappropriate:
        return ReportPriority.medium;
      case ReportReason.spam:
      case ReportReason.other:
        return ReportPriority.low;
    }
  }

  /// Whether a [ReportReason] can be resolved by a moderator without
  /// escalating to an admin. `scam`, `impersonation` and serious
  /// `harassment` reports must always be referred.
  static bool canResolve(ReportReason reason) {
    switch (reason) {
      case ReportReason.scam:
      case ReportReason.impersonation:
        return false;
      case ReportReason.harassment:
        // Long-form harassment should be referred; short verbal harassment
        // can be handled by the moderator. Default to "no" — moderators
        // can still escalate explicitly.
        return false;
      case ReportReason.spam:
      case ReportReason.misinformation:
      case ReportReason.inappropriate:
      case ReportReason.other:
        return true;
    }
  }
}
