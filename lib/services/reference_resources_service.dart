/// Coordinates reads and writes for the public `reference_resources` library.
///
/// Files are uploaded to Supabase Storage, while their metadata is kept in
/// Firebase Firestore. Firebase is already the authenticated app database and
/// its rules allow only admins to manage resources and signed-in students to
/// read published entries. Keeping the metadata here avoids Supabase anon-RLS
/// policies preventing a successful file upload from appearing in the app.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/reference_resource_model.dart';

class ReferenceResourcesService {
  ReferenceResourcesService._();

  static final ReferenceResourcesService instance =
      ReferenceResourcesService._();

  static const String _collection = 'reference_resources';

  CollectionReference<Map<String, dynamic>> get _resources =>
      FirebaseFirestore.instance.collection(_collection);

  /// Streams resources newest first. Students receive published resources;
  /// admins can request drafts as well.
  Stream<List<ReferenceResourceModel>> streamResources({
    bool publishedOnly = true,
    ReferenceResourceCategory? category,
  }) {
    final source = publishedOnly
        ? _resources.where('isPublished', isEqualTo: true).snapshots()
        : _resources.snapshots();
    return source.map((snapshot) {
      final items = snapshot.docs
          .map(ReferenceResourceModel.fromFirestore)
          .where((resource) => !publishedOnly || resource.isPublished)
          .where(
              (resource) => category == null || resource.category == category)
          .toList()
        ..sort((a, b) {
          final aTime = a.updatedAt ?? a.publishedAt;
          final bTime = b.updatedAt ?? b.publishedAt;
          if (aTime == null && bTime == null) return 0;
          if (aTime == null) return 1;
          if (bTime == null) return -1;
          return bTime.compareTo(aTime);
        });
      return items;
    });
  }

  Stream<ReferenceResourceModel?> streamResource(String id) {
    return _resources.doc(id).snapshots().map((snapshot) {
      if (!snapshot.exists) return null;
      return ReferenceResourceModel.fromFirestore(snapshot);
    });
  }

  /// Saves resource metadata after its file has been uploaded to Storage.
  Future<String> saveResource(ReferenceResourceModel resource) async {
    if (resource.title.trim().isEmpty) {
      throw ArgumentError('Title is required.');
    }
    if (resource.fileUrl.trim().isEmpty) {
      throw ArgumentError('File URL is required.');
    }

    final reference =
        resource.id.isEmpty ? _resources.doc() : _resources.doc(resource.id);
    final now = DateTime.now();
    final saved = resource.copyWith(
      id: reference.id,
      publishedAt: resource.publishedAt ?? (resource.isPublished ? now : null),
      updatedAt: now,
    );
    await reference.set(saved.toMap(), SetOptions(merge: true));
    return reference.id;
  }

  Future<void> setPublished(String id, bool published) {
    return _resources.doc(id).update(<String, dynamic>{
      'isPublished': published,
      'publishedAt': published ? FieldValue.serverTimestamp() : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> incrementDownloadCount(String id) {
    return _resources.doc(id).update(<String, dynamic>{
      'downloadCount': FieldValue.increment(1),
    });
  }

  Future<void> deleteResource(String id) => _resources.doc(id).delete();
}
