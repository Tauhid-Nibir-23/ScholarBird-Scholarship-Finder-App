import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/journey_post_model.dart';

class JourneyPostsService {
  JourneyPostsService._();

  static final instance = JourneyPostsService._();
  static const _collection = 'journey_posts';

  CollectionReference<Map<String, dynamic>> get _posts =>
      FirebaseFirestore.instance.collection(_collection);

  /// The exact query permitted for students: only posts explicitly published
  /// by the admin are requested from Firestore.
  Stream<List<JourneyPost>> publishedPosts() =>
      _posts.where('is_published', isEqualTo: true).snapshots().map((snapshot) {
        final posts = snapshot.docs
            .map(JourneyPost.fromDocument)
            .where((post) => post.title.isNotEmpty && post.body.isNotEmpty)
            .toList();
        posts.sort((a, b) => (b.publishedAt ?? DateTime(0))
            .compareTo(a.publishedAt ?? DateTime(0)));
        return posts;
      });

  Stream<List<JourneyPost>> adminPosts() => _posts.snapshots().map((snapshot) {
        final posts = snapshot.docs.map(JourneyPost.fromDocument).toList();
        posts.sort((a, b) => (b.publishedAt ?? DateTime(0))
            .compareTo(a.publishedAt ?? DateTime(0)));
        return posts;
      });

  Future<void> save({
    String? id,
    required String title,
    required String body,
    String? coverImageUrl,
  }) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty || cleanBody.isEmpty) {
      throw ArgumentError('Title and story are required.');
    }
    final ref = id == null ? _posts.doc() : _posts.doc(id);
    await ref.set({
      'title': cleanTitle,
      'body': cleanBody,
      'cover_image_url': coverImageUrl?.trim(),
      'is_published': true,
      'publishedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> delete(String id) => _posts.doc(id).delete();
}
