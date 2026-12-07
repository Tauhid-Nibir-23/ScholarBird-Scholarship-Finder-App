import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

/// Upload result returned after committing private document metadata.
class PrivateDocumentUploadResult {
  const PrivateDocumentUploadResult({
    required this.documentType,
    required this.storageBucket,
    required this.storagePath,
    required this.fileName,
    required this.contentType,
    required this.fileSizeBytes,
  });

  final String documentType;
  final String storageBucket;
  final String storagePath;
  final String fileName;
  final String contentType;
  final int fileSizeBytes;
}

/// Signed read result with expiration metadata for private `documents` objects.
class SignedDocumentDownload {
  const SignedDocumentDownload({
    required this.signedUrl,
    required this.expiresInSeconds,
    required this.fileName,
    required this.contentType,
    required this.storagePath,
  });

  final String signedUrl;
  final int expiresInSeconds;
  final String fileName;
  final String contentType;
  final String storagePath;
}

/// Cross-platform client bridge to Firebase Cloud Functions for private
/// Supabase `documents` bucket uploads, signed download URLs, and deletions.
///
/// Works uniformly on Mobile, Web, and Desktop via [FunctionsGateway] without
/// bundling Supabase service-role credentials or permitting anonymous bucket access.
class PrivateDocumentStorageService {
  PrivateDocumentStorageService({
    required FunctionsGateway functionsGateway,
    http.Client? httpClient,
  })  : _functionsGateway = functionsGateway,
        _httpClient = httpClient;

  static const int maxFileSizeBytes = 10 * 1024 * 1024;
  static const Map<String, String> extensionMimeMap = {
    '.pdf': 'application/pdf',
    '.png': 'image/png',
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
  };

  final FunctionsGateway _functionsGateway;
  final http.Client? _httpClient;

  /// Infers an allowed MIME type from [fileName] and rejects unsupported files.
  static String inferContentType(String fileName) {
    final trimmed = fileName.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains('\\')) {
      throw const AppException('Invalid document filename.');
    }
    final lower = trimmed.toLowerCase();
    for (final entry in extensionMimeMap.entries) {
      if (lower.endsWith(entry.key)) return entry.value;
    }
    throw const AppException(
      'Unsupported file format. Upload PDF, PNG, or JPG documents only.',
    );
  }

  /// Uploads private document bytes through a short-lived server signed upload
  /// URL and commits verified metadata to `users/{uid}/documents/{documentType}`.
  Future<PrivateDocumentUploadResult> uploadDocument({
    required String documentType,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  }) async {
    if (bytes.isEmpty || bytes.length > maxFileSizeBytes) {
      throw const AppException('Document must be between 1 byte and 10 MB.');
    }
    final resolvedMime = (contentType?.trim().isNotEmpty ?? false)
        ? contentType!.trim().toLowerCase()
        : inferContentType(fileName);

    final authRes = await RetryHelper.runWithTimeout(
      () => _functionsGateway.call(
        'createDocumentUploadUrl',
        parameters: <String, dynamic>{
          'documentType': documentType,
          'fileName': fileName,
          'contentType': resolvedMime,
          'fileSize': bytes.length,
        },
      ),
      timeout: const Duration(seconds: 20),
      maxAttempts: 2,
    );

    final signedUploadUrl =
        (authRes['signedUploadUrl'] ?? '').toString().trim();
    final storagePath = (authRes['storagePath'] ?? '').toString().trim();
    if (signedUploadUrl.isEmpty || storagePath.isEmpty) {
      throw const AppException('Server failed to authorize document upload.');
    }

    final client = _httpClient ?? http.Client();
    final ownsClient = _httpClient == null;
    try {
      await RetryHelper.runWithTimeout(
        () async {
          final uploadRes = await client.put(
            Uri.parse(signedUploadUrl),
            headers: <String, String>{
              'Content-Type': resolvedMime,
              'x-upsert': 'false',
            },
            body: bytes,
          );
          if (uploadRes.statusCode >= 400) {
            throw NetworkFailure(
              'Private document upload failed (${uploadRes.statusCode}).',
            );
          }
        },
        timeout: const Duration(seconds: 30),
        maxAttempts: 2,
      );
    } finally {
      if (ownsClient) client.close();
    }

    final committed = await _functionsGateway.call(
      'finalizeDocumentUpload',
      parameters: <String, dynamic>{
        'documentType': documentType,
        'storagePath': storagePath,
        'fileName': (authRes['fileName'] ?? fileName).toString(),
        'contentType': resolvedMime,
        'fileSize': bytes.length,
      },
    );

    return PrivateDocumentUploadResult(
      documentType: documentType,
      storageBucket: (committed['storageBucket'] ?? 'documents').toString(),
      storagePath: (committed['storagePath'] ?? storagePath).toString(),
      fileName: (committed['fileName'] ?? fileName).toString(),
      contentType: (committed['contentType'] ?? resolvedMime).toString(),
      fileSizeBytes: bytes.length,
    );
  }

  /// Requests a fresh short-lived signed download URL for viewing or downloading.
  Future<SignedDocumentDownload> getSignedDownloadUrl({
    required String documentType,
    String? ownerUid,
  }) async {
    final res = await RetryHelper.runWithTimeout(
      () => _functionsGateway.call(
        'getDocumentSignedDownloadUrl',
        parameters: <String, dynamic>{
          'documentType': documentType,
          if (ownerUid != null && ownerUid.isNotEmpty) 'ownerUid': ownerUid,
        },
      ),
      timeout: const Duration(seconds: 15),
      maxAttempts: 2,
    );

    final signedUrl = (res['signedUrl'] ?? '').toString().trim();
    if (signedUrl.isEmpty) {
      throw const AppException('Temporary document link could not be created.');
    }

    return SignedDocumentDownload(
      signedUrl: signedUrl,
      expiresInSeconds: (res['expiresInSeconds'] is num)
          ? (res['expiresInSeconds'] as num).toInt()
          : 120,
      fileName: (res['fileName'] ?? '').toString(),
      contentType: (res['contentType'] ?? 'application/pdf').toString(),
      storagePath: (res['storagePath'] ?? '').toString(),
    );
  }

  /// Deletes both private object storage and Firestore metadata cleanly.
  Future<bool> deleteDocument({
    required String documentType,
    String? ownerUid,
  }) async {
    final res = await _functionsGateway.call(
      'deleteUserDocument',
      parameters: <String, dynamic>{
        'documentType': documentType,
        if (ownerUid != null && ownerUid.isNotEmpty) 'ownerUid': ownerUid,
      },
    );
    return res['deleted'] == true || res['ok'] == true;
  }
}
