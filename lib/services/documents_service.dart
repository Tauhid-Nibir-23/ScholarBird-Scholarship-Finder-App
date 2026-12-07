/// Coordinates Firestore metadata + server-mediated private Supabase Storage
/// operations for the user `documents` subcollection.
///
/// Security model:
/// - Client uploads, signed read URLs, and deletions go through Firebase Cloud
///   Functions (`createDocumentUploadUrl`, `finalizeDocumentUpload`,
///   `getDocumentSignedDownloadUrl`, `deleteUserDocument`).
/// - No Supabase `service_role` keys exist in client code, and no direct `anon`
///   or public URL access is used for new document uploads.
library;

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:scholarbird_data/scholarbird_data.dart';

import '../models/document_model.dart';
import 'supabase_config.dart';

class _PickedFile {
  const _PickedFile({
    required this.name,
    required this.size,
    required this.bytes,
  });

  final String name;
  final int size;
  final Uint8List bytes;
}

class DocumentsService {
  DocumentsService._();

  static final DocumentsService instance = DocumentsService._();

  static const String bucketName = SupabaseConfig.documentsBucket;
  static const int maxBytes = PrivateDocumentStorageService.maxFileSizeBytes;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final PrivateDocumentStorageService _privateStorage =
      PrivateDocumentStorageService(
    functionsGateway: CrossPlatformFunctionsGateway(),
  );

  CollectionReference<Map<String, dynamic>>? _collection() {
    final user = _auth.currentUser;
    if (user == null) return null;
    return _firestore.collection('users').doc(user.uid).collection('documents');
  }

  Stream<List<DocumentModel>> streamDocuments() {
    final collection = _collection();
    if (collection == null) {
      return Stream<List<DocumentModel>>.value(
        DocumentType.values.map(_emptyFor).toList(growable: false),
      );
    }
    return collection.snapshots().map((snapshot) {
      final byId = <String, DocumentModel>{
        for (final doc in snapshot.docs)
          doc.id: DocumentModel.fromFirestore(doc),
      };
      return DocumentType.values
          .map((type) => byId[type.firestoreId] ?? _emptyFor(type))
          .toList(growable: false);
    });
  }

  Future<void> saveDocument(
    DocumentModel document, {
    bool pickFile = false,
  }) async {
    final collection = _collection();
    if (collection == null) {
      throw StateError('No authenticated user available for document upload.');
    }

    if (pickFile) {
      final picked = await _pickFile();
      if (picked == null) return;
      if (picked.bytes.isEmpty || picked.bytes.length > maxBytes) {
        throw StateError('Document must be between 1 byte and 10 MB.');
      }
      await _privateStorage.uploadDocument(
        documentType: document.type.firestoreId,
        fileName: picked.name,
        bytes: picked.bytes,
      );
      return;
    }

    await collection.doc(document.type.firestoreId).set(
          document.toMap(),
          SetOptions(merge: true),
        );
  }

  /// Resolves a fresh short-lived signed download URL for [document].
  ///
  /// Refreshes on every call so expired signed URLs never leave broken links.
  Future<String> resolveViewUrl(DocumentModel document) async {
    if (document.storagePath != null &&
        document.storagePath!.trim().isNotEmpty) {
      final signed = await _privateStorage.getSignedDownloadUrl(
        documentType: document.type.firestoreId,
      );
      return signed.signedUrl;
    }

    final legacyUrl = document.downloadUrl?.trim() ?? '';
    if (legacyUrl.contains('/storage/v1/object/public/documents/')) {
      final signed = await _privateStorage.getSignedDownloadUrl(
        documentType: document.type.firestoreId,
      );
      return signed.signedUrl;
    }

    if (legacyUrl.isNotEmpty) {
      return legacyUrl;
    }
    throw StateError('No document file is available to view.');
  }

  Future<_PickedFile?> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      withData: true,
    );
    final file = result?.files.single;
    if (file == null) return null;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return _PickedFile(name: file.name, size: bytes.length, bytes: bytes);
  }

  Future<void> deleteDocument(DocumentType type) async {
    if (_auth.currentUser == null) return;
    await _privateStorage.deleteDocument(documentType: type.firestoreId);
  }

  DocumentModel _emptyFor(DocumentType type) => DocumentModel(type: type);
}
