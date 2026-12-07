import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';

void main() {
  group('Layered Architecture & Security Guardrails', () {
    test(
        'packages/domain has zero Flutter, Firebase, Supabase, or Gemini imports',
        () {
      final domainDir = Directory('packages/domain/lib');
      expect(domainDir.existsSync(), isTrue);

      final forbidden = <String>[
        'package:flutter/',
        'package:firebase_',
        'package:cloud_firestore',
        'package:cloud_functions',
        'package:supabase_flutter',
        'package:google_generative_ai',
        'package:flutter_dotenv',
      ];

      for (final entity in domainDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        for (final token in forbidden) {
          expect(
            content.contains(token),
            isFalse,
            reason: '${entity.path} must not import $token in domain layer.',
          );
        }
      }
    });

    test(
        'packages/presentation never imports Firebase, Supabase, or Gemini directly',
        () {
      final presDir = Directory('packages/presentation/lib');
      expect(presDir.existsSync(), isTrue);

      final forbidden = <String>[
        'package:firebase_',
        'package:cloud_firestore',
        'package:cloud_functions',
        'package:supabase_flutter',
        'package:google_generative_ai',
        'package:flutter_dotenv',
      ];

      for (final entity in presDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        for (final token in forbidden) {
          expect(
            content.contains(token),
            isFalse,
            reason:
                '${entity.path} violates Presentation -> Domain decoupling by importing $token.',
          );
        }
      }
    });

    test('no pubspec bundles .env as a client asset', () {
      final pubspecs = [
        File('pubspec.yaml'),
        File('apps/mobile/pubspec.yaml'),
        File('apps/web/pubspec.yaml'),
        File('apps/desktop/pubspec.yaml'),
      ];
      for (final f in pubspecs) {
        expect(f.existsSync(), isTrue, reason: '${f.path} missing');
        final text = f.readAsStringSync();
        expect(text.contains('- .env'), isFalse,
            reason: '${f.path} must never bundle .env in assets.');
        expect(text.contains('flutter_dotenv'), isFalse,
            reason: '${f.path} must not depend on flutter_dotenv.');
      }
    });

    test('ScholarBirdAssets resolves workspace-relative asset keys seamlessly',
        () {
      ScholarBirdAssets.setManifestForTesting({
        '../../assets/images/Logo_ScholarBird.png',
      });
      expect(
        ScholarBirdAssets.path('assets/images/Logo_ScholarBird.png'),
        equals('../../assets/images/Logo_ScholarBird.png'),
      );

      ScholarBirdAssets.setManifestForTesting({
        'assets/images/Logo_ScholarBird.png',
      });
      expect(
        ScholarBirdAssets.path('assets/images/Logo_ScholarBird.png'),
        equals('assets/images/Logo_ScholarBird.png'),
      );
      ScholarBirdAssets.setManifestForTesting(null);
    });
  });
}
