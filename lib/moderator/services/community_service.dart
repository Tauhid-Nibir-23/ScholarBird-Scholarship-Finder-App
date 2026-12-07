// Community service — channels, membership, channel-scoped posts, and
// per-post comments.
//
// Firestore layout:
//   community_channels/{channelId}
//     name, description, createdBy, createdAt, isHidden, memberCount
//   community_channels/{channelId}/members/{uid}
//     uid, channelId, joinedAt, role
//   community_posts/{postId}             (existing)
//     + channelId (when post belongs to a channel)
//   community_posts/{postId}/comments/{commentId}   (new subcollection)
//
// Rules live in firestore.rules; see `match /community_channels` and
// `match /community_posts/{postId}/comments`.

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../theme/app_theme.dart';

class CommunityChannel {
  const CommunityChannel({
    required this.id,
    required this.name,
    required this.description,
    required this.createdBy,
    required this.createdAt,
    this.isHidden = false,
    this.memberCount = 0,
  });

  final String id;
  final String name;
  final String description;
  final String createdBy;
  final DateTime? createdAt;
  final bool isHidden;
  final int memberCount;

  factory CommunityChannel.fromDoc(
    String id,
    Map<String, dynamic> data,
  ) {
    final raw = data['createdAt'];
    DateTime? created;
    if (raw is Timestamp) {
      created = raw.toDate();
    } else if (raw is DateTime) {
      created = raw;
    }
    return CommunityChannel(
      id: id,
      name: (data['name'] as String?)?.trim() ?? 'Untitled channel',
      description: (data['description'] as String?)?.trim() ?? '',
      createdBy: (data['createdBy'] as String?) ?? '',
      createdAt: created,
      isHidden: data['isHidden'] == true,
      memberCount: (data['memberCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class CommunityPostSummary {
  const CommunityPostSummary({
    required this.id,
    required this.title,
    required this.content,
    required this.authorName,
    required this.authorRole,
    required this.createdAt,
    required this.likes,
    required this.comments,
    this.channelId,
    this.accent,
  });

  final String id;
  final String title;
  final String content;
  final String authorName;
  final String authorRole;
  final DateTime? createdAt;
  final int likes;
  final int comments;
  final String? channelId;
  final int? accent;

  factory CommunityPostSummary.fromDoc(
    String id,
    Map<String, dynamic> data,
  ) {
    final raw = data['createdAt'];
    DateTime? created;
    if (raw is Timestamp) {
      created = raw.toDate();
    } else if (raw is DateTime) {
      created = raw;
    }
    return CommunityPostSummary(
      id: id,
      title: (data['title'] as String?) ?? '',
      content: (data['content'] as String?) ?? '',
      authorName: (data['authorName'] as String?) ?? 'Moderator',
      authorRole: (data['authorRole'] as String?) ?? 'moderator',
      createdAt: created,
      likes: (data['likes'] as num?)?.toInt() ?? 0,
      comments: (data['comments'] as num?)?.toInt() ?? 0,
      channelId: data['channelId'] as String?,
      accent: (data['accent'] as num?)?.toInt(),
    );
  }
}

class CommunityComment {
  const CommunityComment({
    required this.id,
    required this.content,
    required this.authorName,
    required this.authorRole,
    required this.createdAt,
    required this.createdBy,
  });

  final String id;
  final String content;
  final String authorName;
  final String authorRole;
  final DateTime? createdAt;
  final String createdBy;

  factory CommunityComment.fromDoc(
    String id,
    Map<String, dynamic> data,
  ) {
    final raw = data['createdAt'];
    DateTime? created;
    if (raw is Timestamp) {
      created = raw.toDate();
    } else if (raw is DateTime) {
      created = raw;
    }
    return CommunityComment(
      id: id,
      content: (data['content'] as String?) ?? '',
      authorName: (data['authorName'] as String?) ?? 'Member',
      authorRole: (data['authorRole'] as String?) ?? 'student',
      createdAt: created,
      createdBy: (data['createdBy'] as String?) ?? '',
    );
  }
}

class CommunityService {
  CommunityService._();
  static final CommunityService instance = CommunityService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _channelsRef =>
      _db.collection('community_channels');

  DocumentReference<Map<String, dynamic>> channelRef(String channelId) =>
      _channelsRef.doc(channelId);

  CollectionReference<Map<String, dynamic>> channelMembersRef(String channelId) =>
      _channelsRef.doc(channelId).collection('members');

  CollectionReference<Map<String, dynamic>> get _postsRef =>
      _db.collection('community_posts');

  CollectionReference<Map<String, dynamic>> postCommentsRef(String postId) =>
      _postsRef.doc(postId).collection('comments');

  // ─── Channels ────────────────────────────────────────────────────

  Stream<List<CommunityChannel>> watchChannels({bool includeHidden = false}) {
    Query<Map<String, dynamic>> q = _channelsRef.orderBy('createdAt', descending: true);
    if (!includeHidden) {
      q = q.where('isHidden', isEqualTo: false);
    }
    return q.snapshots().map(
          (s) =>
              s.docs.map((d) => CommunityChannel.fromDoc(d.id, d.data())).toList(),
        );
  }

  Future<String> createChannel({
    required String name,
    required String description,
    required String createdBy,
  }) async {
    final String trimmedName = name.trim();
    final String trimmedDesc = description.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Channel name cannot be empty.');
    }
    final DocumentReference<Map<String, dynamic>> ref = await _channelsRef.add({
      'name': trimmedName,
      'description': trimmedDesc,
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'isHidden': false,
      'memberCount': 0,
    });
    return ref.id;
  }

  Future<void> updateChannel({
    required String channelId,
    String? name,
    String? description,
    bool? isHidden,
    required String updatedBy,
  }) async {
    final Map<String, dynamic> patch = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': updatedBy,
    };
    if (name != null) patch['name'] = name.trim();
    if (description != null) patch['description'] = description.trim();
    if (isHidden != null) patch['isHidden'] = isHidden;
    await _channelsRef.doc(channelId).update(patch);
  }

  Future<void> joinChannel({
    required String channelId,
    required String uid,
    required String role,
  }) async {
    await _channelsRef.doc(channelId).collection('members').doc(uid).set({
      'uid': uid,
      'channelId': channelId,
      'role': role,
      'joinedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _channelsRef.doc(channelId).update({
      'memberCount': FieldValue.increment(1),
    });
  }

  Future<void> leaveChannel({
    required String channelId,
    required String uid,
  }) async {
    await _channelsRef.doc(channelId).collection('members').doc(uid).delete();
    try {
      await _channelsRef.doc(channelId).update({
        'memberCount': FieldValue.increment(-1),
      });
    } on FirebaseException {
      // If memberCount went below zero the server rejects the
      // decrement; clamp to zero instead.
      await _channelsRef.doc(channelId).set({'memberCount': 0}, SetOptions(merge: true));
    }
  }

  Stream<List<String>> watchMembershipChannelIds(String uid) {
    return _db
        .collectionGroup('members')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((s) => s.docs.map((d) => d.data()['channelId'] as String? ?? '').where((e) => e.isNotEmpty).toList());
  }

  // ─── Posts ───────────────────────────────────────────────────────

  Stream<List<CommunityPostSummary>> watchChannelPosts(String channelId) {
    return _postsRef
        .where('channelId', isEqualTo: channelId)
        .where('isHidden', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => CommunityPostSummary.fromDoc(d.id, d.data()))
              .toList(),
        );
  }

  Future<String> createPost({
    required String title,
    required String content,
    String? channelId,
    required String authorUid,
    required String authorName,
    required String authorRole,
  }) async {
    final ref = await _postsRef.add({
      'authorRole': authorRole,
      'authorName': authorName,
      'title': title.trim(),
      'content': content.trim(),
      'likes': 0,
      'comments': 0,
      'accent': AppColors.primary.toARGB32(),
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': authorUid,
      if (channelId != null) 'channelId': channelId,
    });
    return ref.id;
  }

  Future<void> deletePost(String postId) async {
    await _postsRef.doc(postId).delete();
  }

  // ─── Comments ────────────────────────────────────────────────────

  Stream<List<CommunityComment>> watchComments(String postId) {
    return postCommentsRef(postId)
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => CommunityComment.fromDoc(d.id, d.data()))
              .toList(),
        );
  }

  Future<String> postComment({
    required String postId,
    required String content,
    required String authorUid,
    required String authorName,
    required String authorRole,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Comment cannot be empty.');
    }
    final ref = await postCommentsRef(postId).add({
      'content': trimmed,
      'authorName': authorName,
      'authorRole': authorRole,
      'createdBy': authorUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await _postsRef.doc(postId).update({
      'comments': FieldValue.increment(1),
    });
    return ref.id;
  }

  Future<void> deleteComment({
    required String postId,
    required String commentId,
  }) async {
    await postCommentsRef(postId).doc(commentId).delete();
    try {
      await _postsRef.doc(postId).update({
        'comments': FieldValue.increment(-1),
      });
    } on FirebaseException {
      await _postsRef.doc(postId).set({'comments': 0}, SetOptions(merge: true));
    }
  }

  // ─── Helpers ─────────────────────────────────────────────────────

  /// Resolve the best display name for a signed-in user.
  String _displayNameFor(User user) {
    final display = user.displayName?.trim();
    if (display != null && display.isNotEmpty) return display;
    final email = user.email;
    if (email != null && email.contains('@')) return email.split('@').first;
    return 'Moderator';
  }

  /// Resolve the best role label for a signed-in user.
  Future<String> _resolveRoleFor(User user) async {
    final snap = await _db.collection('users').doc(user.uid).get();
    final role = snap.data()?['role'];
    if (role == 'admin') return 'admin';
    if (role == 'moderator') return 'moderator';
    return 'student';
  }

  Future<String> createPostForCurrentUser({
    required String title,
    required String content,
    String? channelId,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('You must be signed in to post.');
    }
    final role = await _resolveRoleFor(user);
    return createPost(
      title: title,
      content: content,
      channelId: channelId,
      authorUid: user.uid,
      authorName: _displayNameFor(user),
      authorRole: role,
    );
  }

  Future<String> postCommentForCurrentUser({
    required String postId,
    required String content,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('You must be signed in to comment.');
    }
    final role = await _resolveRoleFor(user);
    return postComment(
      postId: postId,
      content: content,
      authorUid: user.uid,
      authorName: _displayNameFor(user),
      authorRole: role,
    );
  }

  Future<void> joinChannelForCurrentUser({
    required String channelId,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('You must be signed in to join a channel.');
    }
    final role = await _resolveRoleFor(user);
    await joinChannel(channelId: channelId, uid: user.uid, role: role);
  }

  Future<void> leaveChannelForCurrentUser({required String channelId}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await leaveChannel(channelId: channelId, uid: user.uid);
  }
}
