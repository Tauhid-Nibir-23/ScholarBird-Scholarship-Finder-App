import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'web_admin_components.dart';

enum _WebUserFilter {
  all('All Users'),
  students('Students'),
  pro('Pro Members'),
  moderators('Moderators'),
  admins('Admins'),
  suspended('Suspended');

  const _WebUserFilter(this.label);
  final String label;
}

/// Web-only Admin Users Directory showing each user's profile portrait on the
/// left and their full basic, academic, subscription, and application details
/// on the right.
class WebUsersManagementTab extends StatefulWidget {
  const WebUsersManagementTab({super.key});

  @override
  State<WebUsersManagementTab> createState() => _WebUsersManagementTabState();
}

class _WebUsersManagementTabState extends State<WebUsersManagementTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  _WebUserFilter _filter = _WebUserFilter.all;
  String _query = '';
  String? _busyUid;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<UserProfile> _applyFilters(List<UserProfile> users) {
    final q = _query.trim().toLowerCase();
    return users.where((u) {
      final pro = isUserProAccount(u);
      switch (_filter) {
        case _WebUserFilter.all:
          break;
        case _WebUserFilter.students:
          if (u.role != UserRole.student) return false;
        case _WebUserFilter.pro:
          if (!pro) return false;
        case _WebUserFilter.moderators:
          if (u.role != UserRole.moderator) return false;
        case _WebUserFilter.admins:
          if (u.role != UserRole.admin) return false;
        case _WebUserFilter.suspended:
          if (!u.suspended && !u.isBanned) return false;
      }
      if (q.isEmpty) return true;
      return u.name.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q) ||
          u.phone.toLowerCase().contains(q) ||
          u.country.toLowerCase().contains(q) ||
          u.nationality.toLowerCase().contains(q) ||
          u.university.toLowerCase().contains(q) ||
          u.degree.toLowerCase().contains(q) ||
          u.uid.toLowerCase().contains(q) ||
          u.role.label.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _handleAction(
    BuildContext context,
    UserProfile u,
    String action,
  ) async {
    final deps = ScholarBirdScope.of(context);
    setState(() => _busyUid = u.uid);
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
    } finally {
      if (mounted) {
        setState(() => _busyUid = null);
      }
    }
  }

  Future<void> _openUserDetail(
    BuildContext context,
    UserProfile user,
    List<ScholarshipApplication> userApps,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _WebUserDetailDialog(
        user: user,
        applications: userApps,
        onAction: (action) => _handleAction(context, user, action),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return ColoredBox(
      color: ScholarBirdColors.background,
      child: StreamBuilder<List<UserProfile>>(
        stream: deps.userRepository.watchAllUsers(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const ScholarBirdStateView.loading(
              message: 'Loading users directory…',
            );
          }
          if (snap.hasError) {
            return ScholarBirdStateView.error(
              title: 'Unable to Load Users',
              message: '${snap.error}',
            );
          }
          final users = snap.data ?? const <UserProfile>[];

          return StreamBuilder<List<ScholarshipApplication>>(
            stream: deps.applicationRepository.watchAllApplications(),
            builder: (context, appSnap) {
              final appsByUser = <String, List<ScholarshipApplication>>{};
              for (final a
                  in (appSnap.data ?? const <ScholarshipApplication>[])) {
                if (a.userId.isEmpty) continue;
                appsByUser.putIfAbsent(a.userId, () => []).add(a);
              }

              final studentsCount =
                  users.where((u) => u.role == UserRole.student).length;
              final proCount = users.where(isUserProAccount).length;
              final modsCount =
                  users.where((u) => u.role == UserRole.moderator).length;
              final adminsCount =
                  users.where((u) => u.role == UserRole.admin).length;
              final suspendedCount =
                  users.where((u) => u.suspended || u.isBanned).length;
              final filtered = _applyFilters(users);

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1680),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
                    children: [
                      _UsersHeaderCard(
                        total: users.length,
                        studentsCount: studentsCount,
                        proCount: proCount,
                        modsCount: modsCount,
                        adminsCount: adminsCount,
                        suspendedCount: suspendedCount,
                      ),
                      const SizedBox(height: 16),
                      _UsersToolbar(
                        controller: _searchCtrl,
                        query: _query,
                        activeFilter: _filter,
                        totalCount: users.length,
                        studentsCount: studentsCount,
                        proCount: proCount,
                        modsCount: modsCount,
                        adminsCount: adminsCount,
                        suspendedCount: suspendedCount,
                        onQueryChanged: (v) => setState(() => _query = v),
                        onFilterChanged: (f) => setState(() => _filter = f),
                        onClearSearch: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
                      const SizedBox(height: 16),
                      if (users.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(36),
                            child: ScholarBirdStateView.empty(
                              icon: Icons.people_outline,
                              title: 'No Users',
                              message: 'No registered accounts found.',
                            ),
                          ),
                        )
                      else if (filtered.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(36),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.person_search_outlined,
                                  size: 40,
                                  color: ScholarBirdColors.primary,
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'No user accounts match this search or filter.',
                                  style: AppText.label,
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {
                                      _query = '';
                                      _filter = _WebUserFilter.all;
                                    });
                                  },
                                  child: const Text('Reset Filters'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...filtered.map((u) {
                          final userApps =
                              appsByUser[u.uid] ?? const <ScholarshipApplication>[];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _WebUserRowCard(
                              user: u,
                              applications: userApps,
                              busy: _busyUid == u.uid,
                              onAction: (action) =>
                                  _handleAction(context, u, action),
                              onOpenDetail: () =>
                                  _openUserDetail(context, u, userApps),
                            ),
                          );
                        }),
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

class _UsersHeaderCard extends StatelessWidget {
  const _UsersHeaderCard({
    required this.total,
    required this.studentsCount,
    required this.proCount,
    required this.modsCount,
    required this.adminsCount,
    required this.suspendedCount,
  });

  final int total;
  final int studentsCount;
  final int proCount;
  final int modsCount;
  final int adminsCount;
  final int suspendedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ScholarBirdColors.border),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Users Directory',
                  style: AppText.headline,
                ),
              ),
              ScholarBirdStatusBadge(
                label: '$total Accounts',
                tone: ScholarBirdTone.info,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Inspect registered students, mentors, moderators, and admins with profile photos, academic details, subscription status, and role controls.',
            style: AppText.body,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ScholarBirdStatusBadge(
                label: '$studentsCount Students',
                tone: ScholarBirdTone.info,
                icon: Icons.school_outlined,
              ),
              ScholarBirdStatusBadge(
                label: '$proCount Pro Members',
                tone: ScholarBirdTone.success,
                icon: Icons.workspace_premium_outlined,
              ),
              ScholarBirdStatusBadge(
                label: '$modsCount Moderators',
                tone: ScholarBirdTone.warning,
                icon: Icons.verified_user_outlined,
              ),
              ScholarBirdStatusBadge(
                label: '$adminsCount Admins',
                tone: ScholarBirdTone.neutral,
                icon: Icons.admin_panel_settings_outlined,
              ),
              if (suspendedCount > 0)
                ScholarBirdStatusBadge(
                  label: '$suspendedCount Suspended',
                  tone: ScholarBirdTone.danger,
                  icon: Icons.block_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UsersToolbar extends StatelessWidget {
  const _UsersToolbar({
    required this.controller,
    required this.query,
    required this.activeFilter,
    required this.totalCount,
    required this.studentsCount,
    required this.proCount,
    required this.modsCount,
    required this.adminsCount,
    required this.suspendedCount,
    required this.onQueryChanged,
    required this.onFilterChanged,
    required this.onClearSearch,
  });

  final TextEditingController controller;
  final String query;
  final _WebUserFilter activeFilter;
  final int totalCount;
  final int studentsCount;
  final int proCount;
  final int modsCount;
  final int adminsCount;
  final int suspendedCount;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<_WebUserFilter> onFilterChanged;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ScholarBirdColors.border),
      ),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final wide = constraints.maxWidth >= 940;
          final searchBox = TextField(
            controller: controller,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText:
                  'Search user name, email, phone, university, country, degree, UID...',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              suffixIcon: query.trim().isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: onClearSearch,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            ),
          );

          final chips = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              WebAdminFilterChip(
                label: _WebUserFilter.all.label,
                count: totalCount,
                selected: activeFilter == _WebUserFilter.all,
                onTap: () => onFilterChanged(_WebUserFilter.all),
              ),
              WebAdminFilterChip(
                label: _WebUserFilter.students.label,
                count: studentsCount,
                selected: activeFilter == _WebUserFilter.students,
                onTap: () => onFilterChanged(_WebUserFilter.students),
              ),
              WebAdminFilterChip(
                label: _WebUserFilter.pro.label,
                count: proCount,
                selected: activeFilter == _WebUserFilter.pro,
                onTap: () => onFilterChanged(_WebUserFilter.pro),
              ),
              WebAdminFilterChip(
                label: _WebUserFilter.moderators.label,
                count: modsCount,
                selected: activeFilter == _WebUserFilter.moderators,
                onTap: () => onFilterChanged(_WebUserFilter.moderators),
              ),
              WebAdminFilterChip(
                label: _WebUserFilter.admins.label,
                count: adminsCount,
                selected: activeFilter == _WebUserFilter.admins,
                onTap: () => onFilterChanged(_WebUserFilter.admins),
              ),
              WebAdminFilterChip(
                label: _WebUserFilter.suspended.label,
                count: suspendedCount,
                selected: activeFilter == _WebUserFilter.suspended,
                onTap: () => onFilterChanged(_WebUserFilter.suspended),
              ),
            ],
          );

          if (wide) {
            return Row(
              children: [
                Expanded(flex: 5, child: searchBox),
                const SizedBox(width: 14),
                Flexible(flex: 7, child: chips),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              searchBox,
              const SizedBox(height: 12),
              chips,
            ],
          );
        },
      ),
    );
  }
}

