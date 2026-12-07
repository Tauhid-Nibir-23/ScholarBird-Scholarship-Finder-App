// Moderator Community page.
//
// Combines three surfaces:
//   1. Browseable channels — moderators and admins can create new
//      channels; any signed-in user can join or leave. Joining
//      creates a record in `community_channels/{id}/members/{uid}`.
//   2. Selected channel feed — once a channel is selected, the
//      page shows the channel header, posts scoped to that channel,
//      and the moderator post composer.
//   3. Community reports queue — reports filed against the
//      community surface; moderators triage and assign.

library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../admin/widgets/admin_empty_state.dart';
import '../../admin/widgets/admin_section.dart';
import '../../models/moderation/content_report.dart';
import '../../models/moderation/report_content_type.dart';
import '../../services/moderator/reports_service.dart';
import '../moderator_palette.dart';
import '../services/community_service.dart';
import 'widgets/channel_feed_view.dart';
import 'widgets/moderator_report_detail_dialog.dart';
import 'widgets/moderator_report_row.dart';

class ModeratorCommunityPage extends StatefulWidget {
  const ModeratorCommunityPage({super.key});

  @override
  State<ModeratorCommunityPage> createState() => _ModeratorCommunityPageState();
}

class _ModeratorCommunityPageState extends State<ModeratorCommunityPage> {
  String? _selectedChannelId;

  Future<void> _createChannel() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Create community channel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Channels group posts around a topic (e.g. "Engineering in Europe", "IELTS prep").',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Channel name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (created != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Channel name is required.')),
      );
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final id = await CommunityService.instance.createChannel(
        name: name,
        description: descCtrl.text,
        createdBy: user.uid,
      );
      if (!mounted) return;
      setState(() => _selectedChannelId = id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not create channel: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const _CommunityHeader(),
            const SizedBox(height: 16),
            AdminSection(
              title: 'Channels',
              subtitle:
                  'Browse, join, or create channels. Selecting a channel shows its feed below.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _ChannelsToolbar(onCreate: _createChannel),
                  const SizedBox(height: 12),
                  _ChannelsList(
                    selectedChannelId: _selectedChannelId,
                    onSelect: (id) => setState(() => _selectedChannelId = id),
                  ),
                  const SizedBox(height: 16),
                  if (_selectedChannelId != null)
                    StreamBuilder<List<CommunityChannel>>(
                      stream: CommunityService.instance
                          .watchChannels(includeHidden: false),
                      builder: (context, snap) {
                        final channels = snap.data ?? const <CommunityChannel>[];
                        final selected = channels.firstWhere(
                          (c) => c.id == _selectedChannelId,
                          orElse: () => CommunityChannel(
                            id: _selectedChannelId!,
                            name: 'Loading…',
                            description: '',
                            createdBy: '',
                            createdAt: null,
                          ),
                        );
                        return ChannelFeedView(channel: selected);
                      },
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: ModeratorPalette.border),
                      ),
                      child: Column(
                        children: <Widget>[
                          Icon(
                            Icons.forum_outlined,
                            size: 32,
                            color: ModeratorPalette.primary.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Select a channel above to see its feed and post.',
                            style: TextStyle(
                              color: ModeratorPalette.heading,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'You can browse public channels or create a new one.',
                            style: TextStyle(
                              color: ModeratorPalette.body,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AdminSection(
              title: 'Community reports',
              subtitle:
                  'Reports filed against community content. Moderators triage and assign.',
              child: const _CommunityReportsList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityHeader extends StatelessWidget {
  const _CommunityHeader();
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const <Widget>[
        Text(
          'Community',
          style: TextStyle(
            color: ModeratorPalette.heading,
            fontWeight: FontWeight.w700,
            fontSize: 24,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Manage channels, post updates, and review community reports. Join or create channels to organize posts around topics.',
          style: TextStyle(color: ModeratorPalette.body, fontSize: 13),
        ),
      ],
    );
  }
}

class _ChannelsToolbar extends StatelessWidget {
  const _ChannelsToolbar({required this.onCreate});
  final VoidCallback onCreate;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            'Public channels',
            style: TextStyle(
              color: ModeratorPalette.heading,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ),
        FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New channel'),
          style: FilledButton.styleFrom(
            backgroundColor: ModeratorPalette.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
      ],
    );
  }
}

class _ChannelsList extends StatelessWidget {
  const _ChannelsList({
    required this.selectedChannelId,
    required this.onSelect,
  });
  final String? selectedChannelId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CommunityChannel>>(
      stream: CommunityService.instance.watchChannels(includeHidden: false),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting &&
            (snap.data == null || snap.data!.isEmpty)) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final channels = snap.data ?? const <CommunityChannel>[];
        if (channels.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ModeratorPalette.border),
            ),
            child: const Text(
              'No channels yet. Click "New channel" to create the first one.',
              style: TextStyle(color: ModeratorPalette.body, fontSize: 13),
            ),
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: channels.map((c) {
            final bool selected = c.id == selectedChannelId;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onSelect(c.id),
              child: Container(
                width: 240,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? ModeratorPalette.primary
                        : ModeratorPalette.border,
                    width: selected ? 2 : 1,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: ModeratorPalette.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.tag_rounded,
                            color: ModeratorPalette.primary,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ModeratorPalette.heading,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (c.description.isNotEmpty)
                      Text(
                        c.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ModeratorPalette.body,
                          fontSize: 12,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      '${c.memberCount} members',
                      style: const TextStyle(
                        color: ModeratorPalette.body,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _CommunityReportsList extends StatelessWidget {
  const _CommunityReportsList();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ContentReport>>(
      stream: ReportsService.instance.watchByType(
        ReportContentType.community,
      ),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final reports = snap.data ?? const <ContentReport>[];
        if (reports.isEmpty) {
          return const AdminEmptyState(
            icon: Icons.shield_outlined,
            title: 'No community reports',
            message: 'Reports against community content show up here for triage.',
          );
        }
        return Column(
          children: reports
              .map(
                (r) => ModeratorReportRow(
                  report: r,
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => ModeratorReportDetailDialog(reportId: r.id),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}
