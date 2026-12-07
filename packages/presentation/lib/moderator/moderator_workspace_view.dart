import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../admin/web_scholarship_manager.dart';

class ModeratorWorkspaceView extends StatefulWidget {
  const ModeratorWorkspaceView({
    super.key,
    required this.onSignedOut,
  });

  final VoidCallback onSignedOut;

  @override
  State<ModeratorWorkspaceView> createState() => _ModeratorWorkspaceViewState();
}

class _ModeratorWorkspaceViewState extends State<ModeratorWorkspaceView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final isWeb = kIsWeb ||
        ScholarBirdScope.of(context).config.target == AppPlatformTarget.web;
    final destinations = <ScholarBirdNavDestination>[
      const ScholarBirdNavDestination(
        id: 'community',
        label: 'Community Queue',
        icon: Icons.forum_outlined,
        selectedIcon: Icons.forum_rounded,
      ),
      const ScholarBirdNavDestination(
        id: 'reports',
        label: 'Content Reports',
        icon: Icons.flag_outlined,
        selectedIcon: Icons.flag_rounded,
      ),
      if (isWeb)
        const ScholarBirdNavDestination(
          id: 'scholarships',
          label: 'Scholarships',
          icon: Icons.school_outlined,
          selectedIcon: Icons.school_rounded,
        ),
    ];

    final pages = <Widget>[
      const _CommunityQueueTab(),
      const _ReportsQueueTab(),
      if (isWeb) const WebScholarshipsManagementTab(isModeratorMode: true),
    ];
    final safeTab = _tab.clamp(0, pages.length - 1);

    return ScholarBirdAdaptiveShell(
      title: 'ScholarBird',
      subtitle: 'Moderator Workspace',
      destinations: destinations,
      selectedIndex: safeTab,
      onSelect: (idx) => setState(() => _tab = idx),
      trailingActions: [
        IconButton(
          tooltip: 'Sign out',
          icon: const Icon(Icons.logout),
          onPressed: () async {
            await ScholarBirdScope.of(context).authRepository.signOut();
            widget.onSignedOut();
          },
        ),
      ],
      body: pages[safeTab],
    );
  }
}

class _CommunityQueueTab extends StatelessWidget {
  const _CommunityQueueTab();

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return StreamBuilder<List<CommunityPost>>(
      stream: deps.communityRepository.watchPendingPosts(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(
            message: 'Loading pending community posts…',
          );
        }
        final posts = snap.data ?? const <CommunityPost>[];
        if (posts.isEmpty) {
          return const ScholarBirdStateView.empty(
            icon: Icons.check_circle_outline,
            title: 'Queue Clear',
            message: 'No posts awaiting moderation.',
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: posts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, idx) {
                final p = posts[idx];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(p.title, style: AppText.title),
                            ),
                            const SizedBox(width: 8),
                            const ScholarBirdStatusBadge(
                              label: 'Pending Review',
                              tone: ScholarBirdTone.warning,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('By ${p.authorName}', style: AppText.caption),
                        const SizedBox(height: 8),
                        Text(p.body, style: AppText.body),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () => deps.communityRepository
                                  .moderatePost(p.id, approve: true),
                              icon: const Icon(Icons.check, size: 18),
                              label: const Text('Approve'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  deps.communityRepository.moderatePost(
                                p.id,
                                approve: false,
                                rejectionReason:
                                    'Does not meet community guidelines.',
                              ),
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text('Reject'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ReportsQueueTab extends StatelessWidget {
  const _ReportsQueueTab();

  ScholarBirdTone _priorityTone(ReportPriority priority) {
    return switch (priority) {
      ReportPriority.urgent || ReportPriority.high => ScholarBirdTone.danger,
      ReportPriority.medium => ScholarBirdTone.warning,
      ReportPriority.low => ScholarBirdTone.neutral,
    };
  }

  Future<void> _openActionDialog(
    BuildContext context,
    ContentReport report,
  ) async {
    var status = ReportStatus.inReview;
    ReportResolution? resolution;
    final notesCtrl = TextEditingController(text: report.moderatorNotes);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Moderate ${report.contentType.label} Report'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<ReportStatus>(
                  isExpanded: true,
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Target Status'),
                  items: const [
                    ReportStatus.inReview,
                    ReportStatus.resolved,
                    ReportStatus.dismissed,
                    ReportStatus.awaitingAdmin,
                  ]
                      .map((s) =>
                          DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setModalState(() {
                      status = v;
                      if (v == ReportStatus.dismissed) {
                        resolution = ReportResolution.noAction;
                      } else if (v == ReportStatus.resolved &&
                          resolution == null) {
                        resolution = ReportResolution.contentHidden;
                      } else if (v == ReportStatus.awaitingAdmin) {
                        resolution = ReportResolution.referredToAdmin;
                      }
                    });
                  },
                ),
                if (status == ReportStatus.resolved ||
                    status == ReportStatus.dismissed) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ReportResolution>(
                    isExpanded: true,
                    initialValue: resolution,
                    decoration: const InputDecoration(labelText: 'Resolution'),
                    items: ReportResolution.values
                        .map((r) =>
                            DropdownMenuItem(value: r, child: Text(r.label)))
                        .toList(),
                    onChanged: (v) => setModalState(() => resolution = v),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(labelText: 'Moderator Notes'),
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
                try {
                  final action = ModerationAction(
                    targetStatus: status,
                    resolution: resolution,
                    notes: notesCtrl.text.trim(),
                    assignToSelf: true,
                  );
                  await ScholarBirdScope.of(context)
                      .moderationRepository
                      .applyModerationAction(
                        report: report,
                        action: action,
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$e')),
                    );
                  }
                }
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return StreamBuilder<List<ContentReport>>(
      stream: deps.moderationRepository.watchReports(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(
            message: 'Loading content reports…',
          );
        }
        final reports = snap.data ?? const <ContentReport>[];
        if (reports.isEmpty) {
          return const ScholarBirdStateView.empty(
            icon: Icons.verified_user_outlined,
            title: 'No Reports Pending',
            message: 'No moderation reports in queue.',
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: reports.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, idx) {
                final r = reports[idx];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${r.contentType.label} · ${r.reason.label}',
                                    style: AppText.title,
                                  ),
                                  ScholarBirdStatusBadge(
                                    label: r.priority.label,
                                    tone: _priorityTone(r.priority),
                                  ),
                                  ScholarBirdStatusBadge(
                                    label: r.status.label,
                                    tone: r.status == ReportStatus.resolved
                                        ? ScholarBirdTone.success
                                        : ScholarBirdTone.info,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(r.description, style: AppText.body),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: () => _openActionDialog(context, r),
                          child: const Text('Review'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
