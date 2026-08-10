import 'package:flutter/material.dart';

import '../../models/journey_post_model.dart';
import '../../services/journey_posts_service.dart';
import 'journey_post_detail_screen.dart';

const _background = Color(0xFFF5F7FB);
const _text = Color(0xFF1A1A2E);

class JourneyListScreen extends StatelessWidget {
  const JourneyListScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'Scholarship Journey',
            style: TextStyle(color: _text, fontWeight: FontWeight.w600),
          ),
          centerTitle: true,
        ),
        body: StreamBuilder<List<JourneyPost>>(
          stream: JourneyPostsService.instance.publishedPosts(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _message(
                context,
                Icons.error_outline,
                'Could not load journey posts',
                'Please check your connection and try again.',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final posts = snapshot.data!;
            if (posts.isEmpty) {
              return _message(
                context,
                Icons.menu_book_outlined,
                'No journey posts yet',
                'Published posts from the admin panel will appear here.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: posts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _JourneyCard(post: posts[index]),
            );
          },
        ),
      );

  Widget _message(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
  ) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52, color: Theme.of(context).primaryColor),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center),
          ]),
        ),
      );
}

class _JourneyCard extends StatelessWidget {
  const _JourneyCard({required this.post});

  final JourneyPost post;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _cover(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _preview(post.body),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _text.withValues(alpha: .72)),
                      ),
                      if (post.publishedAt != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _date(post.publishedAt!),
                          style: TextStyle(
                            fontSize: 12,
                            color: _text.withValues(alpha: .55),
                          ),
                        ),
                      ],
                    ]),
              ),
            ]),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => JourneyPostDetailScreen(post: post),
                  ),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: const Text('View details'),
              ),
            ),
          ]),
        ),
      );

  Widget _cover() {
    final url = post.coverImageUrl;
    if (url == null) return _fallbackCover();
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        url,
        width: 72,
        height: 72,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallbackCover(),
      ),
    );
  }

  Widget _fallbackCover() => const SizedBox(
        width: 72,
        height: 72,
        child: CircleAvatar(
          backgroundColor: Color(0xFFE8EFFF),
          child: Icon(Icons.timeline_rounded, color: Color(0xFF3157C9)),
        ),
      );
  String _preview(String body) {
    final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length > 150 ? '${text.substring(0, 150)}...' : text;
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.day}/${local.month}/${local.year} at $hour:$minute $suffix';
  }
}
