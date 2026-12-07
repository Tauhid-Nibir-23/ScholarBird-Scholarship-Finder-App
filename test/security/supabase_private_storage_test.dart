import 'dart:io';
import 'dart:typed_data';

import 'package:ScholarBird/models/document_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

class _RecordingFunctionsGateway implements FunctionsGateway {
  _RecordingFunctionsGateway(this._handler);

  final Future<Map<String, dynamic>> Function(
      String name, Map<String, dynamic>? params) _handler;
  final List<String> calls = [];

  @override
  Future<Map<String, dynamic>> call(
    String functionName, {
    Map<String, dynamic>? parameters,
  }) {
    calls.add(functionName);
    return _handler(functionName, parameters);
  }
}

void main() {
  group('Supabase Private Storage Security & SQL Policies', () {
    test(
        'storage_policies.sql locks down documents bucket as private & denies anon/direct writes',
        () {
      final sql =
          File('backend/supabase/storage_policies.sql').readAsStringSync();
      expect(sql, contains('public = false'));
      expect(sql, contains('file_size_limit = 10485760'));
      expect(sql,
          contains("DROP POLICY IF EXISTS \"Allow anon inserts documents\""));
      expect(sql,
          contains("DROP POLICY IF EXISTS \"Allow anon selects documents\""));
      expect(sql, contains('AS RESTRICTIVE'));
      expect(sql, contains('TO anon'));
      expect(sql, contains("bucket_id <> 'documents'"));
    });

    test(
        'client codebases never contain service_role keys or public documents uploads',
        () {
      for (final dir in [
        Directory('lib'),
        Directory('packages'),
        Directory('apps/mobile/lib'),
        Directory('apps/web/lib'),
        Directory('apps/desktop/lib'),
      ]) {
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final text = entity.readAsStringSync();
          expect(
            text.contains('SUPABASE_SERVICE_ROLE_KEY'),
            isFalse,
            reason: '${entity.path} must never reference service_role keys.',
          );
          if (entity.path.endsWith('documents_service.dart')) {
            expect(text.contains('getPublicUrl'), isFalse);
            expect(text.contains(".from(bucketName).uploadBinary"), isFalse);
          }
        }
      }
    });

    test(
        'DocumentModel preserves backwards compatibility for private & legacy records',
        () {
      final privateDoc = DocumentModel.fromMap(
        {
          'documentType': 'passport',
          'fileName': 'passport.pdf',
          'storagePath': 'u1/passport/1700-passport.pdf',
          'storageBucket': 'documents',
          'isPrivateStorage': true,
        },
        fallbackId: 'passport',
      );
      expect(privateDoc.isUploaded, isTrue);
      expect(privateDoc.isPrivateStorage, isTrue);
      expect(privateDoc.storagePath, equals('u1/passport/1700-passport.pdf'));

      final legacyDoc = DocumentModel.fromMap(
        {
          'documentType': 'cv',
          'fileName': 'resume.pdf',
          'downloadUrl':
              'https://example.supabase.co/storage/v1/object/public/documents/u1/cv/123-resume.pdf',
        },
        fallbackId: 'cv',
      );
      expect(legacyDoc.isUploaded, isTrue);
      expect(legacyDoc.downloadUrl, isNotEmpty);
    });
  });

  group('PrivateDocumentStorageService client flow & validation', () {
    test(
        'rejects invalid MIME types, traversal filenames, and oversized payloads locally',
        () async {
      final gw = _RecordingFunctionsGateway((_, __) async => const {});
      final svc = PrivateDocumentStorageService(functionsGateway: gw);

      expect(
        () => PrivateDocumentStorageService.inferContentType('../evil.pdf'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => PrivateDocumentStorageService.inferContentType('script.exe'),
        throwsA(isA<AppException>()),
      );

      await expectLater(
        svc.uploadDocument(
          documentType: 'passport',
          fileName: 'passport.pdf',
          bytes: Uint8List(0),
        ),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        svc.uploadDocument(
          documentType: 'passport',
          fileName: 'passport.pdf',
          bytes: Uint8List(10 * 1024 * 1024 + 1),
        ),
        throwsA(isA<AppException>()),
      );
      expect(gw.calls, isEmpty);
    });

    test(
        'executes signed upload -> PUT -> finalize flow and handles HTTP upload retry',
        () async {
      var putAttempts = 0;
      final client = MockClient((req) async {
        expect(req.method, equals('PUT'));
        expect(req.headers['Content-Type'], equals('application/pdf'));
        putAttempts++;
        if (putAttempts == 1) {
          return http.Response('timeout', 503);
        }
        return http.Response('{"Key":"documents/u1/passport/1-pass.pdf"}', 200);
      });

      final gw = _RecordingFunctionsGateway((name, params) async {
        if (name == 'createDocumentUploadUrl') {
          return {
            'ok': true,
            'storagePath': 'u1/passport/1-pass.pdf',
            'signedUploadUrl':
                'https://example.supabase.co/storage/v1/object/upload/sign/documents/u1/passport/1-pass.pdf?token=abc',
            'fileName': 'pass.pdf',
          };
        }
        if (name == 'finalizeDocumentUpload') {
          return {
            'ok': true,
            'storageBucket': 'documents',
            'storagePath': params?['storagePath'],
            'fileName': params?['fileName'],
            'contentType': 'application/pdf',
          };
        }
        return const {};
      });

      final svc = PrivateDocumentStorageService(
        functionsGateway: gw,
        httpClient: client,
      );

      final result = await svc.uploadDocument(
        documentType: 'passport',
        fileName: 'pass.pdf',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      );

      expect(putAttempts, equals(2));
      expect(result.storagePath, equals('u1/passport/1-pass.pdf'));
      expect(
        gw.calls,
        equals(['createDocumentUploadUrl', 'finalizeDocumentUpload']),
      );
    });

    test(
        'mints fresh short-lived signed download URLs per request to handle expiry gracefully',
        () async {
      var seq = 0;
      final gw = _RecordingFunctionsGateway((name, params) async {
        if (name == 'getDocumentSignedDownloadUrl') {
          seq++;
          return {
            'ok': true,
            'signedUrl':
                'https://example.supabase.co/storage/v1/object/sign/documents/u1/passport/p.pdf?token=tok_$seq',
            'expiresInSeconds': 120,
            'fileName': 'p.pdf',
            'contentType': 'application/pdf',
            'storagePath': 'u1/passport/p.pdf',
          };
        }
        if (name == 'deleteUserDocument') {
          return {'ok': true, 'deleted': true};
        }
        return const {};
      });

      final svc = PrivateDocumentStorageService(functionsGateway: gw);
      final dl1 = await svc.getSignedDownloadUrl(documentType: 'passport');
      final dl2 = await svc.getSignedDownloadUrl(documentType: 'passport');
      expect(dl1.expiresInSeconds, equals(120));
      expect(dl1.signedUrl, isNot(equals(dl2.signedUrl)));

      final deleted = await svc.deleteDocument(documentType: 'passport');
      expect(deleted, isTrue);
    });
  });
}
