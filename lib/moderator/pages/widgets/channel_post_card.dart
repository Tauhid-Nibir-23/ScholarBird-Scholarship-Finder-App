// Card showing a single channel-scoped community post.
//
// The card shows the title, author, body excerpt, channel tag and a
// comments list. A moderator/admin can post a new comment inline or
// delete an existing comment they authored.

library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../moderator_palette.dart';
import '../../services/community_service.dart';

class ChannelPostCard extends StatefulWidget {
  const ChannelPostCard({
    super.key,
    required this.post,
    required this.channelId,
  });

  final CommunityPostSummary post;
  final String channelId;

  @override
  State<ChannelPostCard> createState() => _ChannelPostCardState();
}

class _ChannelPostCardState extends State<ChannelPostCard> {
  final TextEditingController _commentController = TextEditingController();
  bool _busy = false;
  bool _expanded = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _commentController.text.trim();
    if (content.isEmpty) return;
    setState(() => _busy = true);
    try {
      await CommunityService.instance.postCommentForCurrentUser(
        postId: widget.post.id,
        content: content,
      );
      _commentController.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Comment posted.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not post comment: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateFormat fmt = DateFormat('MMM d, h:mm a');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ModeratorPalette.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  widget.post.authorRole == 'admin'
                      ? Icons.shield_outlined
                      : Icons.campaign_rounded,
                  color: ModeratorPalette.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.post.authorName,
                      style: const TextStyle(
                        color: ModeratorPalette.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.post.authorRole} · ${widget.post.createdAt == null ? 'just now' : fmt.format(widget.post.createdAt!)}',
                      style: const TextStyle(
                        color: ModeratorPalette.body,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            widget.post.title,
            style: const TextStyle(
              color: ModeratorPalette.heading,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.post.content,
            style: const TextStyle(
              color: ModeratorPalette.heading,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              _Pill(icon: Icons.thumb_up_alt_outlined, label: '${widget.post.likes}'),
              const SizedBox(width: 8),
              _Pill(
                icon: Icons.chat_bubble_outline_rounded,
                label: '${widget.post.comments}',
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(_expanded ? 'Hide comments' : 'Show comments'),
                style: TextButton.styleFrom(
                  foregroundColor: ModeratorPalette.primary,
                ),
              ),
            ],
          ),
          if (_expanded) _CommentsSection(postId: widget.post.id),
          if (_expanded) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    minLines: 1,
                    maxLines: 3,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      hintText: 'Write a comment…',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: ModeratorPalette.border,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: ModeratorPalette.border,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _send,
                  style: FilledButton.styleFrom(
                    backgroundColor: ModeratorPalette.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 16),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: ModeratorPalette.body),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: ModeratorPalette.body,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentsSection extends StatelessWidget {
  const _CommentsSection({required this.postId});
  final String postId;

  @override
  Widget build(BuildContext context) {
    final String? currentUid = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<List<CommunityComment>>(
      stream: CommunityService.instance.watchComments(postId),
      builder: (context, snap) {
        final comments = snap.data ?? const <CommunityComment>[];
        if (snap.connectionState == ConnectionState.waiting &&
            comments.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        if (comments.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No comments yet. Be the first to respond.',
              style: TextStyle(color: ModeratorPalette.body, fontSize: 12),
            ),
          );
        }
        final DateFormat fmt = DateFormat('MMM d, h:mm a');
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: comments.map((c) {
              final bool canDelete = currentUid != null && currentUid == c.createdBy;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ModeratorPalette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${c.authorName} · ${c.authorRole}',
                            style: const TextStyle(
                              color: ModeratorPalette.heading,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Text(
                          c.createdAt == null
                              ? 'just now'
                              : fmt.format(c.createdAt!),
                          style: const TextStyle(
                            color: ModeratorPalette.body,
                            fontSize: 11,
                          ),
                        ),
                        if (canDelete) ...<Widget>[
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: ModeratorPalette.danger,
                            ),
                            tooltip: 'Delete comment',
                            onPressed: () async {
                              try {
                                await CommunityService.instance.deleteComment(
                                  postId: postId,
                                  commentId: c.id,
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Could not delete: $e')),
                                );
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.content,
                      style: const TextStyle(
                        color: ModeratorPalette.heading,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}