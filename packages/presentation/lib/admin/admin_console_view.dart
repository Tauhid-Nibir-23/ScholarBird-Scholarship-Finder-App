import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'web_applications_manager.dart';
import 'web_scholarship_manager.dart';
import 'web_users_manager.dart';

class AdminConsoleView extends StatefulWidget {
  const AdminConsoleView({
    super.key,
    required this.onSignedOut,
  });

  final VoidCallback onSignedOut;

  @override
  State<AdminConsoleView> createState() => _AdminConsoleViewState();
}

class _AdminConsoleViewState extends State<AdminConsoleView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    const destinations = [
      ScholarBirdNavDestination(
        id: 'overview',
        label: 'Overview',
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
        icon: Icons.description_outlined,
        selectedIcon: Icons.description_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'users',
        label: 'Users',
        icon: Icons.people_outline,
        selectedIcon: Icons.people_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'community',
        label: 'Moderation Queue',
        icon: Icons.fact_check_outlined,
        selectedIcon: Icons.fact_check_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'revenue',
        label: 'Revenue & Finance',
        icon: Icons.account_balance_wallet_outlined,
        selectedIcon: Icons.account_balance_wallet_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'settings',
        label: 'System Health',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'notifications',
        label: 'Notifications',
        icon: Icons.notifications_outlined,
        selectedIcon: Icons.notifications_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'content',
        label: 'Content & Mentors',
        icon: Icons.library_books_outlined,
        selectedIcon: Icons.library_books_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'logs',
        label: 'Activity Logs',
        icon: Icons.history_toggle_off_outlined,
        selectedIcon: Icons.history_rounded,
      ),
    ];

    final pages = [
      const _AdminOverviewTab(),
      const _AdminScholarshipsTab(),
      const _AdminApplicationsTab(),
      const _AdminUsersTab(),
      const _AdminCommunityModerationTab(),
      const _AdminRevenueTab(),
      const _AdminHealthTab(),
      const _AdminNotificationsTab(),
      const _AdminContentTab(),
      const _AdminActivityLogsTab(),
    ];

    return ScholarBirdAdaptiveShell(
      title: 'ScholarBird Admin',
      subtitle: 'Operations Console',
      destinations: destinations,
      selectedIndex: _tab,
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
      body: KeyedSubtree(
        key: ValueKey<int>(_tab),
        child: pages[_tab],
      ),
    );
  }
}

