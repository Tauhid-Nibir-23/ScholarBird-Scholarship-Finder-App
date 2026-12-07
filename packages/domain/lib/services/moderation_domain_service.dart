import '../entities/moderation.dart';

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

  static bool canResolve(ReportReason reason) {
    switch (reason) {
      case ReportReason.scam:
      case ReportReason.impersonation:
      case ReportReason.harassment:
        return false;
      case ReportReason.spam:
      case ReportReason.misinformation:
      case ReportReason.inappropriate:
      case ReportReason.other:
        return true;
    }
  }
}

class ModerationAction {
  const ModerationAction({
    required this.targetStatus,
    this.resolution,
    this.priority,
    this.notes,
    this.assignToSelf = false,
  });

  final ReportStatus targetStatus;
  final ReportResolution? resolution;
  final ReportPriority? priority;
  final String? notes;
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
            'This report type cannot be closed without action — refer it to an admin.',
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
            'Awaiting-admin status implies a referral — use the referral action instead.',
          );
        }
        break;
      case ReportStatus.open:
      case ReportStatus.inReview:
        break;
    }
    return action;
  }
}
