/// Coordinates Supabase Storage uploads for admin-published reference
/// resources (SOPs, CVs, guides, …).
///
/// Admins pick a PDF / image from the device, the bytes are uploaded to
/// the `reference-resources` Supabase bucket under the path
/// `reference-resources/{resourceId}/{timestamp}-{fileName}`, and the
/// resulting public URL is written into the `reference_resources`
  /// Firestore document by `ReferenceResourcesService.saveResource`.
library;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

/// Result of a successful upload — the caller persists these into
/// Firestore via [ReferenceResourcesService.saveResource].
class UploadedResourceFile {
  const UploadedResourceFile({
    required this.bytes,
    required this.fileName,
    required this.fileSize,
    required this.publicUrl,
    required this.storagePath,
  });

  /// Raw bytes of the picked file.
  final Uint8List bytes;

  /// Original file name (as supplied by the OS file picker).
  final String fileName;

  /// File size in bytes.
  final int fileSize;

  /// Public Supabase URL that students will download from.
  final String publicUrl;

  /// Storage object path (`reference-resources/{id}/{fileName}`).
  final String storagePath;
}

/// Coordinates PDF / document uploads for the reference-resources admin
/// page. Mirrors the upload API exposed by `DocumentsService`.
class ReferenceResourceFileService {
  ReferenceResourceFileService._();

  /// Shared singleton instance.
  static final ReferenceResourceFileService instance =
      ReferenceResourceFileService._();

  /// Name of the Supabase bucket that holds reference-resource files.
  /// Pulled from [SupabaseConfig] so the value lives in one place.
  static String get bucketName => SupabaseConfig.referenceResourcesBucket;

  SupabaseClient get _client => Supabase.instance.client;

  /// Opens the system file picker limited to PDF / image types and
  /// returns the picked file (bytes + name + size) or null when the
  /// user cancels.
  Future<PickedResourceFile?> pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'doc', 'docx'],
      withData: true,
    );
    final file = result?.files.single;
    if (file == null) return null;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return PickedResourceFile(name: file.name, size: bytes.length, bytes: bytes);
  }

  /// Uploads [picked] to the reference-resources Supabase bucket and
  /// returns the resulting public URL along with metadata the caller
  /// needs to persist into Firestore.
  ///
  /// [resourceId] becomes the prefix of the storage path so files
  /// belonging to the same resource live together.
  Future<UploadedResourceFile> uploadPicked({
    required PickedResourceFile picked,
    required String resourceId,
  }) async {
    if (resourceId.trim().isEmpty) {
      throw ArgumentError('resourceId is required for upload.');
    }
    final safeName =
        picked.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path =
        '$resourceId/${DateTime.now().millisecondsSinceEpoch}-$safeName';
    try {
      await _client.storage.from(bucketName).uploadBinary(
            path,
            picked.bytes,
            fileOptions: FileOptions(
              contentType: _contentTypeFor(picked.name),
            ),
          );
    } on StorageException catch (e) {
      throw StateError(_explainUploadError(e));
    }
    final publicUrl = _client.storage.from(bucketName).getPublicUrl(path);
    return UploadedResourceFile(
      bytes: picked.bytes,
      fileName: picked.name,
      fileSize: picked.size,
      publicUrl: publicUrl,
      storagePath: path,
    );
  }

  /// Convenience wrapper: pick → upload → return metadata. Returns
  /// null when the user cancels the file picker.
  Future<UploadedResourceFile?> pickAndUpload({required String resourceId}) async {
    final picked = await pickFile();
    if (picked == null) return null;
    return uploadPicked(picked: picked, resourceId: resourceId);
  }

  /// Removes [storagePath] from the bucket. Best-effort: silent on
  /// failure so admin save flows aren't blocked by stray delete errors.
  Future<void> removeFromStorage(String storagePath) async {
    if (storagePath.trim().isEmpty) return;
    try {
      await _client.storage.from(bucketName).remove([storagePath]);
    } on StorageException catch (_) {
      // Intentionally swallowed — caller already persists Firestore
      // state and shouldn't see cascading errors from a stale object.
    }
  }

  /// Translates raw Supabase Storage errors into actionable messages
  /// the admin UI can surface in a snackbar.
  String _explainUploadError(StorageException e) {
    final msg = e.message.toLowerCase();
    if (e.statusCode == '404' || msg.contains('bucket not found')) {
      return 'Supabase bucket "$bucketName" was not found. Create a public bucket with that name in the Supabase dashboard.';
    }
    if (e.statusCode == '403' || msg.contains('not allowed')) {
      return 'Permission denied uploading to "$bucketName". '
          'Verify the bucket is Public and that INSERT/UPDATE/DELETE policies '
          'exist for the anon role.';
    }
    if (e.statusCode == '401' ||
        msg.contains('invalid api key') ||
        msg.contains('jwt')) {
      return 'Supabase rejected the API key. Use the legacy "anon" JWT '
          '(starts with "eyJhbGciOi...") instead of the new '
          '"sb_publishable_..." key.';
    }
    return 'Upload failed: ${e.message}';
  }

  /// Picks a sensible MIME type so the file opens cleanly when a user
  /// taps the public URL from a browser.
  String _contentTypeFor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.doc')) return 'application/msword';
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    return 'application/octet-stream';
  }
}

/// Value object for a file returned by the OS file picker. Made
/// public so callers (e.g. tests) can build instances directly.
class PickedResourceFile {
  const PickedResourceFile({
    required this.name,
    required this.size,
    required this.bytes,
  });

  final String name;
  final int size;
  final Uint8List bytes;
}
