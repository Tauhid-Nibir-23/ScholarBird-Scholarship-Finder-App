import 'package:cloud_firestore/cloud_firestore.dart';

class JourneyPost {
  const JourneyPost({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    this.coverImageUrl,
  });

  final String id;
  final String title;
  final String body;
  final DateTime? publishedAt;
  final String? coverImageUrl;

  factory JourneyPost.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? const <String, dynamic>{};
    final timestamp = data['publishedAt'] ?? data['published_at'];
    return JourneyPost(
      id: document.id,
      title: (data['title'] ?? '').toString().trim(),
      body: (data['body'] ?? '').toString().trim(),
      publishedAt: timestamp is Timestamp
          ? timestamp.toDate()
          : timestamp is DateTime
              ? timestamp
              : timestamp is String
                  ? DateTime.tryParse(timestamp)
                  : null,
      coverImageUrl:
          _imageUrl(data['cover_image_url'] ?? data['coverImageUrl']),
    );
  }

  static String? _imageUrl(dynamic value) {
    final url = value?.toString().trim() ?? '';
    return url.isEmpty ? null : url;
  }
}
