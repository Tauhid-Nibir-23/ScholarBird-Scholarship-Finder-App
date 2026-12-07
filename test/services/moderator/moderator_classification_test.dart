// ScholarBird Moderator Classification Tests
//
// Pure-Dart unit tests for the priority/resolve classifier used by the
// ReportContentDialog and the moderator queue.

import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/models/moderation/report_priority.dart';
import 'package:ScholarBird/models/moderation/report_reason.dart';
import 'package:ScholarBird/services/moderator/moderator_classification.dart';

void main() {
  group('ModeratorClassification.defaultPriority', () {
    test('scam, harassment, impersonation bucket into high', () {
      expect(
        ModeratorClassification.defaultPriority(ReportReason.scam),
        ReportPriority.high,
      );
      expect(
        ModeratorClassification.defaultPriority(ReportReason.harassment),
        ReportPriority.high,
      );
      expect(
        ModeratorClassification.defaultPriority(ReportReason.impersonation),
        ReportPriority.high,
      );
    });

    test('misinformation and inappropriate bucket into medium', () {
      expect(
        ModeratorClassification.defaultPriority(ReportReason.misinformation),
        ReportPriority.medium,
      );
      expect(
        ModeratorClassification.defaultPriority(ReportReason.inappropriate),
        ReportPriority.medium,
      );
    });

    test('spam and other bucket into low', () {
      expect(
        ModeratorClassification.defaultPriority(ReportReason.spam),
        ReportPriority.low,
      );
      expect(
        ModeratorClassification.defaultPriority(ReportReason.other),
        ReportPriority.low,
      );
    });

    test('every ReportReason maps to a priority (exhaustive)', () {
      for (final reason in ReportReason.values) {
        // No throw + always returns a non-null priority.
        expect(
          ModeratorClassification.defaultPriority(reason),
          isA<ReportPriority>(),
          reason: 'reason ${reason.id} did not map to a priority',
        );
      }
    });
  });

  group('ModeratorClassification.canResolve', () {
    test('scam/impersonation/harassment cannot be resolved by moderators', () {
      expect(ModeratorClassification.canResolve(ReportReason.scam), isFalse);
      expect(
        ModeratorClassification.canResolve(ReportReason.impersonation),
        isFalse,
      );
      expect(
        ModeratorClassification.canResolve(ReportReason.harassment),
        isFalse,
      );
    });

    test('routine reasons can be resolved', () {
      expect(ModeratorClassification.canResolve(ReportReason.spam), isTrue);
      expect(
        ModeratorClassification.canResolve(ReportReason.misinformation),
        isTrue,
      );
      expect(
        ModeratorClassification.canResolve(ReportReason.inappropriate),
        isTrue,
      );
      expect(ModeratorClassification.canResolve(ReportReason.other), isTrue);
    });
  });
}
