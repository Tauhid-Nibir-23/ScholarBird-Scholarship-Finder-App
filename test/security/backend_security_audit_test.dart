import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Firestore security rules hardening regressions', () {
    final rules = File('backend/firebase/firestore.rules').readAsStringSync();

    test('denies banned/suspended admins and moderators', () {
      expect(rules, contains('.data.suspended != true'));
      expect(rules, contains('.data.isBanned != true'));
    });

    test('prevents signup spoofing of ban, quota, or subscription fields', () {
      expect(rules, contains("(!('isBanned' in request.resource.data)"));
      expect(
          rules, contains("(!('subscriptionPlan' in request.resource.data)"));
      expect(
        rules,
        contains("(!('subscriptionExpiry' in request.resource.data)"),
      );
      expect(
          rules, contains("request.resource.data.freeApplicationsLeft <= 3"));
    });

    test('blocks owners from bypassing suspension/ban or billing locks', () {
      expect(rules, contains("'isBanned'"));
      expect(rules, contains("'subscriptionCancelledAt'"));
      expect(rules, contains("'freeApplicationsLeft'"));
      expect(rules, contains('resource.data.suspended != true'));
      expect(rules, contains('resource.data.isBanned != true'));
    });

    test(
        'locks AI rate limit docs and excludes aiHub from subcollection catch-all',
        () {
      expect(
        RegExp(
          r'match\s+/aiHub/\{rateDoc\}\s*\{[^}]*allow\s+write:\s*if\s+false;',
          multiLine: true,
        ).hasMatch(rules),
        isTrue,
      );
      expect(rules, contains("subcollection != 'aiHub'"));
      expect(rules, contains("subcollection != 'payments'"));
    });

    test('prevents students from self-verifying documents', () {
      expect(rules, contains("'verificationStatus'"));
      expect(rules, contains("'verifiedBy'"));
      expect(rules, contains("'verifiedAt'"));
    });

    test(
        'protects applications and mirrors from tampering and student deletion',
        () {
      expect(rules, contains("'reviewerNotes'"));
      expect(rules, contains("'documentsSnapshot'"));
      expect(rules, contains("'submittedByModerator'"));
      expect(
        rules,
        contains("resource.data.status in ['IN_PROGRESS', 'SUBMITTED']"),
      );
    });

    test(
        'constrains mentor bookings, reviews, community likes/comments, and tickets',
        () {
      expect(rules, contains("request.resource.data.status == 'cancelled'"));
      expect(rules, contains("request.resource.data.rating >= 1"));
      expect(rules, contains("request.resource.data.rating <= 5"));
      expect(rules, contains("request.resource.data.likedBy.hasAll"));
      expect(rules, contains("request.resource.data.authorRole == 'student'"));
      expect(rules, contains("support_tickets/\$(ticketId)).data.userId"));
    });
  });

  group('Cloud Functions, Gemini proxy & subscription security regressions',
      () {
    final fn = File('backend/firebase/functions/index.js').readAsStringSync();

    test('enforces live Firestore role/suspension check and safe doc IDs', () {
      expect(fn, contains('assertSafeDocId'));
      expect(fn, contains('DOC_ID_PATTERN'));
      expect(fn, contains('data.isBanned === true'));
      expect(fn, contains('revokeRefreshTokens'));
      expect(fn, contains('Admins cannot demote their own account'));
      expect(fn, contains('Admins cannot suspend their own account'));
    });

    test(
        'fixes setUserRole parameter compatibility and requires verified email for bootstrap',
        () {
      expect(fn, contains('request.data?.targetRole ?? request.data?.role'));
      expect(fn, contains('email_verified === true'));
    });

    test(
        'enforces atomic & server-priced subscriptions + SSLCommerz validation',
        () {
      expect(fn, contains('exports.verifySslCommerzPayment'));
      expect(fn, contains('SSLCOMMERZ_STORE_ID'));
      expect(fn, contains('SSLCOMMERZ_STORE_PASSWORD'));
      expect(fn, contains('planConfig.priceBdt'));
      expect(fn, contains("ALLOW_DEMO_UPGRADES"));
      expect(fn, contains('tx.set(paymentRef,'));
    });

    test(
        'protects GEMINI_API_KEY via header instead of query string and sanitizes logs',
        () {
      expect(fn, contains("'x-goog-api-key': apiKey"));
      expect(fn, isNot(contains(':generateContent?key=')));
      expect(fn, contains('ALLOWED_AI_RESPONSE_MIME_TYPES'));
      expect(fn, contains('sanitizeErrorMessage'));
    });

    test('rate limits content reports and validates contentType', () {
      expect(fn, contains('REPORT_CONTENT_TYPES'));
      expect(fn, contains('reportRateLimit'));
    });
  });

  group('Client secrets, Gemini release guard, and storage security', () {
    test(
        'GeminiService and CloudAiRepository block direct dev API keys in release builds',
        () {
      final geminiClient =
          File('lib/ai_hub/services/gemini_service.dart').readAsStringSync();
      expect(geminiClient, contains('if (kReleaseMode) return null;'));

      final cloudAiRepo =
          File('packages/data/lib/repositories/cloud_ai_repository.dart')
              .readAsStringSync();
      expect(cloudAiRepo, contains('if (kReleaseMode) return null;'));
    });

    test('Supabase upload services do not log key prefixes and cap file sizes',
        () {
      for (final path in const <String>[
        'lib/services/documents_service.dart',
        'lib/services/profile_image_service.dart',
        'lib/services/mentor_image_service.dart',
      ]) {
        final src = File(path).readAsStringSync();
        expect(src, isNot(contains('keyPrefix=')),
            reason: 'Key prefix log in $path');
      }
      final docsSrc =
          File('lib/services/documents_service.dart').readAsStringSync();
      expect(docsSrc, contains('maxBytes'));
    });

    test('pubspec assets never bundle .env and baseline storage policies exist',
        () {
      for (final pubspecPath in const <String>[
        'pubspec.yaml',
        'apps/mobile/pubspec.yaml',
        'apps/web/pubspec.yaml',
        'apps/desktop/pubspec.yaml',
      ]) {
        final yaml = File(pubspecPath).readAsStringSync();
        expect(yaml, isNot(contains('.env')),
            reason: '.env listed in $pubspecPath');
      }

      expect(
        File('backend/firebase/storage.rules').existsSync(),
        isTrue,
      );
      expect(
        File('backend/supabase/storage_policies.sql').existsSync(),
        isTrue,
      );
      expect(File('.env.example').existsSync(), isTrue);

      final supabaseConfig =
          File('packages/core/lib/config/app_config.dart').readAsStringSync();
      expect(supabaseConfig, isNot(contains('service_role')));
    });

    test(
        'firebase readiness: emulator config, composite indexes, collectionGroup rules, and rules test suite exist',
        () {
      final firebaseJson = File('firebase.json').readAsStringSync();
      expect(firebaseJson, contains('"emulators"'));
      expect(firebaseJson, contains('"firestore"'));
      expect(firebaseJson, contains('"functions"'));

      final indexesJson =
          File('backend/firebase/firestore.indexes.json').readAsStringSync();
      for (final requiredCollection in const <String>[
        'mentor_bookings',
        'mentor_reviews',
        'applications',
        'activity_logs',
        'support_tickets',
        'content_reports',
      ]) {
        expect(indexesJson, contains('"$requiredCollection"'),
            reason: 'Missing composite index for $requiredCollection');
      }
      expect(indexesJson, contains('"COLLECTION_GROUP"'));
      expect(indexesJson, contains('"fieldPath": "uid"'));

      final rulesSrc =
          File('backend/firebase/firestore.rules').readAsStringSync();
      expect(rulesSrc, contains('match /{path=**}/payments/{paymentId}'));
      expect(rulesSrc, contains('match /{path=**}/members/{memberId}'));

      final rulesTest =
          File('backend/firebase/firestore.rules.test.js').readAsStringSync();
      expect(rulesTest, contains('@firebase/rules-unit-testing'));

      final manifest =
          File('apps/mobile/android/app/src/main/AndroidManifest.xml')
              .readAsStringSync();
      expect(manifest, contains('android:scheme="https"'));

      final fnEnvExample =
          File('backend/firebase/functions/.env.example').readAsStringSync();
      expect(fnEnvExample, contains('ALLOW_DEMO_UPGRADES=false'));
      expect(fnEnvExample, contains('SSLCOMMERZ_IS_SANDBOX=true'));
    });

    test(
        'cloudflare gemini proxy verifies Firebase RS256 certs, checks Firestore REST entitlement fail-closed, and contains no private keys or AIza secrets',
        () {
      final worker = File('backend/cloudflare/gemini-proxy-worker/src/index.js')
          .readAsStringSync();
      expect(
        worker,
        contains(
          'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',
        ),
      );
      expect(worker, contains('RSASSA-PKCS1-v1_5'));
      expect(worker, contains('https://securetoken.google.com/'));
      expect(worker, contains('https://firestore.googleapis.com/v1'));
      expect(worker, isNot(contains('private_key')));
      expect(
        RegExp(r'AIza[0-9A-Za-z\-_]{20,}').hasMatch(worker),
        isFalse,
      );

      final wrangler =
          File('backend/cloudflare/gemini-proxy-worker/wrangler.toml')
              .readAsStringSync();
      expect(wrangler, contains('REQUIRE_PRO_ENTITLEMENT = "true"'));
      expect(wrangler, contains('ALLOW_LOCALHOST_ORIGINS = "false"'));
      expect(wrangler, contains('[env.staging]'));
      expect(wrangler, contains('name = "scholarbird-gemini-proxy-staging"'));
      expect(wrangler, isNot(contains('ALLOWED_ORIGINS = "*"')));
      expect(
        RegExp(r'AIza[0-9A-Za-z\-_]{20,}').hasMatch(wrangler),
        isFalse,
      );

      final aiRepo = File(
        'packages/data/lib/repositories/cloud_ai_repository.dart',
      ).readAsStringSync();
      expect(aiRepo, contains('Authorization'));
      expect(aiRepo, contains('GEMINI_PROXY_URL is missing'));
      expect(
        RegExp(r'AIza[0-9A-Za-z\-_]{20,}').hasMatch(aiRepo),
        isFalse,
      );
    });
  });
}
