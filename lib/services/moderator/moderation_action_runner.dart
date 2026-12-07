/// Validates a moderator action before it's submitted to the
/// `moderationApplyAction` Cloud Function.
///
/// Keeping the validation here (and not solely in the Cloud Function)
/// gives the client a synchronous UX path: dispatch the action
/// through [validate] first, then send the request.
///
/// There is **no Firestore write** in this class — all writes happen
/// server-side via the Cloud Function. This is intentional: it keeps
/// the moderator's permission scope narrow and makes the audit trail
/// authoritative.
library;

import '../../models/moderation/content_report.dart';
import '../../models/moderation/report_priority.dart';
import '../../models/moderation/report_resolution.dart';
import '../../models/moderation/report_status.dart';
import 'moderator_classification.dart';

class ModerationAction {
  const ModerationAction({
    required this.targetStatus,
    this.resolution,
    this.priority,
    this.notes,
    this.assignToSelf = false,
  });

  /// Status the report should transition to.
  final ReportStatus targetStatus;

  /// Required when closing the report; optional otherwise.
  final ReportResolution? resolution;

  /// Optional override. If null, the existing priority is kept.
  final ReportPriority? priority;

  /// Moderator-only notes. Always written to the report.
  final String? notes;

  /// Assign the report to the current moderator when acting.
  final bool assignToSelf;
}

class ModerationValidationError implements Exception {
  const ModerationValidationError(this.message);
  final String message;
  @override
  String toString() => message;
}

class ModerationActionRunner {
  const ModerationActionRunner._();

  /// Throws [ModerationValidationError] when the action is not allowed
  /// for the given [report]. Returns the validated action unchanged on
  /// success.
  static ModerationAction validate({
    required ContentReport report,
    required ModerationAction action,
  }) {
    switch (action.targetStatus) {
      case ReportStatus.resolved:
        if (action.resolution == null) {
          throw const ModerationValidationError(
            'A resolution is required when closing a report as resolved.',
          );
        }
        if (action.resolution == ReportResolution.referredToAdmin) {
          throw const ModerationValidationError(
            'Use "Refer to admin" instead of selecting that resolution here.',
          );
        }
        if (!ModeratorClassification.canResolve(report.reason) &&
            action.resolution == ReportResolution.noAction) {
          throw const ModerationValidationError(
            'This report type cannot be closed without action — refer it to '
            'an admin.',
          );
        }
        break;
      case ReportStatus.dismissed:
        if (action.resolution == null) {
          throw const ModerationValidationError(
            'A resolution is required when dismissing a report.',
          );
        }
        if (action.resolution != ReportResolution.noAction) {
          throw const ModerationValidationError(
            'Dismissed reports must use the "No action" resolution.',
          );
        }
        break;
      case ReportStatus.awaitingAdmin:
        if (action.resolution != null &&
            action.resolution != ReportResolution.referredToAdmin) {
          throw const ModerationValidationError(
            'Awaiting-admin status implies a referral — use the referral '
            'action instead.',
          );
        }
        break;
      case ReportStatus.inReview:
      case ReportStatus.open:
        // No extra constraints.
        break;
    }

    if (action.priority != null &&
        action.priority == ReportPriority.urgent &&
        report.status == ReportStatus.resolved) {
      throw const ModerationValidationError(
        'Cannot escalate priority on a closed report.',
      );
    }

    return action;
  }

  /// Convenience builder for the close-as-resolved action.
  static ModerationAction resolve({
    required ReportResolution resolution,
    String? notes,
    bool assignToSelf = false,
  }) {
    return ModerationAction(
      targetStatus: ReportStatus.resolved,
      resolution: resolution,
      notes: notes,
      assignToSelf: assignToSelf,
    );
  }

  /// Convenience builder for dismiss.
  static ModerationAction dismiss({String? notes}) {
    return ModerationAction(
      targetStatus: ReportStatus.dismissed,
      resolution: ReportResolution.noAction,
      notes: notes,
    );
  }

  /// Convenience builder for "refer to admin".
  static ModerationAction referToAdmin({String? notes}) {
    return ModerationAction(
      targetStatus: ReportStatus.awaitingAdmin,
      resolution: ReportResolution.referredToAdmin,
      notes: notes,
    );
  }
}
