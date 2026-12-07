// Channel detail view — header, member list, post feed, and composer.
//
// Reads the channel document, posts scoped to `channelId`, and
// exposes join/leave + post actions. Used by the moderator
// community page.

library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../moderator_palette.dart';
import '../../services/community_service.dart';
import 'channel_post_card.dart';
import 'moderator_post_composer.dart';

class ChannelFeedView extends StatefulWidget {
  const ChannelFeedView({super.key, required this.channel});
  final CommunityChannel channel;

  @override
  State<ChannelFeedView> createState() => _ChannelFeedViewState();
}

class _ChannelFeedViewState extends State<ChannelFeedView> {
  Future<void> _join() async {
    try {
      await CommunityService.instance.joinChannelForCurrentUser(
        channelId: widget.channel.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Joined ${widget.channel.name}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not join: $e')),
      );
    }
  }

  Future<void> _leave() async {
    try {
      await CommunityService.instance.leaveChannelForCurrentUser(
        channelId: widget.channel.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Left ${widget.channel.name}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not leave: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateFormat fmt = DateFormat('MMM d, y');
    final String? currentUid = FirebaseAuth.instance.currentUser?.uid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Header(channel: widget.channel, joined: false, onJoin: _join, onLeave: _leave),
        const SizedBox(height: 16),
        StreamBuilder<List<CommunityPostSummary>>(
          stream: CommunityService.instance.watchChannelPosts(widget.channel.id),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                (snap.data == null || snap.data!.isEmpty)) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final posts = snap.data ?? const <CommunityPostSummary>[];
            if (posts.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: ModeratorPalette.border),
                ),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.forum_outlined,
                      size: 36,
                      color: ModeratorPalette.primary.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No posts in this channel yet',
                      style: TextStyle(
                        color: ModeratorPalette.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Be the first to share an update with this channel.',
                      style: TextStyle(color: ModeratorPalette.body, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: <Widget>[
                for (final p in posts) ...<Widget>[
                  ChannelPostCard(post: p, channelId: widget.channel.id),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        ModeratorPostComposer(
          channelId: widget.channel.id,
          channelName: widget.channel.name,
        ),
        const SizedBox(height: 16),
        Text(
          'Created ${widget.channel.createdAt == null ? 'recently' : fmt.format(widget.channel.createdAt!)}',
          style: const TextStyle(color: ModeratorPalette.body, fontSize: 11),
        ),
        if (currentUid == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Sign in to join or comment.',
              style: TextStyle(color: ModeratorPalette.body, fontSize: 11),
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.channel,
    required this.joined,
    required this.onJoin,
    required this.onLeave,
  });

  final CommunityChannel channel;
  final bool joined;
  final VoidCallback onJoin;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF1E3A8A), Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.tag_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      channel.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${channel.memberCount} members',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (joined)
                FilledButton.tonalIcon(
                  onPressed: onLeave,
                  icon: const Icon(Icons.exit_to_app_rounded, size: 16),
                  label: const Text('Leave'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: onJoin,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Join'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: ModeratorPalette.primary,
                  ),
                ),
            ],
          ),
          if (channel.description.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              channel.description,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}