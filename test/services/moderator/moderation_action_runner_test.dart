// ScholarBird Moderation Action Runner Tests
//
// Pure-Dart unit tests for the validator that runs on the client before
// dispatching a moderator action to the moderationApplyAction Cloud
// Function.

import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/models/moderation/content_report.dart';
import 'package:ScholarBird/models/moderation/report_content_type.dart';
import 'package:ScholarBird/models/moderation/report_priority.dart';
import 'package:ScholarBird/models/moderation/report_reason.dart';
import 'package:ScholarBird/models/moderation/report_resolution.dart';
import 'package:ScholarBird/models/moderation/report_status.dart';
import 'package:ScholarBird/services/moderator/moderation_action_runner.dart';

ContentReport _makeReport({
  ReportReason reason = ReportReason.spam,
  ReportStatus status = ReportStatus.open,
  ReportPriority priority = ReportPriority.medium,
}) {
  return ContentReport(
    id: 'r1',
    reporterId: 'user-1',
    contentType: ReportContentType.scholarship,
    contentId: 's1',
    reason: reason,
    description: 'desc',
    createdAt: DateTime(2024, 1, 1),
    status: status,
    priority: priority,
  );
}

void main() {
  group('ModerationActionRunner.validate — resolve', () {
    test('accepts valid resolve action with non-noAction resolution', () {
      final action = ModerationActionRunner.resolve(
        resolution: ReportResolution.contentHidden,
      );
      final report = _makeReport();
      expect(
        ModerationActionRunner.validate(report: report, action: action),
        same(action),
      );
    });

    test('rejects resolve action with no resolution', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.resolved,
      );
      expect(
        () => ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });

    test('rejects resolve action that uses referredToAdmin resolution', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.resolved,
        resolution: ReportResolution.referredToAdmin,
      );
      expect(
        () => ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });

    test('rejects noAction resolution on a non-resolvable reason', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.resolved,
        resolution: ReportResolution.noAction,
      );
      final report = _makeReport(reason: ReportReason.scam);
      expect(
        () => ModerationActionRunner.validate(
          report: report,
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });

    test('allows noAction resolution on a resolvable reason', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.resolved,
        resolution: ReportResolution.noAction,
      );
      final report = _makeReport(reason: ReportReason.spam);
      expect(
        ModerationActionRunner.validate(report: report, action: action),
        same(action),
      );
    });
  });

  group('ModerationActionRunner.validate — dismiss', () {
    test('accepts dismiss with noAction resolution', () {
      final action = ModerationActionRunner.dismiss();
      expect(
        ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        same(action),
      );
    });

    test('rejects dismiss with non-noAction resolution', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.dismissed,
        resolution: ReportResolution.contentHidden,
      );
      expect(
        () => ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });

    test('rejects dismiss without any resolution', () {
      final action = ModerationAction(targetStatus: ReportStatus.dismissed);
      expect(
        () => ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });
  });

  group('ModerationActionRunner.validate — refer to admin', () {
    test('accepts awaitingAdmin with referredToAdmin resolution', () {
      final action = ModerationActionRunner.referToAdmin();
      expect(
        ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        same(action),
      );
    });

    test('rejects awaitingAdmin with a non-referral resolution', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.awaitingAdmin,
        resolution: ReportResolution.contentHidden,
      );
      expect(
        () => ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });

    test('accepts awaitingAdmin without any resolution', () {
      final action = ModerationAction(targetStatus: ReportStatus.awaitingAdmin);
      expect(
        ModerationActionRunner.validate(
          report: _makeReport(),
          action: action,
        ),
        same(action),
      );
    });
  });

  group('ModerationActionRunner.validate — priority override', () {
    test('rejects escalating priority on a resolved report', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.inReview,
        priority: ReportPriority.urgent,
      );
      final report = _makeReport(status: ReportStatus.resolved);
      expect(
        () => ModerationActionRunner.validate(
          report: report,
          action: action,
        ),
        throwsA(isA<ModerationValidationError>()),
      );
    });

    test('allows non-urgent priority override on a resolved report', () {
      final action = ModerationAction(
        targetStatus: ReportStatus.resolved,
        resolution: ReportResolution.contentHidden,
        priority: ReportPriority.high,
      );
      final report = _makeReport(status: ReportStatus.resolved);
      expect(
        ModerationActionRunner.validate(report: report, action: action),
        same(action),
      );
    });
  });

  group('ModerationActionRunner.validate — neutral transitions', () {
    test('open and inReview accept any non-resolution action', () {
      final openAction = ModerationAction(targetStatus: ReportStatus.open);
      final reviewAction =
          ModerationAction(targetStatus: ReportStatus.inReview);

      for (final action in [openAction, reviewAction]) {
        expect(
          ModerationActionRunner.validate(
            report: _makeReport(),
            action: action,
          ),
          same(action),
        );
      }
    });
  });

  group('Convenience builders', () {
    test('resolve() builds a resolved action with resolution + notes', () {
      final action = ModerationActionRunner.resolve(
        resolution: ReportResolution.userWarned,
        notes: 'first offence',
        assignToSelf: true,
      );
      expect(action.targetStatus, ReportStatus.resolved);
      expect(action.resolution, ReportResolution.userWarned);
      expect(action.notes, 'first offence');
      expect(action.assignToSelf, isTrue);
    });

    test('dismiss() builds a dismissed action with noAction resolution', () {
      final action = ModerationActionRunner.dismiss(notes: 'x');
      expect(action.targetStatus, ReportStatus.dismissed);
      expect(action.resolution, ReportResolution.noAction);
      expect(action.notes, 'x');
    });

    test('referToAdmin() builds an awaitingAdmin action', () {
      final action = ModerationActionRunner.referToAdmin();
      expect(action.targetStatus, ReportStatus.awaitingAdmin);
      expect(action.resolution, ReportResolution.referredToAdmin);
    });
  });
}
