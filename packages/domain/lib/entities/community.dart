import 'package:meta/meta.dart';

/// Pure Dart community post, comment, and moderation state entities.

enum CommunityPostStatus {
  pending('pending', 'Pending Approval'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected');

  const CommunityPostStatus(this.value, this.label);

  final String value;
  final String label;

  static CommunityPostStatus fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final v in CommunityPostStatus.values) {
      if (v.value == normalized) return v;
    }
    return CommunityPostStatus.approved;
  }
}

@immutable
class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.title,
    required this.body,
    this.channelId = 'general',
    this.channelName = 'General',
    this.status = CommunityPostStatus.pending,
    this.authorPhotoUrl = '',
    this.likesCount = 0,
    this.commentsCount = 0,
    this.likedBy = const <String>[],
    this.isHidden = false,
    this.rejectionReason = '',
    this.createdAt,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String title;
  final String body;
  final String channelId;
  final String channelName;
  final CommunityPostStatus status;
  final String authorPhotoUrl;
  final int likesCount;
  final int commentsCount;
  final List<String> likedBy;
  final bool isHidden;
  final String rejectionReason;
  final DateTime? createdAt;
}

@immutable
class CommunityComment {
  const CommunityComment({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.authorName,
    required this.body,
    this.createdAt,
  });

  final String id;
  final String postId;
  final String authorId;
  final String authorName;
  final String body;
  final DateTime? createdAt;
}