class _AdminOverviewTab extends StatelessWidget {
  const _AdminOverviewTab();

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: StreamBuilder<List<Scholarship>>(
          stream:
              deps.scholarshipRepository.watchScholarships(includeHidden: true),
          builder: (_, schSnap) {
            final scholarships = schSnap.data ?? const <Scholarship>[];
            return StreamBuilder<List<ScholarshipApplication>>(
              stream: deps.applicationRepository.watchAllApplications(),
              builder: (_, appSnap) {
                final apps = appSnap.data ?? const <ScholarshipApplication>[];
                final acceptedCount = apps
                    .where((a) => ApplicationStatus.isApprovedLike(a.rawStatus))
                    .length;
                final pendingCount = apps
                    .where((a) =>
                        a.status == ApplicationStatus.submitted ||
                        a.status == ApplicationStatus.inProgress)
                    .length;
                final reviewCount = apps
                    .where((a) => a.status == ApplicationStatus.underReview)
                    .length;
                final rejectedCount = apps
                    .where((a) => a.status == ApplicationStatus.rejected)
                    .length;

                return StreamBuilder<List<UserProfile>>(
                  stream: deps.userRepository.watchAllUsers(),
                  builder: (_, userSnap) {
                    final users = userSnap.data ?? const <UserProfile>[];

                    final byCountry = <String, int>{};
                    for (final s in scholarships) {
                      final key = s.country.trim().isEmpty
                          ? 'Global'
                          : s.country.trim();
                      byCountry[key] = (byCountry[key] ?? 0) + 1;
                    }
                    final topCountries = byCountry.entries.toList()
                      ..sort((a, b) => b.value.compareTo(a.value));

                    return ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const SectionHeader(
                          title: 'Platform Overview',
                          subtitle:
                              'Real-time catalogue, applicant pipeline, and user metrics',
                          padding: EdgeInsets.zero,
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            ScholarBirdStatCard(
                              label: 'Scholarships',
                              value: '${scholarships.length}',
                              icon: Icons.school_outlined,
                              tone: ScholarBirdTone.info,
                            ),
                            ScholarBirdStatCard(
                              label: 'Applications',
                              value: '${apps.length}',
                              icon: Icons.description_outlined,
                              tone: ScholarBirdTone.info,
                            ),
                            ScholarBirdStatCard(
                              label: 'Accepted / Approved',
                              value: '$acceptedCount',
                              icon: Icons.check_circle_outline,
                              tone: ScholarBirdTone.success,
                            ),
                            ScholarBirdStatCard(
                              label: 'Users',
                              value: '${users.length}',
                              icon: Icons.people_outline,
                              tone: ScholarBirdTone.neutral,
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        LayoutBuilder(
                          builder: (_, c) {
                            final wide = c.maxWidth >= 760;
                            final statusChart = ScholarBirdBarChart(
                              title: 'Application Pipeline',
                              subtitle: 'Distribution across decision stages',
                              data: [
                                ScholarBirdChartDatum(
                                  label: 'In Progress / Submitted',
                                  value: pendingCount,
                                  color: AppColors.primary,
                                ),
                                ScholarBirdChartDatum(
                                  label: 'Under Review',
                                  value: reviewCount,
                                  color: AppColors.warning,
                                ),
                                ScholarBirdChartDatum(
                                  label: 'Accepted / Awarded',
                                  value: acceptedCount,
                                  color: AppColors.success,
                                ),
                                ScholarBirdChartDatum(
                                  label: 'Rejected',
                                  value: rejectedCount,
                                  color: AppColors.danger,
                                ),
                              ],
                            );
                            final countryChart = ScholarBirdBarChart(
                              title: 'Scholarships by Country',
                              subtitle: 'Top destinations in active catalogue',
                              data: topCountries
                                  .take(5)
                                  .map(
                                    (e) => ScholarBirdChartDatum(
                                      label: e.key,
                                      value: e.value,
                                      color: AppColors.primaryDark,
                                    ),
                                  )
                                  .toList(),
                            );
                            if (wide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: statusChart),
                                  const SizedBox(width: 14),
                                  Expanded(child: countryChart),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                statusChart,
                                const SizedBox(height: 14),
                                countryChart,
                              ],
                            );
                          },
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _AdminScholarshipsTab extends StatelessWidget {
  const _AdminScholarshipsTab();

  Future<void> _openEditor(
    BuildContext context, {
    Scholarship? existing,
  }) {
    final repo = ScholarBirdScope.of(context).scholarshipRepository;
    return showDialog<void>(
      context: context,
      builder: (_) => _ScholarshipFormDialog(repo: repo, existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    if (kIsWeb || deps.config.target == AppPlatformTarget.web) {
      return const WebScholarshipsManagementTab(isModeratorMode: false);
    }
    final isWide = ScholarBirdBreakpoints.isWide(context);
    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Scholarship'),
      ),
      body: StreamBuilder<List<Scholarship>>(
        stream: deps.scholarshipRepository.watchScholarships(
          includeHidden: true,
        ),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const ScholarBirdStateView.loading(
              message: 'Loading scholarships…',
            );
          }
          final items = snap.data ?? const <Scholarship>[];
          if (items.isEmpty) {
            return const ScholarBirdStateView.empty(
              icon: Icons.school_outlined,
              title: 'No Scholarships',
              message: 'No scholarships yet.',
            );
          }

          if (isWide) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 84),
              children: [
                ScholarBirdDataTableCard(
                  columns: const [
                    DataColumn(label: Text('Title')),
                    DataColumn(label: Text('Country')),
                    DataColumn(label: Text('Degree')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: items
                      .map((s) => DataRow(
                            cells: [
                              DataCell(
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 260),
                                  child: Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.label,
                                  ),
                                ),
                              ),
                              DataCell(Text(
                                  s.country.isEmpty ? 'Global' : s.country)),
                              DataCell(Text(s.degree)),
                              DataCell(
                                ScholarBirdStatusBadge(
                                  label: s.isHidden ? 'Hidden' : 'Published',
                                  tone: s.isHidden
                                      ? ScholarBirdTone.neutral
                                      : ScholarBirdTone.success,
                                ),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () =>
                                          _openEditor(context, existing: s),
                                    ),
                                    IconButton(
                                      tooltip: s.isHidden ? 'Unhide' : 'Hide',
                                      icon: Icon(
                                        s.isHidden
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () => deps
                                          .scholarshipRepository
                                          .updateScholarship(
                                        s.id,
                                        {'isHidden': !s.isHidden},
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete',
                                      icon: const Icon(Icons.delete_outline,
                                          color: AppColors.danger),
                                      onPressed: () => deps
                                          .scholarshipRepository
                                          .deleteScholarship(s.id),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ))
                      .toList(),
                ),
              ],
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 84),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, idx) {
              final s = items[idx];
              return Card(
                child: ListTile(
                  title: Text(s.title, style: AppText.title),
                  subtitle: Text(
                    '${s.country} · ${s.degree}${s.isHidden ? ' (Hidden)' : ''}',
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _openEditor(context, existing: s),
                      ),
                      IconButton(
                        tooltip: s.isHidden ? 'Unhide' : 'Hide',
                        icon: Icon(
                          s.isHidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => deps.scholarshipRepository
                            .updateScholarship(s.id, {'isHidden': !s.isHidden}),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline,
                            color: AppColors.danger),
                        onPressed: () =>
                            deps.scholarshipRepository.deleteScholarship(s.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AdminApplicationsTab extends StatelessWidget {
  const _AdminApplicationsTab();

  ScholarBirdTone _toneFor(ScholarshipApplication app) {
    if (ApplicationStatus.isApprovedLike(app.rawStatus)) {
      return ScholarBirdTone.success;
    }
    return switch (app.status) {
      ApplicationStatus.rejected => ScholarBirdTone.danger,
      ApplicationStatus.underReview => ScholarBirdTone.warning,
      _ => ScholarBirdTone.info,
    };
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    if (kIsWeb || deps.config.target == AppPlatformTarget.web) {
      return const WebApplicationsManagementTab();
    }
    final isWide = ScholarBirdBreakpoints.isWide(context);
    return StreamBuilder<List<ScholarshipApplication>>(
      stream: deps.applicationRepository.watchAllApplications(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(
            message: 'Loading applications…',
          );
        }
        final apps = snap.data ?? const <ScholarshipApplication>[];
        if (apps.isEmpty) {
          return const ScholarBirdStateView.empty(
            icon: Icons.description_outlined,
            title: 'No Applications',
            message: 'No applications recorded.',
          );
        }

        if (isWide) {
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ScholarBirdDataTableCard(
                columns: const [
                  DataColumn(label: Text('Scholarship')),
                  DataColumn(label: Text('Applicant')),
                  DataColumn(label: Text('Country')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Decision')),
                ],
                rows: apps
                    .map((app) => DataRow(
                          cells: [
                            DataCell(Text(app.scholarshipTitle,
                                style: AppText.label)),
                            DataCell(Text(app.applicantEmail.isEmpty
                                ? app.userId
                                : app.applicantEmail)),
                            DataCell(Text(app.country)),
                            DataCell(
                              ScholarBirdStatusBadge(
                                label: app.status.label,
                                tone: _toneFor(app),
                              ),
                            ),
                            DataCell(
                              PopupMenuButton<String>(
                                tooltip: 'Update application status',
                                onSelected: (status) =>
                                    deps.applicationRepository.updateStatus(
                                  app.userId,
                                  app.id,
                                  status,
                                ),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'accepted', child: Text('Accept')),
                                  PopupMenuItem(
                                      value: 'under_review',
                                      child: Text('Under Review')),
                                  PopupMenuItem(
                                      value: 'rejected', child: Text('Reject')),
                                ],
                              ),
                            ),
                          ],
                        ))
                    .toList(),
              ),
            ],
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: apps.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, idx) {
            final app = apps[idx];
            return Card(
              child: ListTile(
                title: Text(app.scholarshipTitle, style: AppText.title),
                subtitle: Text(
                  '${app.applicantEmail.isEmpty ? app.userId : app.applicantEmail} · ${app.status.label}',
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Update application status',
                  onSelected: (status) =>
                      deps.applicationRepository.updateStatus(
                    app.userId,
                    app.id,
                    status,
                  ),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'accepted', child: Text('Accept')),
                    PopupMenuItem(
                        value: 'under_review', child: Text('Under Review')),
                    PopupMenuItem(value: 'rejected', child: Text('Reject')),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _AdminUsersTab extends StatelessWidget {
  const _AdminUsersTab();

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    if (kIsWeb || deps.config.target == AppPlatformTarget.web) {
      return const WebUsersManagementTab();
    }
    final isWide = ScholarBirdBreakpoints.isWide(context);
    return StreamBuilder<List<UserProfile>>(
      stream: deps.userRepository.watchAllUsers(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(message: 'Loading users…');
        }
        final users = snap.data ?? const <UserProfile>[];
        if (users.isEmpty) {
          return const ScholarBirdStateView.empty(
            icon: Icons.people_outline,
            title: 'No Users',
            message: 'No registered accounts found.',
          );
        }

        Future<void> handleAction(UserProfile u, String action) async {
          try {
            if (action == 'make_mod') {
              await deps.userRepository.setRole(u.uid, UserRole.moderator);
            } else if (action == 'make_student') {
              await deps.userRepository.setRole(u.uid, UserRole.student);
            } else if (action == 'suspend') {
              await deps.userRepository.setSuspended(
                u.uid,
                !u.suspended,
                reason: u.suspended ? null : 'Suspended by admin',
              );
            } else if (action == 'grant_pro') {
              final now = DateTime.now().toUtc();
              await deps.userRepository.updateProfile(u.uid, <String, dynamic>{
                'premium': true,
                'subscriptionStatus': 'premium',
                'subscriptionPlan': 'pro_yearly',
                'subscriptionStart': now,
                'subscriptionExpiry': now.add(const Duration(days: 365)),
                'paymentGateway': 'admin_grant',
                'premiumUpdatedAt': now,
              });
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Pro membership granted to ${u.email.isEmpty ? u.uid : u.email}.',
                    ),
                  ),
                );
              }
            } else if (action == 'remove_pro') {
              await deps.userRepository.updateProfile(u.uid, <String, dynamic>{
                'premium': false,
                'subscriptionStatus': 'free',
                'subscriptionPlan': null,
                'subscriptionExpiry': null,
                'premiumUpdatedAt': DateTime.now().toUtc(),
              });
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Pro membership removed for ${u.email.isEmpty ? u.uid : u.email}.',
                    ),
                  ),
                );
              }
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Action failed: $e')),
              );
            }
          }
        }

        bool isUserPro(UserProfile u) {
          if (u.subscriptionStatus.trim().toLowerCase() != 'premium') {
            return false;
          }
          final exp = u.subscriptionExpiry;
          return exp == null || exp.isAfter(DateTime.now());
        }

        if (isWide) {
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ScholarBirdDataTableCard(
                columns: const [
                  DataColumn(label: Text('Name')),
                  DataColumn(label: Text('Email')),
                  DataColumn(label: Text('Role')),
                  DataColumn(label: Text('Plan')),
                  DataColumn(label: Text('Account')),
                  DataColumn(label: Text('Actions')),
                ],
                rows: users.map((u) {
                  final pro = isUserPro(u);
                  return DataRow(
                    cells: [
                      DataCell(Text(
                        u.name.isEmpty ? 'ScholarBird User' : u.name,
                        style: AppText.label,
                      )),
                      DataCell(Text(u.email)),
                      DataCell(ScholarBirdStatusBadge(
                        label: u.role.label,
                        tone: u.role == UserRole.admin
                            ? ScholarBirdTone.info
                            : u.role == UserRole.moderator
                                ? ScholarBirdTone.warning
                                : ScholarBirdTone.neutral,
                      )),
                      DataCell(ScholarBirdStatusBadge(
                        label: pro ? 'Pro' : 'Free',
                        tone: pro
                            ? ScholarBirdTone.success
                            : ScholarBirdTone.neutral,
                      )),
                      DataCell(ScholarBirdStatusBadge(
                        label: u.suspended ? 'Suspended' : 'Active',
                        tone: u.suspended
                            ? ScholarBirdTone.danger
                            : ScholarBirdTone.success,
                      )),
                      DataCell(
                        PopupMenuButton<String>(
                          tooltip: 'Manage user',
                          onSelected: (action) => handleAction(u, action),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: pro ? 'remove_pro' : 'grant_pro',
                              child: Text(
                                pro
                                    ? 'Remove Pro Membership'
                                    : 'Grant Pro Membership',
                              ),
                            ),
                            if (u.role == UserRole.student)
                              const PopupMenuItem(
                                value: 'make_mod',
                                child: Text('Promote to Moderator'),
                              ),
                            if (u.role == UserRole.moderator)
                              const PopupMenuItem(
                                value: 'make_student',
                                child: Text('Demote to Student'),
                              ),
                            PopupMenuItem(
                              value: 'suspend',
                              child: Text(
                                u.suspended
                                    ? 'Reinstate Account'
                                    : 'Suspend Account',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ],
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: users.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, idx) {
            final u = users[idx];
            final pro = isUserPro(u);
            return Card(
              child: ListTile(
                title: Text(u.name.isEmpty ? u.email : u.name),
                subtitle: Text(
                  '${u.email} · ${u.role.label} · ${pro ? 'Pro' : 'Free'}${u.suspended ? ' · SUSPENDED' : ''}',
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Manage user',
                  onSelected: (action) => handleAction(u, action),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: pro ? 'remove_pro' : 'grant_pro',
                      child: Text(
                        pro ? 'Remove Pro Membership' : 'Grant Pro Membership',
                      ),
                    ),
                    if (u.role == UserRole.student)
                      const PopupMenuItem(
                        value: 'make_mod',
                        child: Text('Promote to Moderator'),
                      ),
                    if (u.role == UserRole.moderator)
                      const PopupMenuItem(
                        value: 'make_student',
                        child: Text('Demote to Student'),
                      ),
                    PopupMenuItem(
                      value: 'suspend',
                      child: Text(
                        u.suspended ? 'Reinstate Account' : 'Suspend Account',
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _AdminCommunityModerationTab extends StatelessWidget {
  const _AdminCommunityModerationTab();

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return StreamBuilder<List<CommunityPost>>(
      stream: deps.communityRepository.watchPendingPosts(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(
            message: 'Loading moderation queue…',
          );
        }
        final pending = snap.data ?? const <CommunityPost>[];
        if (pending.isEmpty) {
          return const ScholarBirdStateView.empty(
            icon: Icons.fact_check_outlined,
            title: 'Queue Clear',
            message: 'No pending community posts.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: pending.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, idx) {
            final p = pending[idx];
            return Card(
              child: ListTile(
                title: Text(p.title, style: AppText.title),
                subtitle: Text('${p.authorName}: ${p.body}'),
                trailing: Wrap(
                  spacing: 6,
                  children: [
                    IconButton(
                      tooltip: 'Approve post',
                      icon: const Icon(Icons.check_circle_outline,
                          color: AppColors.success),
                      onPressed: () => deps.communityRepository
                          .moderatePost(p.id, approve: true),
                    ),
                    IconButton(
                      tooltip: 'Reject post',
                      icon: const Icon(Icons.cancel_outlined,
                          color: AppColors.danger),
                      onPressed: () => deps.communityRepository.moderatePost(
                        p.id,
                        approve: false,
                        rejectionReason: 'Declined by administrator',
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _AdminHealthTab extends StatelessWidget {
  const _AdminHealthTab();

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SectionHeader(
              title: 'System Health & Settings',
              subtitle:
                  'Live server proxy, Firebase/Supabase endpoints, and collection metrics',
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 16),
            FutureBuilder<bool>(
              future: deps.aiRepository.isConfigured(),
              builder: (_, snap) {
                final ready = snap.data == true;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: const Text('Cloudflare Gemini AI Worker Proxy'),
                    subtitle: Text(
                      snap.connectionState == ConnectionState.waiting
                          ? 'Checking AI proxy configuration…'
                          : ready
                              ? deps.config.geminiProxyUrl.isNotEmpty
                                  ? 'Configured via Cloudflare Worker (${deps.config.geminiProxyUrl})'
                                  : 'Configured in local debug mode'
                              : 'Not configured — set GEMINI_PROXY_URL at build time & upload Cloudflare GEMINI_API_KEY secret',
                    ),
                    trailing: ScholarBirdStatusBadge(
                      label: ready ? 'Ready' : 'Check Proxy',
                      tone: ready
                          ? ScholarBirdTone.success
                          : ScholarBirdTone.warning,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_done_outlined),
                title: const Text('Firebase Project'),
                subtitle: Text(
                  '${deps.config.firebaseProjectId} · env: ${deps.config.environment.name} · target: ${deps.config.target.name}',
                ),
                trailing: const ScholarBirdStatusBadge(
                  label: 'Connected',
                  tone: ScholarBirdTone.info,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.storage_outlined),
                title: const Text('Supabase Storage'),
                subtitle: Text(
                  '${SupabaseConfig.url} · private bucket: ${SupabaseConfig.documentsBucket}',
                ),
                trailing: const ScholarBirdStatusBadge(
                  label: 'Configured',
                  tone: ScholarBirdTone.success,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: const Text('Demo Mode Guard'),
                subtitle: const Text(
                  'Production safety gate controlling unverified demo upgrades',
                ),
                trailing: ScholarBirdStatusBadge(
                  label: deps.config.enableDemoFeatures
                      ? 'Demo Enabled'
                      : 'Production Strict',
                  tone: deps.config.enableDemoFeatures
                      ? ScholarBirdTone.warning
                      : ScholarBirdTone.success,
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Live Collection Counters', style: AppText.headline),
            const SizedBox(height: 10),
            StreamBuilder<List<Scholarship>>(
              stream: deps.scholarshipRepository
                  .watchScholarships(includeHidden: true),
              builder: (_, schSnap) => StreamBuilder<List<UserProfile>>(
                stream: deps.userRepository.watchAllUsers(),
                builder: (_, usrSnap) =>
                    StreamBuilder<List<ScholarshipApplication>>(
                  stream: deps.applicationRepository.watchAllApplications(),
                  builder: (_, appSnap) => Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ScholarBirdStatCard(
                        label: 'Scholarships',
                        value: '${(schSnap.data ?? const []).length}',
                        icon: Icons.school_outlined,
                        tone: ScholarBirdTone.info,
                      ),
                      ScholarBirdStatCard(
                        label: 'Users',
                        value: '${(usrSnap.data ?? const []).length}',
                        icon: Icons.people_outline,
                        tone: ScholarBirdTone.neutral,
                      ),
                      ScholarBirdStatCard(
                        label: 'Applications',
                        value: '${(appSnap.data ?? const []).length}',
                        icon: Icons.description_outlined,
                        tone: ScholarBirdTone.success,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminRevenueTab extends StatefulWidget {
  const _AdminRevenueTab();

  @override
  State<_AdminRevenueTab> createState() => _AdminRevenueTabState();
}

class _AdminRevenueTabState extends State<_AdminRevenueTab> {
  final List<StreamSubscription<dynamic>> _subs = [];
  List<UserProfile> _users = const [];
  List<PaymentRecord> _payments = const [];
  List<AssistanceRequest> _requests = const [];
  List<MentorBooking> _bookings = const [];
  MonetizationRepository? _monetization;
  bool _subscribed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_subscribed) return;
    _subscribed = true;
    final deps = ScholarBirdScope.of(context);
    final monetization = deps.monetizationRepository;
    _monetization = monetization;

    _subs.add(
      deps.userRepository.watchAllUsers().listen((data) {
        if (mounted) setState(() => _users = data);
      }),
    );
    if (monetization != null) {
      _subs.add(
        monetization.watchAllPaymentRecords().listen((data) {
          if (mounted) setState(() => _payments = data);
        }),
      );
      _subs.add(
        monetization.watchAllAssistanceRequests().listen((data) {
          if (mounted) setState(() => _requests = data);
        }),
      );
      _subs.add(
        monetization.watchAllMentorBookings().listen((data) {
          if (mounted) setState(() => _bookings = data);
        }),
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = RevenueAnalyticsCalculator.compute(
      users: _users,
      payments: _payments,
      assistanceRequests: _requests,
      mentorBookings: _bookings,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: _buildBody(
          context,
          metrics: metrics,
          requests: _requests,
          monetization: _monetization,
          isWide: ScholarBirdBreakpoints.isWide(context),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AdminRevenueMetrics metrics,
    required List<AssistanceRequest> requests,
    required MonetizationRepository? monetization,
    required bool isWide,
  }) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SectionHeader(
          title: 'Subscription & Revenue Analytics',
          subtitle:
              'Real-time figures computed directly from Firestore users, payments, bookings, and assistance orders',
          padding: EdgeInsets.zero,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            ScholarBirdStatCard(
              label: 'Total Students',
              value: '${metrics.totalStudents}',
              icon: Icons.school_outlined,
              tone: ScholarBirdTone.info,
            ),
            ScholarBirdStatCard(
              label: 'Free Users',
              value: '${metrics.freeUsers}',
              icon: Icons.person_outline,
              tone: ScholarBirdTone.neutral,
            ),
            ScholarBirdStatCard(
              label: 'Pro Users',
              value: '${metrics.proUsers}',
              icon: Icons.workspace_premium_outlined,
              tone: ScholarBirdTone.success,
            ),
            ScholarBirdStatCard(
              label: 'Active Subscriptions',
              value: '${metrics.activeSubscriptions}',
              icon: Icons.verified_outlined,
              tone: ScholarBirdTone.success,
            ),
            ScholarBirdStatCard(
              label: 'Expired Subscriptions',
              value: '${metrics.expiredSubscriptions}',
              icon: Icons.history_toggle_off_outlined,
              tone: ScholarBirdTone.warning,
            ),
            ScholarBirdStatCard(
              label: 'Subscription Revenue',
              value: '৳${metrics.subscriptionRevenueBdt.toStringAsFixed(0)}',
              subtitle:
                  '${metrics.verifiedTransactionsCount} paid · ${metrics.demoTransactionsCount} demo',
              icon: Icons.subscriptions_outlined,
              tone: ScholarBirdTone.info,
            ),
            ScholarBirdStatCard(
              label: 'Assistance Revenue',
              value: '৳${metrics.assistanceRevenueBdt.toStringAsFixed(0)}',
              icon: Icons.support_outlined,
              tone: ScholarBirdTone.success,
            ),
            ScholarBirdStatCard(
              label: 'Mentor Commission',
              value:
                  '৳${metrics.mentorCommissionRevenueBdt.toStringAsFixed(0)}',
              subtitle: '15% platform fee',
              icon: Icons.handshake_outlined,
              tone: ScholarBirdTone.info,
            ),
            ScholarBirdStatCard(
              label: 'Pending Transactions',
              value: '${metrics.pendingTransactionsCount}',
              subtitle:
                  '৳${metrics.pendingTransactionsAmountBdt.toStringAsFixed(0)} awaiting confirm',
              icon: Icons.pending_actions_outlined,
              tone: ScholarBirdTone.warning,
            ),
          ],
        ),
        const SizedBox(height: 22),
        ScholarBirdBarChart(
          title: 'Realized Revenue by Stream (BDT)',
          subtitle: 'Verified non-demo transactions only',
          data: [
            ScholarBirdChartDatum(
              label: 'Pro Subscriptions',
              value: metrics.subscriptionRevenueBdt.round(),
              color: AppColors.primary,
            ),
            ScholarBirdChartDatum(
              label: 'Application Assistance',
              value: metrics.assistanceRevenueBdt.round(),
              color: AppColors.success,
            ),
            ScholarBirdChartDatum(
              label: 'Mentor Booking Commission',
              value: metrics.mentorCommissionRevenueBdt.round(),
              color: AppColors.primaryDark,
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Text('Application Assistance Requests', style: AppText.headline),
        const SizedBox(height: 10),
        if (requests.isEmpty)
          const ScholarBirdStateView.empty(
            icon: Icons.support_outlined,
            title: 'No Assistance Orders',
            message: 'Student application assistance orders will appear here.',
          )
        else if (isWide)
          ScholarBirdDataTableCard(
            columns: const [
              DataColumn(label: Text('Service')),
              DataColumn(label: Text('Student')),
              DataColumn(label: Text('Amount')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Manage')),
            ],
            rows: requests
                .map((r) => DataRow(
                      cells: [
                        DataCell(
                            Text(r.serviceType.label, style: AppText.label)),
                        DataCell(
                            Text(r.userEmail.isEmpty ? r.userId : r.userEmail)),
                        DataCell(Text(
                            '${r.currency} ${r.amountBdt.toStringAsFixed(0)}')),
                        DataCell(ScholarBirdStatusBadge(
                          label: r.status.label,
                          tone: r.status == AssistanceRequestStatus.completed ||
                                  r.status == AssistanceRequestStatus.paid
                              ? ScholarBirdTone.success
                              : r.status ==
                                      AssistanceRequestStatus.pendingPayment
                                  ? ScholarBirdTone.warning
                                  : ScholarBirdTone.info,
                        )),
                        DataCell(
                          monetization == null
                              ? const SizedBox.shrink()
                              : PopupMenuButton<AssistanceRequestStatus>(
                                  tooltip: 'Update assistance status',
                                  onSelected: (next) async {
                                    try {
                                      await monetization.updateAssistanceStatus(
                                        requestId: r.id,
                                        status: next,
                                      );
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text('$e')),
                                        );
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: AssistanceRequestStatus.inReview,
                                      child: Text('Mark In Progress'),
                                    ),
                                    PopupMenuItem(
                                      value: AssistanceRequestStatus.completed,
                                      child: Text('Mark Completed'),
                                    ),
                                    PopupMenuItem(
                                      value: AssistanceRequestStatus.cancelled,
                                      child: Text('Cancel'),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ))
                .toList(),
          )
        else
          ...requests.map(
            (r) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(r.serviceType.label, style: AppText.title),
                subtitle: Text(
                    '${r.userEmail.isEmpty ? r.userId : r.userEmail} · ৳${r.amountBdt.toStringAsFixed(0)}'),
                trailing: ScholarBirdStatusBadge(
                  label: r.status.label,
                  tone: r.status.isRevenueRealized
                      ? ScholarBirdTone.success
                      : ScholarBirdTone.warning,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AdminNotificationsTab extends StatefulWidget {
  const _AdminNotificationsTab();

  @override
  State<_AdminNotificationsTab> createState() => _AdminNotificationsTabState();
}

class _AdminNotificationsTabState extends State<_AdminNotificationsTab> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  String _audience = 'all';
  bool _sending = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _targetCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendBroadcast() async {
    final repo = ScholarBirdScope.of(context).notificationRepository;
    if (repo is! AdminNotificationComposerRepository) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notification broadcasting is not enabled here.'),
        ),
      );
      return;
    }
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter notification title and message.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await (repo as AdminNotificationComposerRepository).broadcastNotification(
        title: title,
        body: body,
        audienceType: _audience,
        audienceValue: _targetCtrl.text.trim(),
        actionUrl: _urlCtrl.text.trim(),
      );
      _titleCtrl.clear();
      _bodyCtrl.clear();
      _targetCtrl.clear();
      _urlCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Broadcast notification sent.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Broadcast failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifRepo = ScholarBirdScope.of(context).notificationRepository;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SectionHeader(
              title: 'Notification Composer',
              subtitle:
                  'Broadcast scholarship alerts or announcements to students',
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(labelText: 'Title *'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _bodyCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Message *'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _audience,
                      decoration: const InputDecoration(labelText: 'Audience'),
                      items: const [
                        DropdownMenuItem(
                            value: 'all', child: Text('All users')),
                        DropdownMenuItem(
                          value: 'premium',
                          child: Text('Pro users'),
                        ),
                        DropdownMenuItem(
                          value: 'free',
                          child: Text('Free users'),
                        ),
                        DropdownMenuItem(
                          value: 'country',
                          child: Text('Country target'),
                        ),
                        DropdownMenuItem(
                          value: 'user',
                          child: Text('Specific User ID'),
                        ),
                      ],
                      onChanged: (v) => setState(() => _audience = v ?? 'all'),
                    ),
                    if (_audience == 'country' || _audience == 'user') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _targetCtrl,
                        decoration: InputDecoration(
                          labelText: _audience == 'country'
                              ? 'Target Country (e.g. Germany)'
                              : 'Target User UID',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Optional Action URL',
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _sending ? null : _sendBroadcast,
                      icon: const Icon(Icons.send_rounded),
                      label: Text(_sending ? 'Sending…' : 'Send Broadcast'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Recent Broadcasts', style: AppText.headline),
            const SizedBox(height: 10),
            if (notifRepo == null)
              const Text('Notification repository unavailable.')
            else
              StreamBuilder<List<AppNotification>>(
                stream: notifRepo.watchNotifications(),
                builder: (_, snap) {
                  final items = snap.data ?? const <AppNotification>[];
                  if (items.isEmpty) {
                    return const Text('No notifications sent yet.');
                  }
                  return Column(
                    children: items
                        .take(25)
                        .map(
                          (n) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const Icon(
                                Icons.notifications_active_outlined,
                                color: ScholarBirdColors.primary,
                              ),
                              title: Text(n.title, style: AppText.title),
                              subtitle: Text(
                                '${n.body}\nAudience: ${n.audienceType}',
                              ),
                              isThreeLine: true,
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminContentTab extends StatelessWidget {
  const _AdminContentTab();

  Future<void> _openMentorDialog(
    BuildContext context,
    AdminMentorCrudRepository? repo, {
    MentorProfile? existing,
  }) async {
    if (repo == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _MentorFormDialog(repo: repo, existing: existing),
    );
  }

  Future<void> _openResourceDialog(
    BuildContext context,
    AdminKnowledgeCrudRepository? repo, {
    ReferenceResource? existing,
  }) async {
    if (repo == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _ResourceFormDialog(repo: repo, existing: existing),
    );
  }

  Future<void> _openJourneyDialog(
    BuildContext context,
    AdminKnowledgeCrudRepository? repo, {
    JourneyPost? existing,
  }) async {
    if (repo == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _JourneyFormDialog(repo: repo, existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final mentorCrud = deps.mentorRepository is AdminMentorCrudRepository
        ? deps.mentorRepository as AdminMentorCrudRepository
        : null;
    final knowledgeCrud =
        deps.knowledgeRepository is AdminKnowledgeCrudRepository
            ? deps.knowledgeRepository as AdminKnowledgeCrudRepository
            : null;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SectionHeader(
              title: 'Mentors, Resources & Journeys',
              subtitle:
                  'Create, publish, update, or remove mentors, guides, and stories',
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 16),
            StreamBuilder<List<MentorProfile>>(
              stream: deps.mentorRepository.watchMentors(includeDisabled: true),
              builder: (_, mSnap) {
                final mentors = mSnap.data ?? const <MentorProfile>[];
                return StreamBuilder<List<ReferenceResource>>(
                  stream: deps.knowledgeRepository
                      .watchReferenceResources(publishedOnly: false),
                  builder: (_, rSnap) {
                    final resources = rSnap.data ?? const <ReferenceResource>[];
                    return StreamBuilder<List<JourneyPost>>(
                      stream: deps.knowledgeRepository
                          .watchJourneyPosts(publishedOnly: false),
                      builder: (_, jSnap) {
                        final journeys = jSnap.data ?? const <JourneyPost>[];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 14,
                              runSpacing: 14,
                              children: [
                                ScholarBirdStatCard(
                                  label: 'Mentors',
                                  value: '${mentors.length}',
                                  icon: Icons.support_agent_outlined,
                                  tone: ScholarBirdTone.info,
                                ),
                                ScholarBirdStatCard(
                                  label: 'Reference Guides',
                                  value: '${resources.length}',
                                  icon: Icons.library_books_outlined,
                                  tone: ScholarBirdTone.success,
                                ),
                                ScholarBirdStatCard(
                                  label: 'Journey Stories',
                                  value: '${journeys.length}',
                                  icon: Icons.auto_stories_outlined,
                                  tone: ScholarBirdTone.neutral,
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Registered Mentors',
                                    style: AppText.headline,
                                  ),
                                ),
                                if (mentorCrud != null)
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _openMentorDialog(context, mentorCrud),
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Add Mentor'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (mentors.isEmpty)
                              const Text('No mentors listed.')
                            else
                              ...mentors.map(
                                (m) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    title: Text(m.name, style: AppText.title),
                                    subtitle: Text(
                                      '${m.country} · ${m.university.isEmpty ? m.designation : m.university}${m.disabled ? ' (Disabled)' : ''}',
                                    ),
                                    trailing: mentorCrud == null
                                        ? null
                                        : Wrap(
                                            spacing: 4,
                                            children: [
                                              IconButton(
                                                tooltip: 'Edit mentor',
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                ),
                                                onPressed: () =>
                                                    _openMentorDialog(
                                                  context,
                                                  mentorCrud,
                                                  existing: m,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: m.disabled
                                                    ? 'Enable mentor'
                                                    : 'Disable mentor',
                                                icon: Icon(
                                                  m.disabled
                                                      ? Icons
                                                          .visibility_outlined
                                                      : Icons
                                                          .visibility_off_outlined,
                                                ),
                                                onPressed: () =>
                                                    mentorCrud.updateMentor(
                                                  m.id,
                                                  {'disabled': !m.disabled},
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete mentor',
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: AppColors.danger,
                                                ),
                                                onPressed: () => mentorCrud
                                                    .deleteMentor(m.id),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Reference Resources',
                                    style: AppText.headline,
                                  ),
                                ),
                                if (knowledgeCrud != null)
                                  OutlinedButton.icon(
                                    onPressed: () => _openResourceDialog(
                                      context,
                                      knowledgeCrud,
                                    ),
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Add Resource'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (resources.isEmpty)
                              const Text('No reference resources published.')
                            else
                              ...resources.map(
                                (r) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    title: Text(r.title, style: AppText.title),
                                    subtitle: Text(
                                      '${r.category}${r.published ? ' · Published' : ' · Draft'}',
                                    ),
                                    trailing: knowledgeCrud == null
                                        ? null
                                        : Wrap(
                                            spacing: 4,
                                            children: [
                                              IconButton(
                                                tooltip: 'Edit resource',
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                ),
                                                onPressed: () =>
                                                    _openResourceDialog(
                                                  context,
                                                  knowledgeCrud,
                                                  existing: r,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: r.published
                                                    ? 'Unpublish'
                                                    : 'Publish',
                                                icon: Icon(
                                                  r.published
                                                      ? Icons
                                                          .unpublished_outlined
                                                      : Icons.publish_outlined,
                                                ),
                                                onPressed: () => knowledgeCrud
                                                    .updateReferenceResource(
                                                  r.id,
                                                  {
                                                    'isPublished': !r.published,
                                                    'published': !r.published,
                                                  },
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete resource',
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: AppColors.danger,
                                                ),
                                                onPressed: () => knowledgeCrud
                                                    .deleteReferenceResource(
                                                  r.id,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Journey Stories',
                                    style: AppText.headline,
                                  ),
                                ),
                                if (knowledgeCrud != null)
                                  OutlinedButton.icon(
                                    onPressed: () => _openJourneyDialog(
                                      context,
                                      knowledgeCrud,
                                    ),
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Add Story'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (journeys.isEmpty)
                              const Text('No journey stories yet.')
                            else
                              ...journeys.map(
                                (j) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    title: Text(j.title, style: AppText.title),
                                    subtitle: Text(
                                      '${j.author}${j.published ? ' · Published' : ' · Draft'}',
                                    ),
                                    trailing: knowledgeCrud == null
                                        ? null
                                        : Wrap(
                                            spacing: 4,
                                            children: [
                                              IconButton(
                                                tooltip: 'Edit story',
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                ),
                                                onPressed: () =>
                                                    _openJourneyDialog(
                                                  context,
                                                  knowledgeCrud,
                                                  existing: j,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete story',
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: AppColors.danger,
                                                ),
                                                onPressed: () => knowledgeCrud
                                                    .deleteJourneyPost(j.id),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminActivityLogsTab extends StatelessWidget {
  const _AdminActivityLogsTab();

  @override
  Widget build(BuildContext context) {
    final repo = ScholarBirdScope.of(context).activityLogRepository;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SectionHeader(
              title: 'Activity Logs',
              subtitle:
                  'Read-only audit events recorded exclusively by Firebase Cloud Functions',
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 16),
            if (repo == null)
              const ScholarBirdStateView.empty(
                icon: Icons.history_toggle_off_outlined,
                title: 'Audit Stream Offline',
                message:
                    'Connect AdminActivityLogRepository to stream Cloud Functions activity logs.',
              )
            else
              StreamBuilder<List<AdminActivityLogEntry>>(
                stream: repo.watchActivityLogs(),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const ScholarBirdStateView.loading(
                      message: 'Loading audit logs…',
                    );
                  }
                  if (snap.hasError) {
                    return ScholarBirdStateView.error(
                      title: 'Logs Unavailable',
                      message: '${snap.error}',
                    );
                  }
                  final logs = snap.data ?? const <AdminActivityLogEntry>[];
                  if (logs.isEmpty) {
                    return const ScholarBirdStateView.empty(
                      icon: Icons.notes_outlined,
                      title: 'No Activity Logs Yet',
                      message:
                          'Server-written admin actions will appear here as Cloud Functions record audit entries.',
                    );
                  }
                  return Column(
                    children: logs
                        .map(
                          (entry) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const Icon(
                                Icons.verified_user_outlined,
                                color: ScholarBirdColors.primary,
                              ),
                              title: Text(entry.action, style: AppText.title),
                              subtitle: Text(
                                '${entry.actor}${entry.target.isEmpty ? '' : ' · ${entry.target}'}${entry.details.isEmpty ? '' : '\n${entry.details}'}',
                              ),
                              isThreeLine: entry.details.isNotEmpty,
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminFormDialogFrame extends StatelessWidget {
  const _AdminFormDialogFrame({
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    required this.children,
    this.maxWidth = 440,
  });

  final String title;
  final String submitLabel;
  final VoidCallback onSubmit;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: onSubmit, child: Text(submitLabel)),
      ],
    );
  }
}

class _ScholarshipFormDialog extends StatefulWidget {
  const _ScholarshipFormDialog({required this.repo, this.existing});

  final ScholarshipRepository repo;
  final Scholarship? existing;

  @override
  State<_ScholarshipFormDialog> createState() => _ScholarshipFormDialogState();
}

class _ScholarshipFormDialogState extends State<_ScholarshipFormDialog> {
  late final _titleCtrl =
      TextEditingController(text: widget.existing?.title ?? '');
  late final _countryCtrl =
      TextEditingController(text: widget.existing?.country ?? '');
  late final _degreeCtrl =
      TextEditingController(text: widget.existing?.degree ?? 'Master');
  late final _fieldCtrl =
      TextEditingController(text: widget.existing?.field ?? '');
  late final _fundingCtrl =
      TextEditingController(text: widget.existing?.funding ?? 'Fully Funded');
  late final _deadlineCtrl =
      TextEditingController(text: widget.existing?.deadline ?? '');
  late final _descCtrl =
      TextEditingController(text: widget.existing?.description ?? '');

  @override
  void dispose() {
    _titleCtrl.dispose();
    _countryCtrl.dispose();
    _degreeCtrl.dispose();
    _fieldCtrl.dispose();
    _fundingCtrl.dispose();
    _deadlineCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final payload = <String, dynamic>{
      'title': title,
      'country': _countryCtrl.text.trim(),
      'degree': _degreeCtrl.text.trim(),
      'field': _fieldCtrl.text.trim(),
      'fundingType': _fundingCtrl.text.trim(),
      'deadline': _deadlineCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
      'isHidden': widget.existing?.isHidden ?? false,
    };
    if (widget.existing == null) {
      await widget.repo.createScholarship(payload);
    } else {
      await widget.repo.updateScholarship(widget.existing!.id, payload);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _AdminFormDialogFrame(
      title: widget.existing == null ? 'Add Scholarship' : 'Edit Scholarship',
      submitLabel: 'Save',
      maxWidth: 460,
      onSubmit: _save,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(labelText: 'Title'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _countryCtrl,
          decoration: const InputDecoration(labelText: 'Country'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _degreeCtrl,
          decoration: const InputDecoration(labelText: 'Degree'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _fieldCtrl,
          decoration: const InputDecoration(labelText: 'Subject / Field'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _fundingCtrl,
          decoration: const InputDecoration(labelText: 'Funding'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _deadlineCtrl,
          decoration: const InputDecoration(labelText: 'Deadline'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Description'),
        ),
      ],
    );
  }
}

class _MentorFormDialog extends StatefulWidget {
  const _MentorFormDialog({required this.repo, this.existing});

  final AdminMentorCrudRepository repo;
  final MentorProfile? existing;

  @override
  State<_MentorFormDialog> createState() => _MentorFormDialogState();
}

class _MentorFormDialogState extends State<_MentorFormDialog> {
  late final _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _countryCtrl =
      TextEditingController(text: widget.existing?.country ?? '');
  late final _uniCtrl =
      TextEditingController(text: widget.existing?.university ?? '');
  late final _roleCtrl =
      TextEditingController(text: widget.existing?.designation ?? '');
  late final _priceCtrl = TextEditingController(
    text: widget.existing != null && widget.existing!.hourlyPrice > 0
        ? widget.existing!.hourlyPrice.toStringAsFixed(0)
        : '1500',
  );
  late final _emailCtrl =
      TextEditingController(text: widget.existing?.email ?? '');
  late final _photoCtrl =
      TextEditingController(text: widget.existing?.profilePhoto ?? '');
  late final _bioCtrl = TextEditingController(text: widget.existing?.bio ?? '');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _countryCtrl.dispose();
    _uniCtrl.dispose();
    _roleCtrl.dispose();
    _priceCtrl.dispose();
    _emailCtrl.dispose();
    _photoCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final photoUrl = _photoCtrl.text.trim();
    final payload = <String, dynamic>{
      'name': name,
      'country': _countryCtrl.text.trim(),
      'university': _uniCtrl.text.trim(),
      'designation': _roleCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      if (photoUrl.isNotEmpty) 'profilePhoto': photoUrl,
      'hourlyPrice': double.tryParse(_priceCtrl.text.trim()) ?? 0.0,
      'currency': widget.existing?.currency ?? 'BDT',
      'bio': _bioCtrl.text.trim(),
      'disabled': widget.existing?.disabled ?? false,
      'verified': widget.existing?.verified ?? true,
    };
    if (widget.existing == null) {
      await widget.repo.createMentor(payload);
    } else {
      await widget.repo.updateMentor(widget.existing!.id, payload);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _AdminFormDialogFrame(
      title: widget.existing == null ? 'Add Mentor' : 'Edit Mentor',
      submitLabel: 'Save Mentor',
      onSubmit: _save,
      children: [
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(labelText: 'Mentor Name *'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _countryCtrl,
          decoration: const InputDecoration(labelText: 'Country'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _uniCtrl,
          decoration: const InputDecoration(labelText: 'University'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _roleCtrl,
          decoration: const InputDecoration(labelText: 'Designation'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _emailCtrl,
          decoration: const InputDecoration(labelText: 'Contact Email'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _photoCtrl,
          decoration: const InputDecoration(labelText: 'Photo URL'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _priceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Hourly Price'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _bioCtrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Bio'),
        ),
      ],
    );
  }
}

class _ResourceFormDialog extends StatefulWidget {
  const _ResourceFormDialog({required this.repo, this.existing});

  final AdminKnowledgeCrudRepository repo;
  final ReferenceResource? existing;

  @override
  State<_ResourceFormDialog> createState() => _ResourceFormDialogState();
}

class _ResourceFormDialogState extends State<_ResourceFormDialog> {
  late final _titleCtrl =
      TextEditingController(text: widget.existing?.title ?? '');
  late final _categoryCtrl =
      TextEditingController(text: widget.existing?.category ?? 'CV & SOP');
  late final _descCtrl =
      TextEditingController(text: widget.existing?.description ?? '');
  late final _urlCtrl =
      TextEditingController(text: widget.existing?.downloadUrl ?? '');
  late var _published = widget.existing?.published ?? true;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _categoryCtrl.dispose();
    _descCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final payload = <String, dynamic>{
      'title': title,
      'category': _categoryCtrl.text.trim(),
      'downloadUrl': _urlCtrl.text.trim(),
      'fileName': widget.existing?.fileName.isNotEmpty == true
          ? widget.existing!.fileName
          : '$title.pdf',
      'description': _descCtrl.text.trim(),
      'isPublished': _published,
      'published': _published,
    };
    if (widget.existing == null) {
      await widget.repo.createReferenceResource(payload);
    } else {
      await widget.repo.updateReferenceResource(widget.existing!.id, payload);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _AdminFormDialogFrame(
      title: widget.existing == null
          ? 'Add Reference Resource'
          : 'Edit Reference Resource',
      submitLabel: 'Save Resource',
      onSubmit: _save,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(labelText: 'Title *'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _categoryCtrl,
          decoration: const InputDecoration(labelText: 'Category'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _urlCtrl,
          decoration: const InputDecoration(
            labelText: 'Download URL (Supabase / PDF)',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Description'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Published to students'),
          value: _published,
          onChanged: (v) => setState(() => _published = v),
        ),
      ],
    );
  }
}

class _JourneyFormDialog extends StatefulWidget {
  const _JourneyFormDialog({required this.repo, this.existing});

  final AdminKnowledgeCrudRepository repo;
  final JourneyPost? existing;

  @override
  State<_JourneyFormDialog> createState() => _JourneyFormDialogState();
}

class _JourneyFormDialogState extends State<_JourneyFormDialog> {
  late final _titleCtrl =
      TextEditingController(text: widget.existing?.title ?? '');
  late final _subtitleCtrl =
      TextEditingController(text: widget.existing?.subtitle ?? '');
  late final _authorCtrl = TextEditingController(
    text: widget.existing?.author ?? 'ScholarBird Team',
  );
  late final _categoryCtrl = TextEditingController(
    text: widget.existing?.category ?? 'Scholarship Story',
  );
  late final _contentCtrl =
      TextEditingController(text: widget.existing?.content ?? '');
  late final _coverCtrl =
      TextEditingController(text: widget.existing?.coverImageUrl ?? '');
  late var _published = widget.existing?.published ?? true;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _authorCtrl.dispose();
    _categoryCtrl.dispose();
    _contentCtrl.dispose();
    _coverCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final content = _contentCtrl.text.trim();
    final payload = <String, dynamic>{
      'title': title,
      'subtitle': _subtitleCtrl.text.trim(),
      'author': _authorCtrl.text.trim(),
      'category': _categoryCtrl.text.trim(),
      'coverImageUrl': _coverCtrl.text.trim(),
      'content': content,
      'body': content,
      'readTime': widget.existing?.readTime ?? '4 min read',
      'is_published': _published,
      'published': _published,
    };
    if (widget.existing == null) {
      await widget.repo.createJourneyPost(payload);
    } else {
      await widget.repo.updateJourneyPost(widget.existing!.id, payload);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _AdminFormDialogFrame(
      title:
          widget.existing == null ? 'New Journey Story' : 'Edit Journey Story',
      submitLabel: 'Save Story',
      onSubmit: _save,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(labelText: 'Title *'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _subtitleCtrl,
          decoration: const InputDecoration(labelText: 'Subtitle'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _authorCtrl,
          decoration: const InputDecoration(labelText: 'Author'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _categoryCtrl,
          decoration: const InputDecoration(labelText: 'Category'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _coverCtrl,
          decoration: const InputDecoration(labelText: 'Cover Image URL'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _contentCtrl,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Story Content'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Published (`is_published`)'),
          value: _published,
          onChanged: (v) => setState(() => _published = v),
        ),
      ],
    );
  }
}