class _WebUserRowCard extends StatelessWidget {
  const _WebUserRowCard({
    required this.user,
    required this.applications,
    required this.busy,
    required this.onAction,
    required this.onOpenDetail,
  });

  final UserProfile user;
  final List<ScholarshipApplication> applications;
  final bool busy;
  final ValueChanged<String> onAction;
  final VoidCallback onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final pro = isUserProAccount(u);
    final blocked = u.suspended || u.isBanned;
    final displayName =
        u.name.trim().isEmpty ? 'ScholarBird User' : u.name.trim();
    final completenessPct = (u.completenessScore * 100).round();

    final countryDisplay = [
      if (u.country.trim().isNotEmpty) u.country.trim(),
      if (u.nationality.trim().isNotEmpty &&
          u.nationality.trim().toLowerCase() != u.country.trim().toLowerCase())
        u.nationality.trim(),
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: blocked
              ? AppColors.danger.withValues(alpha: 0.4)
              : ScholarBirdColors.border,
          width: 1.2,
        ),
        boxShadow: AppShadows.soft,
      ),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final wide = constraints.maxWidth >= 700;

          final leftPicturePane = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WebAdminPersonAvatar(
                name: displayName,
                photoUrl: u.photoUrl,
                size: 112,
                isPro: pro,
                isSuspended: blocked,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: 112,
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: u.completenessScore.clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: ScholarBirdColors.primarySoft,
                        color: completenessPct >= 70
                            ? AppColors.success
                            : ScholarBirdColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Profile $completenessPct%',
                      style: AppText.caption.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          );

          final headerAndDetails = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: AppText.title.copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'UID: ${u.uid}',
                          style: AppText.caption.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ScholarBirdStatusBadge(
                        label: u.role.label,
                        tone: u.role == UserRole.admin
                            ? ScholarBirdTone.info
                            : u.role == UserRole.moderator
                                ? ScholarBirdTone.warning
                                : ScholarBirdTone.neutral,
                      ),
                      ScholarBirdStatusBadge(
                        label: pro ? 'Pro' : 'Free',
                        tone: pro
                            ? ScholarBirdTone.success
                            : ScholarBirdTone.neutral,
                      ),
                      ScholarBirdStatusBadge(
                        label: u.isBanned
                            ? 'Banned'
                            : u.suspended
                                ? 'Suspended'
                                : 'Active',
                        tone: blocked
                            ? ScholarBirdTone.danger
                            : ScholarBirdTone.success,
                      ),
                      OutlinedButton.icon(
                        onPressed: onOpenDetail,
                        icon: const Icon(Icons.badge_outlined, size: 16),
                        label: const Text('Full Profile'),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Manage user',
                        enabled: !busy,
                        onSelected: onAction,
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
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  WebAdminDetailField(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    value: u.email.trim().isEmpty ? 'No email' : u.email.trim(),
                  ),
                  WebAdminDetailField(
                    icon: Icons.phone_outlined,
                    label: 'Phone',
                    value: u.phone.trim().isEmpty
                        ? 'Not provided'
                        : u.phone.trim(),
                  ),
                  WebAdminDetailField(
                    icon: Icons.public_rounded,
                    label: 'Country / Nationality',
                    value: countryDisplay.isEmpty ? 'Not set' : countryDisplay,
                  ),
                  WebAdminDetailField(
                    icon: Icons.account_balance_outlined,
                    label: 'University',
                    value: u.university.trim().isEmpty
                        ? 'Not set'
                        : u.university.trim(),
                  ),
                  WebAdminDetailField(
                    icon: Icons.school_outlined,
                    label: 'Degree & CGPA',
                    value: u.cgpa > 0
                        ? '${u.degree.isEmpty ? "Degree" : u.degree} · CGPA ${u.cgpa.toStringAsFixed(2)}'
                        : (u.degree.trim().isEmpty
                            ? 'Not set'
                            : u.degree.trim()),
                  ),
                  WebAdminDetailField(
                    icon: Icons.description_outlined,
                    label: 'Applications & Quota',
                    value:
                        '${applications.length} Applied · ${u.freeApplicationsLeft} Free Left',
                  ),
                ],
              ),
              if (u.academicBackground.trim().isNotEmpty ||
                  u.preferredStudyCountries.isNotEmpty ||
                  u.skills.isNotEmpty ||
                  u.graduationYear.trim().isNotEmpty ||
                  u.gender.trim().isNotEmpty ||
                  u.dateOfBirth.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (u.graduationYear.trim().isNotEmpty)
                      WebAdminInfoPill(
                        icon: Icons.calendar_today_outlined,
                        label: 'Grad Year: ${u.graduationYear.trim()}',
                      ),
                    if (u.gender.trim().isNotEmpty)
                      WebAdminInfoPill(
                        icon: Icons.person_outline,
                        label: 'Gender: ${u.gender.trim()}',
                      ),
                    if (u.dateOfBirth.trim().isNotEmpty)
                      WebAdminInfoPill(
                        icon: Icons.cake_outlined,
                        label: 'DOB: ${u.dateOfBirth.trim()}',
                      ),
                    if (u.preferredStudyCountries.isNotEmpty)
                      WebAdminInfoPill(
                        icon: Icons.flight_takeoff_rounded,
                        label:
                            'Targets: ${u.preferredStudyCountries.take(3).join(", ")}',
                        color: ScholarBirdColors.primaryDark,
                        background: ScholarBirdColors.primarySoft,
                      ),
                    if (u.skills.isNotEmpty)
                      WebAdminInfoPill(
                        icon: Icons.bolt_rounded,
                        label: 'Skills: ${u.skills.take(4).join(", ")}',
                      ),
                    if (u.subscriptionExpiry != null && pro)
                      WebAdminInfoPill(
                        icon: Icons.verified_outlined,
                        label:
                            'Valid until ${formatAdminDate(u.subscriptionExpiry)}',
                        color: AppColors.success,
                        background: AppColors.success.withValues(alpha: 0.08),
                      ),
                  ],
                ),
              ],
            ],
          );

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftPicturePane,
                const SizedBox(width: 20),
                Expanded(child: headerAndDetails),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: leftPicturePane),
              const SizedBox(height: 16),
              headerAndDetails,
            ],
          );
        },
      ),
    );
  }
}

