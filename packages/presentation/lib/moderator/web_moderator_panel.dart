import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../admin/web_admin_components.dart';

/// Web-only Moderator Dashboard landing view displaying welcome banner,
/// signed-in moderator profile context, live summaries across Scholarships,
/// Applications, Community Queue, and Content Reports, plus quick shortcuts.
class WebModeratorDashboardTab extends StatelessWidget {
  const WebModeratorDashboardTab({
    super.key,
    required this.profile,
    required this.onNavigateTab,
  });

  final UserProfile profile;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final appRepo = deps.applicationRepository;
    final appsStream = appRepo is ModeratorApplicationReviewRepository
        ? (appRepo as ModeratorApplicationReviewRepository)
            .watchModeratorReviewQueue()
        : appRepo.watchAllApplications();

    final displayName = profile.name.trim().isNotEmpty
        ? profile.name.trim()
        : (profile.email.trim().isNotEmpty
            ? profile.email.trim().split('@').first
            : 'ScholarBird Moderator');

    return ColoredBox(
      color: ScholarBirdColors.background,
      child: StreamBuilder<List<Scholarship>>(
        stream: deps.scholarshipRepository.watchScholarships(
          includeHidden: true,
        ),
        builder: (_, schSnap) => StreamBuilder<List<ScholarshipApplication>>(
          stream: appsStream,
          builder: (_, appSnap) => StreamBuilder<List<CommunityPost>>(
            stream: deps.communityRepository.watchPendingPosts(),
            builder: (_, postSnap) => StreamBuilder<List<ContentReport>>(
              stream: deps.moderationRepository.watchReports(),
              builder: (_, reportSnap) {
                final scholarships =
                    schSnap.data ?? const <Scholarship>[];
                final publishedCount =
                    scholarships.where((s) => !s.isHidden).length;
                final hiddenCount = scholarships.length - publishedCount;

                final apps =
                    appSnap.data ?? const <ScholarshipApplication>[];
                final appliedApps = apps
                    .where((a) =>
                        a.status == ApplicationStatus.submitted ||
                        a.status == ApplicationStatus.pending ||
                        a.status == ApplicationStatus.inProgress)
                    .length;
                final waitingApps = apps
                    .where((a) => a.status == ApplicationStatus.underReview)
                    .length;
                final escalatedApps =
                    apps.where((a) => a.escalatedToAdmin).length;

                final pendingPosts =
                    postSnap.data ?? const <CommunityPost>[];
                final reports =
                    reportSnap.data ?? const <ContentReport>[];
                final openReports = reports
                    .where((r) =>
                        r.status != ReportStatus.resolved &&
                        r.status != ReportStatus.dismissed)
                    .length;
                final urgentReports = reports
                    .where((r) =>
                        (r.priority == ReportPriority.urgent ||
                            r.priority == ReportPriority.high) &&
                        r.status != ReportStatus.resolved &&
                        r.status != ReportStatus.dismissed)
                    .length;

                final streamErrors = <String>[
                  if (schSnap.hasError) 'Scholarships: ${schSnap.error}',
                  if (appSnap.hasError) 'Applications: ${appSnap.error}',
                  if (postSnap.hasError) 'Community Queue: ${postSnap.error}',
                  if (reportSnap.hasError) 'Reports: ${reportSnap.error}',
                ];

                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1680),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
                      children: [
                        _ModeratorHeroCard(
                          profile: profile,
                          displayName: displayName,
                          onOpenProfile: () => onNavigateTab(5),
                        ),
                        if (streamErrors.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _ModeratorPermissionNoticeCard(
                            errors: streamErrors,
                          ),
                        ],
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            ScholarBirdStatCard(
                              label: 'Scholarships',
                              value: schSnap.hasError
                                  ? 'Restricted'
                                  : '${scholarships.length}',
                              subtitle: schSnap.hasError
                                  ? 'Check permissions'
                                  : '$publishedCount published · $hiddenCount hidden',
                              icon: Icons.school_outlined,
                              tone: schSnap.hasError
                                  ? ScholarBirdTone.danger
                                  : ScholarBirdTone.info,
                              width: 280,
                            ),
                            ScholarBirdStatCard(
                              label: 'Applications Queue',
                              value: appSnap.hasError
                                  ? 'Restricted'
                                  : '${apps.length}',
                              subtitle: appSnap.hasError
                                  ? 'Check permissions'
                                  : '$appliedApps applied · $waitingApps waiting',
                              icon: Icons.fact_check_outlined,
                              tone: appSnap.hasError
                                  ? ScholarBirdTone.danger
                                  : ScholarBirdTone.warning,
                              width: 280,
                            ),
                            ScholarBirdStatCard(
                              label: 'Pending Community Posts',
                              value: postSnap.hasError
                                  ? 'Restricted'
                                  : '${pendingPosts.length}',
                              subtitle: postSnap.hasError
                                  ? 'Check permissions'
                                  : 'Awaiting approval',
                              icon: Icons.forum_outlined,
                              tone: postSnap.hasError
                                  ? ScholarBirdTone.danger
                                  : pendingPosts.isEmpty
                                      ? ScholarBirdTone.success
                                      : ScholarBirdTone.warning,
                              width: 280,
                            ),
                            ScholarBirdStatCard(
                              label: 'Open Content Reports',
                              value: reportSnap.hasError
                                  ? 'Restricted'
                                  : '$openReports',
                              subtitle: reportSnap.hasError
                                  ? 'Check permissions'
                                  : '$urgentReports high/urgent priority',
                              icon: Icons.flag_outlined,
                              tone: reportSnap.hasError
                                  ? ScholarBirdTone.danger
                                  : openReports == 0
                                      ? ScholarBirdTone.success
                                      : ScholarBirdTone.danger,
                              width: 280,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        LayoutBuilder(
                          builder: (_, c) {
                            final wide = c.maxWidth >= 960;
                            final pendingCard = _PendingWorkCard(
                              pendingPosts: pendingPosts.length,
                              openReports: openReports,
                              waitingApps: waitingApps + appliedApps,
                              escalatedApps: escalatedApps,
                              hiddenScholarships: hiddenCount,
                              onNavigateTab: onNavigateTab,
                            );
                            final shortcutsCard = _QuickShortcutsCard(
                              onNavigateTab: onNavigateTab,
                            );
                            if (wide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 6, child: pendingCard),
                                  const SizedBox(width: 16),
                                  Expanded(flex: 5, child: shortcutsCard),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                pendingCard,
                                const SizedBox(height: 16),
                                shortcutsCard,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                        _ModeratorAuthorizationCard(profile: profile),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeratorHeroCard extends StatelessWidget {
  const _ModeratorHeroCard({
    required this.profile,
    required this.displayName,
    required this.onOpenProfile,
  });

  final UserProfile profile;
  final String displayName;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppGradients.primary,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.medium,
      ),
      child: LayoutBuilder(
        builder: (_, c) {
          final wide = c.maxWidth >= 700;
          final leftRow = Row(
            children: [
              WebAdminPersonAvatar(
                name: displayName,
                photoUrl: profile.photoUrl,
                size: 72,
                isSuspended: profile.suspended || profile.isBanned,
              ),
              const SizedBox(width: 16),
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
                          'Welcome back, $displayName',
                          style: AppText.headline.copyWith(
                            color: Colors.white,
                            fontSize: 22,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            profile.role == UserRole.admin
                                ? 'Admin (Mod View)'
                                : 'Moderator',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Manage authorized scholarship entries, review student application queues, moderate community submissions, and triage content reports.',
                      style: AppText.body.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    if (profile.email.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        profile.email.trim(),
                        style: AppText.caption.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

          final profileButton = OutlinedButton.icon(
            onPressed: onOpenProfile,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            icon: const Icon(Icons.badge_outlined, size: 18),
            label: const Text('Moderator Profile'),
          );

          if (wide) {
            return Row(
              children: [
                Expanded(child: leftRow),
                const SizedBox(width: 16),
                profileButton,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leftRow,
              const SizedBox(height: 14),
              profileButton,
            ],
          );
        },
      ),
    );
  }
}

class _ModeratorPermissionNoticeCard extends StatelessWidget {
  const _ModeratorPermissionNoticeCard({required this.errors});

  final List<String> errors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.gpp_maybe_outlined,
                  color: AppColors.danger, size: 20),
              const SizedBox(width: 8),
              Text(
                'Some Moderation Feeds Encountered Authorization / Load Errors',
                style: AppText.label.copyWith(color: AppColors.danger),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...errors.map(
            (e) => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(e, style: AppText.caption),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingWorkCard extends StatelessWidget {
  const _PendingWorkCard({
    required this.pendingPosts,
    required this.openReports,
    required this.waitingApps,
    required this.escalatedApps,
    required this.hiddenScholarships,
    required this.onNavigateTab,
  });

  final int pendingPosts;
  final int openReports;
  final int waitingApps;
  final int escalatedApps;
  final int hiddenScholarships;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pending Work Indicators', style: AppText.title),
            const SizedBox(height: 4),
            const Text(
              'Jump straight to items awaiting moderator action.',
              style: AppText.caption,
            ),
            const SizedBox(height: 12),
            _PendingActionTile(
              icon: Icons.fact_check_outlined,
              title: '$waitingApps Applications awaiting review',
              subtitle: escalatedApps > 0
                  ? '$escalatedApps already escalated to Admin'
                  : 'Verify checklists & leave moderation notes',
              tone: waitingApps > 0
                  ? ScholarBirdTone.warning
                  : ScholarBirdTone.success,
              onTap: () => onNavigateTab(2),
            ),
            const Divider(height: 1),
            _PendingActionTile(
              icon: Icons.forum_outlined,
              title: '$pendingPosts Community posts awaiting approval',
              subtitle: pendingPosts == 0
                  ? 'All submitted student posts reviewed'
                  : 'Approve or reject pending community stories',
              tone: pendingPosts > 0
                  ? ScholarBirdTone.warning
                  : ScholarBirdTone.success,
              onTap: () => onNavigateTab(3),
            ),
            const Divider(height: 1),
            _PendingActionTile(
              icon: Icons.flag_outlined,
              title: '$openReports Open content reports',
              subtitle: openReports == 0
                  ? 'No unresolved user reports'
                  : 'Inspect flagged content and apply resolution',
              tone: openReports > 0
                  ? ScholarBirdTone.danger
                  : ScholarBirdTone.success,
              onTap: () => onNavigateTab(4),
            ),
            const Divider(height: 1),
            _PendingActionTile(
              icon: Icons.visibility_off_outlined,
              title: '$hiddenScholarships Hidden scholarship drafts',
              subtitle: 'Review details and publish authorized scholarships',
              tone: ScholarBirdTone.info,
              onTap: () => onNavigateTab(1),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingActionTile extends StatelessWidget {
  const _PendingActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final ScholarBirdTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      leading: Icon(icon, color: ScholarBirdColors.primary),
      title: Text(title, style: AppText.label),
      subtitle: Text(subtitle, style: AppText.caption),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScholarBirdStatusBadge(
            label: 'Open',
            tone: tone,
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 18),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _QuickShortcutsCard extends StatelessWidget {
  const _QuickShortcutsCard({required this.onNavigateTab});

  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Quick Action Shortcuts', style: AppText.title),
            const SizedBox(height: 4),
            const Text(
              'Direct navigation to authorized moderation tools.',
              style: AppText.caption,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: () => onNavigateTab(1),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ScholarBirdColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.school_outlined, size: 18),
                  label: const Text('Manage Scholarships'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onNavigateTab(2),
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Review Applications'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onNavigateTab(3),
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: const Text('Open Community Queue'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onNavigateTab(4),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('Inspect Content Reports'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onNavigateTab(5),
                  icon: const Icon(Icons.person_outline_rounded, size: 18),
                  label: const Text('Moderator Profile'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeratorAuthorizationCard extends StatelessWidget {
  const _ModeratorAuthorizationCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Moderator Profile & Access Scope', style: AppText.title),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                WebAdminDetailField(
                  icon: Icons.person_outline,
                  label: 'Moderator Name',
                  value: profile.name.trim().isEmpty
                      ? 'ScholarBird Moderator'
                      : profile.name.trim(),
                ),
                WebAdminDetailField(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: profile.email.trim().isEmpty
                      ? 'Not set'
                      : profile.email.trim(),
                ),
                WebAdminDetailField(
                  icon: Icons.shield_outlined,
                  label: 'Assigned Role',
                  value: profile.role.label,
                ),
                WebAdminDetailField(
                  icon: Icons.fingerprint_rounded,
                  label: 'UID',
                  value: profile.uid,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ScholarBirdColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: ScholarBirdColors.border),
              ),
              child: const Text(
                'Security boundary: Moderators can manage authorized scholarship catalog fields, upload banners, review applications (Applied / Waiting / Escalate to Admin), and moderate community posts & reports. Role promotion, Pro membership billing, and user bans remain strictly Admin-only.',
                style: AppText.caption,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Web-only scoped Moderator Profile & Permissions view (never exposes Admin
/// role mutation, Pro billing, or suspension overrides).
class WebModeratorProfileTab extends StatelessWidget {
  const WebModeratorProfileTab({
    super.key,
    required this.profile,
    required this.onSignedOut,
    required this.onNavigateTab,
  });

  final UserProfile profile;
  final VoidCallback onSignedOut;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final displayName = profile.name.trim().isNotEmpty
        ? profile.name.trim()
        : (profile.email.trim().isNotEmpty
            ? profile.email.trim()
            : 'ScholarBird Moderator');

    return ColoredBox(
      color: ScholarBirdColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: ScholarBirdColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: ScholarBirdColors.border),
                  boxShadow: AppShadows.soft,
                ),
                child: LayoutBuilder(
                  builder: (_, c) {
                    final wide = c.maxWidth >= 680;
                    final avatarCol = Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WebAdminPersonAvatar(
                          name: displayName,
                          photoUrl: profile.photoUrl,
                          size: 120,
                          isSuspended: profile.suspended || profile.isBanned,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await ScholarBirdScope.of(context)
                                .authRepository
                                .signOut();
                            onSignedOut();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: BorderSide(
                              color: AppColors.danger.withValues(alpha: 0.45),
                            ),
                          ),
                          icon: const Icon(Icons.logout_rounded, size: 17),
                          label: const Text('Sign Out'),
                        ),
                      ],
                    );

                    final detailsCol = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                displayName,
                                style: AppText.headline,
                              ),
                            ),
                            ScholarBirdStatusBadge(
                              label: profile.role.label,
                              tone: ScholarBirdTone.warning,
                            ),
                            const SizedBox(width: 8),
                            ScholarBirdStatusBadge(
                              label: profile.suspended || profile.isBanned
                                  ? 'Suspended'
                                  : 'Active',
                              tone: profile.suspended || profile.isBanned
                                  ? ScholarBirdTone.danger
                                  : ScholarBirdTone.success,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            WebAdminDetailField(
                              icon: Icons.email_outlined,
                              label: 'Email',
                              value: profile.email.isEmpty
                                  ? 'Not set'
                                  : profile.email,
                            ),
                            WebAdminDetailField(
                              icon: Icons.fingerprint_rounded,
                              label: 'UID',
                              value: profile.uid,
                            ),
                            WebAdminDetailField(
                              icon: Icons.public_rounded,
                              label: 'Country',
                              value: profile.country.isEmpty
                                  ? 'Not set'
                                  : profile.country,
                            ),
                            WebAdminDetailField(
                              icon: Icons.account_balance_outlined,
                              label: 'Organization / University',
                              value: profile.university.isEmpty
                                  ? 'ScholarBird Moderation'
                                  : profile.university,
                            ),
                          ],
                        ),
                      ],
                    );

                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          avatarCol,
                          const SizedBox(width: 24),
                          Expanded(child: detailsCol),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(child: avatarCol),
                        const SizedBox(height: 16),
                        detailsCol,
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Authorization & Policy Scope',
                          style: AppText.title),
                      const SizedBox(height: 6),
                      const Text(
                        'Permissions are strictly enforced by Firestore Security Rules and Firebase Cloud Functions.',
                        style: AppText.caption,
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const [
                          ScholarBirdStatusBadge(
                            label: 'Allowed: Add & Edit Scholarships',
                            tone: ScholarBirdTone.success,
                          ),
                          ScholarBirdStatusBadge(
                            label: 'Allowed: Review Applications & Notes',
                            tone: ScholarBirdTone.success,
                          ),
                          ScholarBirdStatusBadge(
                            label: 'Allowed: Community & Report Moderation',
                            tone: ScholarBirdTone.success,
                          ),
                          ScholarBirdStatusBadge(
                            label: 'Restricted: Role Changes & Pro Billing',
                            tone: ScholarBirdTone.danger,
                          ),
                          ScholarBirdStatusBadge(
                            label: 'Restricted: Delete Scholarships & User Bans',
                            tone: ScholarBirdTone.danger,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => onNavigateTab(0),
                            icon: const Icon(Icons.dashboard_outlined, size: 17),
                            label: const Text('Back to Dashboard'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => onNavigateTab(2),
                            icon:
                                const Icon(Icons.fact_check_outlined, size: 17),
                            label: const Text('Applications Queue'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
