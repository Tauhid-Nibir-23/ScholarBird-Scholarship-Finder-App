// Composer for moderator-authored community posts.
//
// Writes into the `community_posts` collection with a `channelId`
// so the post belongs to a specific channel. The composer is only
// shown to admins and moderators (the moderator shell already
// gates access).

import 'package:flutter/material.dart';

import '../../moderator_palette.dart';
import '../../services/community_service.dart';

class ModeratorPostComposer extends StatefulWidget {
  const ModeratorPostComposer({
    super.key,
    required this.channelId,
    this.channelName,
  });

  final String channelId;
  final String? channelName;

  @override
  State<ModeratorPostComposer> createState() => _ModeratorPostComposerState();
}

class _ModeratorPostComposerState extends State<ModeratorPostComposer> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  bool _busy = false;
  bool _expanded = false;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (title.isEmpty || content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a title and body before posting.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await CommunityService.instance.createPostForCurrentUser(
        title: title,
        content: content,
        channelId: widget.channelId,
      );
      _titleController.clear();
      _contentController.clear();
      if (!mounted) return;
      setState(() => _expanded = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Posted to ${widget.channelName ?? 'channel'}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not post: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_expanded) {
      return _collapsedTile(context);
    }
    return _expandedForm(context);
  }

  Widget _collapsedTile(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _expanded = true),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: ModeratorPalette.border),
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ModeratorPalette.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.campaign_rounded,
                    color: ModeratorPalette.primary, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Share an update with the community…',
                  style: TextStyle(
                    color: ModeratorPalette.body,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const Icon(Icons.edit_rounded,
                  color: ModeratorPalette.primary, size: 20),
            ]),
          ),
        ),
      );

  Widget _expandedForm(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: ModeratorPalette.border),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ModeratorPalette.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.shield_outlined,
                    color: ModeratorPalette.primary, size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Post as moderator',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: ModeratorPalette.heading,
                        )),
                    Text(
                      'Visible to everyone in the home community feed.',
                      style: TextStyle(
                          fontSize: 12, color: ModeratorPalette.body),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close composer',
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _expanded = false;
                          _titleController.clear();
                          _contentController.clear();
                        }),
                icon: const Icon(Icons.close_rounded,
                    color: ModeratorPalette.body, size: 20),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _titleController,
              enabled: !_busy,
              maxLength: 90,
              decoration: InputDecoration(
                hintText: 'Title (e.g. Scholarship deadline reminder)',
                hintStyle: const TextStyle(color: ModeratorPalette.body),
                filled: true,
                fillColor: ModeratorPalette.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: ModeratorPalette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: ModeratorPalette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      const BorderSide(color: ModeratorPalette.primary),
                ),
                counterStyle: const TextStyle(color: ModeratorPalette.body),
              ),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: ModeratorPalette.heading,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _contentController,
              enabled: !_busy,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: 'Write your announcement or guidance here…',
                hintStyle: const TextStyle(color: ModeratorPalette.body),
                filled: true,
                fillColor: ModeratorPalette.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: ModeratorPalette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: ModeratorPalette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      const BorderSide(color: ModeratorPalette.primary),
                ),
              ),
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: ModeratorPalette.heading,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _expanded = false;
                            _titleController.clear();
                            _contentController.clear();
                          }),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Cancel'),
                  style: TextButton.styleFrom(
                    foregroundColor: ModeratorPalette.body,
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: _busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 16),
                  label: Text(_busy ? 'Posting…' : 'Publish'),
                  style: FilledButton.styleFrom(
                    backgroundColor: ModeratorPalette.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}
