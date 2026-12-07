import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../admin/web_applications_manager.dart';
import '../admin/web_scholarship_manager.dart';
import 'web_moderator_panel.dart';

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

  void _selectTab(int idx) {
    if (_tab != idx) {
      setState(() => _tab = idx);
    }
  }

  Future<void> _signOutAndLeave(ScholarBirdDependencies deps) async {
    await deps.authRepository.signOut();
    widget.onSignedOut();
  }

  Widget _buildUnauthorizedScaffold(
    ScholarBirdDependencies deps, {
    required String title,
    required String message,
    bool showRetry = false,
  }) {
    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(
        title: const Text('Moderator Workspace'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => _signOutAndLeave(deps),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScholarBirdStateView.error(
                title: title,
                message: message,
                actionLabel: showRetry ? 'Retry' : 'Back to Login',
                onAction: showRetry
                    ? () => setState(() {})
                    : () => _signOutAndLeave(deps),
              ),
              if (showRetry) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _signOutAndLeave(deps),
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Sign out'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final authUser = deps.authRepository.currentUser;
    if (authUser == null) {
      return _buildUnauthorizedScaffold(
        deps,
        title: 'Moderator Sign-In Required',
        message: 'Sign in with an authorized Moderator account to continue.',
      );
    }

    return StreamBuilder<UserProfile?>(
      stream: deps.userRepository.watchProfile(authUser.uid),
      builder: (context, profileSnap) {
        if (profileSnap.connectionState == ConnectionState.waiting &&
            !profileSnap.hasData) {
          return const Scaffold(
            backgroundColor: ScholarBirdColors.background,
            body: ScholarBirdStateView.loading(
              message: 'Verifying moderator authorization…',
            ),
          );
        }
        if (profileSnap.hasError) {
          return _buildUnauthorizedScaffold(
            deps,
            title: 'Moderator Authorization Failed',
            message:
                'Could not verify your moderator role (${profileSnap.error}).',
            showRetry: true,
          );
        }
        final profile = profileSnap.data;
        if (profile == null ||
            !profile.role.isStaff ||
            profile.suspended ||
            profile.isBanned) {
          return _buildUnauthorizedScaffold(
            deps,
            title: 'Access Restricted',
            message:
                'Moderator or Administrator authorization is required to view this workspace.',
          );
        }

        final isWeb =
            kIsWeb || deps.config.target == AppPlatformTarget.web;
        final destinations = isWeb
            ? const <ScholarBirdNavDestination>[
                ScholarBirdNavDestination(
                  id: 'dashboard',
                  label: 'Dashboard',
                  icon: Icons.dashboard_outlined,
                  selectedIcon: Icons.dashboard_rounded,
                ),
                ScholarBirdNavDestination(
                  id: 'scholarships',
                  label: 'Scholarships',
                  icon: Icons.school_outlined,
                  selectedIcon: Icons.school_rounded,
                ),
                ScholarBirdNavDestination(
                  id: 'applications',
                  label: 'Applications',
                  icon: Icons.fact_check_outlined,
                  selectedIcon: Icons.fact_check_rounded,
                ),
                ScholarBirdNavDestination(
                  id: 'community',
                  label: 'Community Queue',
                  icon: Icons.forum_outlined,
                  selectedIcon: Icons.forum_rounded,
                ),
                ScholarBirdNavDestination(
                  id: 'reports',
                  label: 'Content Reports',
                  icon: Icons.flag_outlined,
                  selectedIcon: Icons.flag_rounded,
                ),
                ScholarBirdNavDestination(
                  id: 'profile',
                  label: 'Profile',
                  icon: Icons.person_outline_rounded,
                  selectedIcon: Icons.person_rounded,
                ),
              ]
            : const <ScholarBirdNavDestination>[
                ScholarBirdNavDestination(
                  id: 'community',
                  label: 'Community Queue',
                  icon: Icons.forum_outlined,
                  selectedIcon: Icons.forum_rounded,
                ),
                ScholarBirdNavDestination(
                  id: 'reports',
                  label: 'Content Reports',
                  icon: Icons.flag_outlined,
                  selectedIcon: Icons.flag_rounded,
                ),
              ];

        final pages = isWeb
            ? <Widget>[
                WebModeratorDashboardTab(
                  profile: profile,
                  onNavigateTab: _selectTab,
                ),
                const WebScholarshipsManagementTab(isModeratorMode: true),
                const WebApplicationsManagementTab(isModeratorMode: true),
                const _CommunityQueueTab(),
                const _ReportsQueueTab(),
                WebModeratorProfileTab(
                  profile: profile,
                  onSignedOut: widget.onSignedOut,
                  onNavigateTab: _selectTab,
                ),
              ]
            : const <Widget>[
                _CommunityQueueTab(),
                _ReportsQueueTab(),
              ];

        final safeTab = _tab.clamp(0, pages.length - 1);

        return ScholarBirdAdaptiveShell(
          title: 'ScholarBird',
          subtitle: 'Moderator Workspace',
          destinations: destinations,
          selectedIndex: safeTab,
          onSelect: _selectTab,
          trailingActions: [
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: () => _signOutAndLeave(deps),
            ),
          ],
          body: KeyedSubtree(
            key: ValueKey<int>(safeTab),
            child: pages[safeTab],
          ),
        );
      },
    );
  }
}

class _CommunityQueueTab extends StatelessWidget {
  const _CommunityQueueTab();

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return ColoredBox(
      color: ScholarBirdColors.background,
      child: StreamBuilder<List<CommunityPost>>(
        stream: deps.communityRepository.watchPendingPosts(),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const ScholarBirdStateView.loading(
              message: 'Loading pending community posts…',
            );
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ScholarBirdStateView.error(
                  title: 'Unable to Load Community Queue',
                  message:
                      'Could not load pending community posts (${snap.error}). Check Firestore permissions or connection.',
                ),
              ),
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
      ),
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
    return ColoredBox(
      color: ScholarBirdColors.background,
      child: StreamBuilder<List<ContentReport>>(
        stream: deps.moderationRepository.watchReports(),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const ScholarBirdStateView.loading(
              message: 'Loading content reports…',
            );
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ScholarBirdStateView.error(
                  title: 'Unable to Load Reports',
                  message:
                      'Could not load content reports (${snap.error}). Check Firestore permissions or connection.',
                ),
              ),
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
      ),
    );
  }
}
