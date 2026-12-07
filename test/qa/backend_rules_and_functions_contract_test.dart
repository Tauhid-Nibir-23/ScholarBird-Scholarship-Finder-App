import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

void main() {
  group('Firestore rules security & schema regression checks', () {
    final rulesFile = File('backend/firebase/firestore.rules');
    final rules = rulesFile.readAsStringSync();

    test(
        'locks freeApplicationsLeft and client writes to payments subcollection',
        () {
      expect(rules, contains("'freeApplicationsLeft'"));
      expect(
        RegExp(
          r'match\s+/payments/\{paymentId\}\s*\{[^}]*allow\s+write:\s*if\s+false;',
          multiLine: true,
        ).hasMatch(rules),
        isTrue,
      );
      expect(rules, contains("subcollection != 'payments'"));
    });

    test('enforces Pro/staff community creation and author edit/delete', () {
      expect(rules, contains("request.resource.data.status == 'pending'"));
      expect(rules, contains("subscriptionStatus == 'premium'"));
      expect(rules, contains("resource.data.createdBy == request.auth.uid"));
      expect(rules, contains("'likes', 'likedBy'"));
      expect(rules, contains("hasOnly(['comments'])"));
    });
  });

  group('Cloud Functions contract & AI validation checks', () {
    final fnSource =
        File('backend/firebase/functions/index.js').readAsStringSync();

    test(
        'all Dart-referenced Cloud Functions are exported in functions/index.js',
        () {
      final exported = RegExp(r'exports\.([A-Za-z0-9_]+)\s*=')
          .allMatches(fnSource)
          .map((m) => m.group(1)!)
          .toSet();

      const requiredFunctions = <String>[
        'startScholarshipTracking',
        'updateScholarshipTracking',
        'moderationApplyAction',
        'moderationAssignReport',
        'moderationReferToAdmin',
        'submitContentReport',
        'verifyApplication',
        'verifyDocument',
        'setUserRole',
        'suspendUser',
        'reinstateUser',
        'adminListApplications',
        'moderatorApplyForApplicant',
        'grantPremiumDemo',
        'cancelSubscription',
        'aiGenerate',
      ];

      for (final fn in requiredFunctions) {
        expect(exported.contains(fn), isTrue, reason: 'Missing export: $fn');
      }
    });

    test('aiGenerate validates prompt cap, entitlement, and rate limit', () {
      expect(fnSource, contains('MAX_AI_PROMPT_CHARS = 32000'));
      expect(fnSource, contains('AI_RATE_LIMIT_MAX_PER_MIN = 20'));
      expect(fnSource, contains('assertAiEntitlementAndRateLimit'));
      expect(fnSource, contains("resource-exhausted"));
      expect(fnSource, contains("pro_six_months"));
    });
  });

  group('Python scraper mapper & domain calculations', () {
    test('FirestoreMappers preserves Python scraper schema fields', () {
      final s = FirestoreMappers.scholarshipFromMap('daad_1', {
        'title': 'DAAD EPOS',
        'country': 'Germany',
        'degree': 'Master',
        'field': 'Computer Science',
        'fundingType': 'Fully Funded',
        'amount': '934 EUR/month',
        'deadline': '2026-10-15',
        'description': 'Development-related postgraduate scholarship.',
        'link': 'https://www.daad.de/epos',
        'image': 'https://example.com/daad.jpg',
        'minCgpa': 3.25,
        'ieltsRequired': true,
        'researchRequired': false,
        'isFeatured': true,
        'isHidden': false,
      });

      expect(s.field, equals('Computer Science'));
      expect(s.amount, equals('934 EUR/month'));
      expect(s.officialUrl, equals('https://www.daad.de/epos'));
      expect(s.minCgpa, equals(3.25));
      expect(s.ieltsRequired, isTrue);
      expect(s.featured, isTrue);
    });

    test('MentorCommissionCalculator splits gross price accurately', () {
      final res = MentorCommissionCalculator.calculate(grossAmount: 100);
      expect(res.platformFee, equals(15.0));
      expect(res.mentorPayout, equals(85.0));

      final zero = MentorCommissionCalculator.calculate(grossAmount: 0);
      expect(zero.platformFee, equals(0));
      expect(zero.mentorPayout, equals(0));
    });

    test('SubscriptionInfo rejects expired premium timestamps', () {
      final expired = SubscriptionInfo(
        status: 'premium',
        plan: 'pro_monthly',
        expiry: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      expect(expired.isPremium, isFalse);
      expect(expired.daysRemaining, equals(0));

      final active = SubscriptionInfo(
        status: 'premium',
        plan: 'pro_six_months',
        expiry: DateTime.now().add(const Duration(days: 10)),
      );
      expect(active.isPremium, isTrue);
    });
  });
}
