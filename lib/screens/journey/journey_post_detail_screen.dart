import 'package:flutter/material.dart';

import '../../models/journey_post_model.dart';

const _background = Color(0xFFF5F7FB);
const _text = Color(0xFF1A1A2E);

class JourneyPostDetailScreen extends StatelessWidget {
  const JourneyPostDetailScreen({required this.post, super.key});

  final JourneyPost post;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _text),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text(
            'Scholarship Journey',
            style: TextStyle(color: _text, fontWeight: FontWeight.w600),
          ),
          centerTitle: true,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (post.coverImageUrl != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          post.coverImageUrl!,
                          width: double.infinity,
                          height: 210,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ] else
                      const CircleAvatar(
                        backgroundColor: Color(0xFFE8EFFF),
                        child: Icon(Icons.timeline_rounded,
                            color: Color(0xFF3157C9)),
                      ),
                    const SizedBox(height: 14),
                    Text(
                      post.title,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    if (post.publishedAt != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _date(post.publishedAt!),
                        style: TextStyle(color: _text.withValues(alpha: .58)),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SelectableText(
                      post.body,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 16,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  String _date(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.day}/${local.month}/${local.year} at $hour:$minute $suffix';
  }
}
