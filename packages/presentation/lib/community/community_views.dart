import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../subscription/subscription_views.dart';

class CommunityFeedView extends StatefulWidget {
  const CommunityFeedView({super.key});

  @override
  State<CommunityFeedView> createState() => _CommunityFeedViewState();
}

class _CommunityFeedViewState extends State<CommunityFeedView> {
  String _channel = 'all';

  Future<void> _openComposer({CommunityPost? editing}) async {
    final deps = ScholarBirdScope.of(context);
    final user = deps.authRepository.currentUser;
    if (user == null) return;

    final profile = await deps.userRepository.fetchProfile(user.uid);
    final isStaff = profile?.role.isStaff ?? false;
    if (!mounted) return;
    final isPremium = SubscriptionScope.of(context).isPremium;
    if (editing == null && !isStaff && !isPremium) {
      await PremiumGuard.promptUpgrade(
        context,
        feature: const PremiumFeatureUi(
          key: PremiumFeatureKey.aiChatAssistant,
          title: 'ScholarBird Pro Community',
          description:
              'Upgrade to ScholarBird Pro to publish posts in the community.',
          icon: Icons.forum_outlined,
        ),
      );
      return;
    }

    final titleCtrl = TextEditingController(text: editing?.title ?? '');
    final bodyCtrl = TextEditingController(text: editing?.body ?? '');
    const selectedChannel = 'general';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(editing == null ? 'Create Community Post' : 'Edit Post'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bodyCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Share your story or question',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final title = titleCtrl.text.trim();
              final body = bodyCtrl.text.trim();
              if (title.isEmpty || body.isEmpty) return;
              try {
                if (editing == null) {
                  final roleLabel = switch (profile?.role ?? UserRole.student) {
                    UserRole.admin => 'admin',
                    UserRole.moderator => 'moderator',
                    UserRole.student => 'student',
                  };
                  await deps.communityRepository.createPost(
                    authorId: user.uid,
                    authorName:
                        user.displayName.isEmpty ? 'Student' : user.displayName,
                    authorRole: roleLabel,
                    title: title,
                    body: body,
                    channelId: selectedChannel,
                  );
                } else {
                  await deps.communityRepository.updatePost(
                    editing.id,
                    title: title,
                    body: body,
                  );
                }
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        editing == null
                            ? (isStaff
                                ? 'Post published.'
                                : 'Submitted for moderator approval.')
                            : 'Post updated.',
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Unable to save post: $e')),
                  );
                }
              }
            },
            child: Text(editing == null ? 'Submit' : 'Save'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _confirmDelete(CommunityPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Post'),
        content: const Text('Are you sure you want to delete this post?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ScholarBirdScope.of(context).communityRepository.deletePost(post.id);
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openComposer(),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('New Post'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Wrap(
              spacing: 8,
              children: ['all', 'general', 'scholarships', 'sop', 'visas']
                  .map((c) => ChoiceChip(
                        label: Text(c.toUpperCase()),
                        selected: _channel == c,
                        onSelected: (_) => setState(() => _channel = c),
                      ))
                  .toList(),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<CommunityPost>>(
              stream: deps.communityRepository
                  .watchApprovedPosts(channelId: _channel),
              builder: (ctx, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Text('Unable to load community feed: ${snap.error}'),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final posts = snap.data ?? const <CommunityPost>[];
                if (posts.isEmpty) {
                  return const Center(
                    child: Text('No approved community posts yet.'),
                  );
                }
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: posts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, idx) {
                        final post = posts[idx];
                        final liked = uid != null && post.likedBy.contains(uid);
                        final isAuthor = uid != null && post.authorId == uid;
                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    CommunityPostDetailView(post: post),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(post.authorName,
                                          style: AppText.label),
                                      const SizedBox(width: 8),
                                      Chip(label: Text(post.channelName)),
                                      const Spacer(),
                                      if (isAuthor) ...[
                                        IconButton(
                                          tooltip: 'Edit post',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () =>
                                              _openComposer(editing: post),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete post',
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: AppColors.danger,
                                          ),
                                          onPressed: () => _confirmDelete(post),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(post.title, style: AppText.title),
                                  const SizedBox(height: 6),
                                  Text(
                                    post.body,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.body,
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      TextButton.icon(
                                        onPressed: uid == null
                                            ? null
                                            : () => deps.communityRepository
                                                .toggleLike(post.id, uid),
                                        icon: Icon(
                                          liked
                                              ? Icons.favorite
                                              : Icons.favorite_border,
                                          size: 18,
                                        ),
                                        label: Text('${post.likesCount}'),
                                      ),
                                      const SizedBox(width: 12),
                                      Icon(
                                        Icons.chat_bubble_outline,
                                        size: 18,
                                        color: ScholarBirdColors.body,
                                      ),
                                      const SizedBox(width: 4),
                                      Text('${post.commentsCount}'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class CommunityPostDetailView extends StatefulWidget {
  const CommunityPostDetailView({super.key, required this.post});
  final CommunityPost post;

  @override
  State<CommunityPostDetailView> createState() =>
      _CommunityPostDetailViewState();
}

class _CommunityPostDetailViewState extends State<CommunityPostDetailView> {
  final _commentCtrl = TextEditingController();

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    final deps = ScholarBirdScope.of(context);
    final user = deps.authRepository.currentUser;
    if (user == null) return;
    _commentCtrl.clear();
    await deps.communityRepository.addComment(
      postId: widget.post.id,
      authorId: user.uid,
      authorName: user.displayName.isEmpty ? 'Student' : user.displayName,
      body: text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.post.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.post.authorName, style: AppText.label),
                    const SizedBox(height: 8),
                    Text(widget.post.body, style: AppText.body),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: StreamBuilder<List<CommunityComment>>(
                  stream:
                      deps.communityRepository.watchComments(widget.post.id),
                  builder: (_, snap) {
                    final comments = snap.data ?? const <CommunityComment>[];
                    if (comments.isEmpty) {
                      return const Center(child: Text('No comments yet.'));
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: comments.length,
                      itemBuilder: (_, idx) {
                        final c = comments[idx];
                        return ListTile(
                          title: Text(c.authorName, style: AppText.label),
                          subtitle: Text(c.body),
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Write a comment…',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.send),
                      onPressed: _sendComment,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