class _WebUserDetailDialog extends StatelessWidget {
  const _WebUserDetailDialog({
    required this.user,
    required this.applications,
    required this.onAction,
  });

  final UserProfile user;
  final List<ScholarshipApplication> applications;
  final Future<void> Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final pro = isUserProAccount(u);
    final blocked = u.suspended || u.isBanned;
    final displayName =
        u.name.trim().isEmpty ? 'ScholarBird User' : u.name.trim();
    final screenWidth = MediaQuery.of(context).size.width;
    final dialogWidth = screenWidth >= 1060 ? 960.0 : screenWidth * 0.94;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('User Profile & Activity',
                        style: AppText.headline),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (_, c) {
                      final wide = c.maxWidth >= 740;
                      final leftColumn = Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: ScholarBirdColors.background,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: ScholarBirdColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            WebAdminPersonAvatar(
                              name: displayName,
                              photoUrl: u.photoUrl,
                              size: 140,
                              isPro: pro,
                              isSuspended: blocked,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              displayName,
                              textAlign: TextAlign.center,
                              style: AppText.title,
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              u.email.isEmpty ? u.uid : u.email,
                              style: AppText.body,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                ScholarBirdStatusBadge(
                                  label: u.role.label,
                                  tone: ScholarBirdTone.info,
                                ),
                                ScholarBirdStatusBadge(
                                  label: pro ? 'Pro Plan' : 'Free Plan',
                                  tone: pro
                                      ? ScholarBirdTone.success
                                      : ScholarBirdTone.neutral,
                                ),
                                ScholarBirdStatusBadge(
                                  label: u.suspended ? 'Suspended' : 'Active',
                                  tone: u.suspended
                                      ? ScholarBirdTone.danger
                                      : ScholarBirdTone.success,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton(
                                  onPressed: () async {
                                    await onAction(
                                        pro ? 'remove_pro' : 'grant_pro');
                                    if (context.mounted) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  child: Text(
                                    pro
                                        ? 'Remove Pro Membership'
                                        : 'Grant Pro Membership',
                                  ),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    await onAction('suspend');
                                    if (context.mounted) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.danger,
                                  ),
                                  child: Text(
                                    u.suspended
                                        ? 'Reinstate Account'
                                        : 'Suspend Account',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );

                      final rightColumn = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Basic & Academic Details',
                              style: AppText.title),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              WebAdminDetailField(
                                icon: Icons.fingerprint_rounded,
                                label: 'User ID',
                                value: u.uid,
                              ),
                              WebAdminDetailField(
                                icon: Icons.phone_outlined,
                                label: 'Phone',
                                value: u.phone.isEmpty ? 'Not provided' : u.phone,
                              ),
                              WebAdminDetailField(
                                icon: Icons.public_rounded,
                                label: 'Country',
                                value: u.country.isEmpty ? 'Not set' : u.country,
                              ),
                              WebAdminDetailField(
                                icon: Icons.flag_outlined,
                                label: 'Nationality',
                                value: u.nationality.isEmpty
                                    ? 'Not set'
                                    : u.nationality,
                              ),
                              WebAdminDetailField(
                                icon: Icons.account_balance_outlined,
                                label: 'University',
                                value: u.university.isEmpty
                                    ? 'Not set'
                                    : u.university,
                              ),
                              WebAdminDetailField(
                                icon: Icons.school_outlined,
                                label: 'Degree',
                                value: u.degree.isEmpty ? 'Not set' : u.degree,
                              ),
                              WebAdminDetailField(
                                icon: Icons.grade_outlined,
                                label: 'CGPA',
                                value: u.cgpa > 0
                                    ? u.cgpa.toStringAsFixed(2)
                                    : 'Not set',
                              ),
                              WebAdminDetailField(
                                icon: Icons.calendar_today_outlined,
                                label: 'Graduation Year',
                                value: u.graduationYear.isEmpty
                                    ? 'Not set'
                                    : u.graduationYear,
                              ),
                            ],
                          ),
                          if (u.academicBackground.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Text('Academic Background', style: AppText.label),
                            const SizedBox(height: 4),
                            Text(u.academicBackground, style: AppText.body),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            'Submitted / Tracked Applications (${applications.length})',
                            style: AppText.title,
                          ),
                          const SizedBox(height: 8),
                          if (applications.isEmpty)
                            const Text(
                              'This user has not applied to any scholarships yet.',
                              style: AppText.body,
                            )
                          else
                            ...applications.map(
                              (a) => Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  dense: true,
                                  title: Text(
                                    a.scholarshipTitle.isEmpty
                                        ? a.scholarshipId
                                        : a.scholarshipTitle,
                                    style: AppText.label,
                                  ),
                                  subtitle: Text(
                                    '${a.country.isEmpty ? "Global" : a.country} · Applied ${formatAdminDate(a.appliedAt)}',
                                  ),
                                  trailing: ScholarBirdStatusBadge(
                                    label: ApplicationStatus.isApprovedLike(
                                            a.rawStatus)
                                        ? 'Approved'
                                        : a.status ==
                                                ApplicationStatus.underReview
                                            ? 'Waiting'
                                            : a.status ==
                                                    ApplicationStatus.rejected
                                                ? 'Rejected'
                                                : 'Applied',
                                    tone: ApplicationStatus.isApprovedLike(
                                            a.rawStatus)
                                        ? ScholarBirdTone.success
                                        : a.status ==
                                                ApplicationStatus.rejected
                                            ? ScholarBirdTone.danger
                                            : a.status ==
                                                    ApplicationStatus
                                                        .underReview
                                                ? ScholarBirdTone.warning
                                                : ScholarBirdTone.info,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );

                      if (wide) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 280, child: leftColumn),
                            const SizedBox(width: 20),
                            Expanded(child: rightColumn),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          leftColumn,
                          const SizedBox(height: 18),
                          rightColumn,
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
