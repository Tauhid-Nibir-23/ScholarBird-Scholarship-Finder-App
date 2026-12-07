import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'web_admin_components.dart';

enum _WebAppFilter {
  all('All Applications'),
  applied('Applied'),
  waiting('Waiting'),
  approved('Approved'),
  rejected('Rejected');

  const _WebAppFilter(this.label);
  final String label;
}

enum _PipelineStage { applied, waiting, approved, rejected, withdrawn }

_PipelineStage _stageFor(ScholarshipApplication app) {
  if (ApplicationStatus.isApprovedLike(app.rawStatus)) {
    return _PipelineStage.approved;
  }
  return switch (app.status) {
    ApplicationStatus.rejected => _PipelineStage.rejected,
    ApplicationStatus.underReview => _PipelineStage.waiting,
    ApplicationStatus.withdrawn => _PipelineStage.withdrawn,
    ApplicationStatus.submitted ||
    ApplicationStatus.pending ||
    ApplicationStatus.inProgress =>
      _PipelineStage.applied,
    ApplicationStatus.accepted => _PipelineStage.approved,
  };
}

String _stageBadgeLabel(ScholarshipApplication app) {
  return switch (_stageFor(app)) {
    _PipelineStage.applied => 'Applied',
    _PipelineStage.waiting => 'Waiting',
    _PipelineStage.approved => 'Approved',
    _PipelineStage.rejected => 'Rejected',
    _PipelineStage.withdrawn => 'Withdrawn',
  };
}

ScholarBirdTone _stageTone(ScholarshipApplication app) {
  return switch (_stageFor(app)) {
    _PipelineStage.approved => ScholarBirdTone.success,
    _PipelineStage.rejected => ScholarBirdTone.danger,
    _PipelineStage.waiting => ScholarBirdTone.warning,
    _PipelineStage.applied => ScholarBirdTone.info,
    _PipelineStage.withdrawn => ScholarBirdTone.neutral,
  };
}

/// Web-only Applications management workspace supporting both full Admin
/// pipeline controls (`isModeratorMode == false`) and strictly scoped
/// Moderator review & escalation controls (`isModeratorMode == true`).
class WebApplicationsManagementTab extends StatefulWidget {
  const WebApplicationsManagementTab({
    this.isModeratorMode = false,
    super.key,
  });

  final bool isModeratorMode;

  @override
  State<WebApplicationsManagementTab> createState() =>
      _WebApplicationsManagementTabState();
}

class _WebApplicationsManagementTabState
    extends State<WebApplicationsManagementTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  _WebAppFilter _filter = _WebAppFilter.all;
  String _query = '';
  String? _updatingId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<_EnrichedApplication> _applyFilters(List<_EnrichedApplication> items) {
    final q = _query.trim().toLowerCase();
    return items.where((item) {
      final stage = _stageFor(item.app);
      switch (_filter) {
        case _WebAppFilter.all:
          break;
        case _WebAppFilter.applied:
          if (stage != _PipelineStage.applied) return false;
        case _WebAppFilter.waiting:
          if (stage != _PipelineStage.waiting) return false;
        case _WebAppFilter.approved:
          if (stage != _PipelineStage.approved) return false;
        case _WebAppFilter.rejected:
          if (stage != _PipelineStage.rejected) return false;
      }
      if (q.isEmpty) return true;
      return item.applicantName.toLowerCase().contains(q) ||
          item.applicantEmail.toLowerCase().contains(q) ||
          item.scholarshipTitle.toLowerCase().contains(q) ||
          item.university.toLowerCase().contains(q) ||
          item.country.toLowerCase().contains(q) ||
          item.app.userId.toLowerCase().contains(q) ||
          _stageBadgeLabel(item.app).toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _updateDecision(
    BuildContext context,
    ScholarshipApplication app,
    String targetStatus, {
    String? adminNotes,
    String? moderationNote,
    bool escalateToAdmin = false,
  }) async {
    final repo = ScholarBirdScope.of(context).applicationRepository;
    if (widget.isModeratorMode) {
      final normalized = targetStatus.trim().toLowerCase();
      if (normalized == 'accepted' ||
          normalized == 'approved' ||
          normalized == 'rejected' ||
          normalized == 'declined') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Final Approved or Rejected decisions require Administrator permission. Use Waiting or Escalate to Admin.',
            ),
          ),
        );
        return;
      }
      final fnStatus = switch (normalized) {
        'submitted' || 'applied' => 'applied',
        'pending' => 'pending',
        _ => 'reviewing',
      };
      setState(() => _updatingId = app.id);
      try {
        if (repo is ModeratorApplicationReviewRepository) {
          await (repo as ModeratorApplicationReviewRepository)
              .submitModeratorReview(
            applicationId: app.id,
            status: fnStatus,
            moderationNote: moderationNote,
            escalatedToAdmin: escalateToAdmin,
            escalationNote: escalateToAdmin ? moderationNote : null,
          );
        } else {
          await repo.verifyApplication(
            applicationId: app.id,
            status: fnStatus,
            notes: moderationNote,
          );
        }
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              escalateToAdmin
                  ? 'Application reviewed and escalated to Admin.'
                  : 'Moderator review saved (${fnStatus == "applied" ? "Applied" : "Waiting"}).',
            ),
          ),
        );
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Review update failed: $e')),
          );
        }
      } finally {
        if (mounted) setState(() => _updatingId = null);
      }
      return;
    }

    if (app.userId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot update application without applicant UID.'),
        ),
      );
      return;
    }
    setState(() => _updatingId = app.id);
    try {
      await repo.updateStatus(
        app.userId,
        app.id,
        targetStatus,
        adminNotes: adminNotes,
      );
      if (!context.mounted) return;
      final label = switch (ApplicationStatus.fromRaw(targetStatus)) {
        ApplicationStatus.accepted => 'Approved',
        ApplicationStatus.underReview => 'Waiting',
        ApplicationStatus.rejected => 'Rejected',
        _ => 'Applied',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Application status updated to $label.'),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _updatingId = null);
      }
    }
  }

  Future<void> _openDetailsDialog(
    BuildContext context,
    _EnrichedApplication item,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _WebApplicationDetailDialog(
        item: item,
        isModeratorMode: widget.isModeratorMode,
        onSaveDecision: (status, note, escalate) => _updateDecision(
          context,
          item.app,
          status,
          adminNotes: widget.isModeratorMode ? null : note,
          moderationNote: widget.isModeratorMode ? note : null,
          escalateToAdmin: escalate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final appRepo = deps.applicationRepository;
    final Stream<List<ScholarshipApplication>> appsStream =
        widget.isModeratorMode &&
                appRepo is ModeratorApplicationReviewRepository
            ? (appRepo as ModeratorApplicationReviewRepository)
                .watchModeratorReviewQueue()
            : appRepo.watchAllApplications();

    return ColoredBox(
      color: ScholarBirdColors.background,
      child: StreamBuilder<List<ScholarshipApplication>>(
        stream: appsStream,
        builder: (context, appSnap) {
          if (appSnap.connectionState == ConnectionState.waiting &&
              !appSnap.hasData) {
            return const ScholarBirdStateView.loading(
              message: 'Loading applications pipeline…',
            );
          }
          if (appSnap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ScholarBirdStateView.error(
                  title: 'Unable to Load Applications',
                  message:
                      'Could not load applications (${appSnap.error}). Check Firestore permissions or connection.',
                ),
              ),
            );
          }
          final rawApps = appSnap.data ?? const <ScholarshipApplication>[];

          // Moderators inspect only applicant details present on authorized
          // application records rather than streaming all user profiles.
          final Stream<List<UserProfile>> usersStream = widget.isModeratorMode
              ? Stream<List<UserProfile>>.value(const <UserProfile>[])
              : deps.userRepository.watchAllUsers();

          return StreamBuilder<List<UserProfile>>(
            stream: usersStream,
            builder: (context, userSnap) {
              final usersById = <String, UserProfile>{
                for (final u in (userSnap.data ?? const <UserProfile>[]))
                  u.uid: u,
              };
              return StreamBuilder<List<Scholarship>>(
                stream: deps.scholarshipRepository.watchScholarships(
                  includeHidden: true,
                ),
                builder: (context, schSnap) {
                  final scholarshipsById = <String, Scholarship>{
                    for (final s in (schSnap.data ?? const <Scholarship>[]))
                      s.id: s,
                  };

                  final enriched = rawApps
                      .map(
                        (a) => _EnrichedApplication(
                          app: a,
                          user: usersById[a.userId],
                          scholarship: scholarshipsById[a.scholarshipId],
                        ),
                      )
                      .toList();

                  final appliedCount = enriched
                      .where((e) => _stageFor(e.app) == _PipelineStage.applied)
                      .length;
                  final waitingCount = enriched
                      .where((e) => _stageFor(e.app) == _PipelineStage.waiting)
                      .length;
                  final approvedCount = enriched
                      .where((e) => _stageFor(e.app) == _PipelineStage.approved)
                      .length;
                  final rejectedCount = enriched
                      .where((e) => _stageFor(e.app) == _PipelineStage.rejected)
                      .length;
                  final filtered = _applyFilters(enriched);

                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1680),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
                        children: [
                          _ApplicationsHeaderCard(
                            isModeratorMode: widget.isModeratorMode,
                            total: enriched.length,
                            appliedCount: appliedCount,
                            waitingCount: waitingCount,
                            approvedCount: approvedCount,
                            rejectedCount: rejectedCount,
                          ),
                          const SizedBox(height: 16),
                          _ApplicationsToolbar(
                            controller: _searchCtrl,
                            query: _query,
                            activeFilter: _filter,
                            totalCount: enriched.length,
                            appliedCount: appliedCount,
                            waitingCount: waitingCount,
                            approvedCount: approvedCount,
                            rejectedCount: rejectedCount,
                            onQueryChanged: (v) => setState(() => _query = v),
                            onFilterChanged: (f) => setState(() => _filter = f),
                            onClearSearch: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          ),
                          const SizedBox(height: 16),
                          if (enriched.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(36),
                                child: ScholarBirdStateView.empty(
                                  icon: Icons.description_outlined,
                                  title: 'No Applications',
                                  message:
                                      'No applicants have applied yet. Submitted and active student applications will appear here.',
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
                                      Icons.filter_alt_off_outlined,
                                      size: 40,
                                      color: ScholarBirdColors.primary,
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'No applications match this status or search query.',
                                      style: AppText.label,
                                    ),
                                    const SizedBox(height: 10),
                                    OutlinedButton(
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {
                                          _query = '';
                                          _filter = _WebAppFilter.all;
                                        });
                                      },
                                      child: const Text('Reset Filters'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            ...filtered.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _WebApplicationRowCard(
                                  item: item,
                                  isModeratorMode: widget.isModeratorMode,
                                  busy: _updatingId == item.app.id,
                                  onSetStatus: (status) =>
                                      _updateDecision(context, item.app, status),
                                  onEscalateToAdmin: () => _updateDecision(
                                    context,
                                    item.app,
                                    'reviewing',
                                    moderationNote: item.app.moderationNote,
                                    escalateToAdmin: true,
                                  ),
                                  onOpenDetails: () =>
                                      _openDetailsDialog(context, item),
                                ),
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
        },
      ),
    );
  }
}

class _EnrichedApplication {
  const _EnrichedApplication({
    required this.app,
    this.user,
    this.scholarship,
  });

  final ScholarshipApplication app;
  final UserProfile? user;
  final Scholarship? scholarship;

  String get applicantName {
    final fromUser = (user?.name ?? '').trim();
    if (fromUser.isNotEmpty) return fromUser;
    final fromApp = app.applicantName.trim();
    if (fromApp.isNotEmpty) return fromApp;
    final email = applicantEmail;
    if (email.isNotEmpty) return email.split('@').first;
    return app.userId.isEmpty ? 'ScholarBird Applicant' : app.userId;
  }

  String get applicantEmail {
    final fromApp = app.applicantEmail.trim();
    if (fromApp.isNotEmpty) return fromApp;
    return (user?.email ?? '').trim();
  }

  String get applicantPhotoUrl {
    final fromUser = (user?.photoUrl ?? '').trim();
    if (fromUser.isNotEmpty) return fromUser;
    return app.applicantPhotoUrl.trim();
  }

  String get scholarshipTitle {
    final fromApp = app.scholarshipTitle.trim();
    if (fromApp.isNotEmpty) return fromApp;
    final fromSch = (scholarship?.title ?? '').trim();
    if (fromSch.isNotEmpty) return fromSch;
    return 'Scholarship Application';
  }

  String get university {
    final fromSch = (scholarship?.university ?? '').trim();
    if (fromSch.isNotEmpty) return fromSch;
    return app.university.trim();
  }

  String get country {
    final fromApp = app.country.trim();
    if (fromApp.isNotEmpty) return fromApp;
    final fromSch = (scholarship?.country ?? '').trim();
    if (fromSch.isNotEmpty) return fromSch;
    return 'Global';
  }

  String get degree {
    final fromApp = app.degree.trim();
    if (fromApp.isNotEmpty) return fromApp;
    return (scholarship?.degree ?? '').trim();
  }
}

class _ApplicationsHeaderCard extends StatelessWidget {
  const _ApplicationsHeaderCard({
    required this.isModeratorMode,
    required this.total,
    required this.appliedCount,
    required this.waitingCount,
    required this.approvedCount,
    required this.rejectedCount,
  });

  final bool isModeratorMode;
  final int total;
  final int appliedCount;
  final int waitingCount;
  final int approvedCount;
  final int rejectedCount;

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
              Expanded(
                child: Text(
                  isModeratorMode
                      ? 'Applications Review Queue'
                      : 'Applications Pipeline',
                  style: AppText.headline,
                ),
              ),
              if (isModeratorMode) ...[
                const ScholarBirdStatusBadge(
                  label: 'Moderator Scope',
                  tone: ScholarBirdTone.warning,
                ),
                const SizedBox(width: 8),
              ],
              ScholarBirdStatusBadge(
                label: '$total Total',
                tone: ScholarBirdTone.info,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isModeratorMode
                ? 'Inspect submitted applications, verify document counts and checklist progress, leave moderation notes, and mark Waiting or Escalate to Admin. Final Approved / Rejected decisions are Admin-only.'
                : 'Review students who applied, inspect their academic profile and checklist progress, and move applications between Applied, Waiting, Approved, and Rejected.',
            style: AppText.body,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ScholarBirdStatusBadge(
                label: '$appliedCount Applied',
                tone: ScholarBirdTone.info,
                icon: Icons.send_outlined,
              ),
              ScholarBirdStatusBadge(
                label: '$waitingCount Waiting',
                tone: ScholarBirdTone.warning,
                icon: Icons.hourglass_top_rounded,
              ),
              ScholarBirdStatusBadge(
                label: '$approvedCount Approved',
                tone: ScholarBirdTone.success,
                icon: Icons.check_circle_outline_rounded,
              ),
              ScholarBirdStatusBadge(
                label: '$rejectedCount Rejected',
                tone: ScholarBirdTone.danger,
                icon: Icons.cancel_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ApplicationsToolbar extends StatelessWidget {
  const _ApplicationsToolbar({
    required this.controller,
    required this.query,
    required this.activeFilter,
    required this.totalCount,
    required this.appliedCount,
    required this.waitingCount,
    required this.approvedCount,
    required this.rejectedCount,
    required this.onQueryChanged,
    required this.onFilterChanged,
    required this.onClearSearch,
  });

  final TextEditingController controller;
  final String query;
  final _WebAppFilter activeFilter;
  final int totalCount;
  final int appliedCount;
  final int waitingCount;
  final int approvedCount;
  final int rejectedCount;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<_WebAppFilter> onFilterChanged;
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
          final wide = constraints.maxWidth >= 900;
          final searchBox = TextField(
            controller: controller,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText:
                  'Search applicant name, email, scholarship, university, country...',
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
                label: _WebAppFilter.all.label,
                count: totalCount,
                selected: activeFilter == _WebAppFilter.all,
                onTap: () => onFilterChanged(_WebAppFilter.all),
              ),
              WebAdminFilterChip(
                label: _WebAppFilter.applied.label,
                count: appliedCount,
                selected: activeFilter == _WebAppFilter.applied,
                onTap: () => onFilterChanged(_WebAppFilter.applied),
              ),
              WebAdminFilterChip(
                label: _WebAppFilter.waiting.label,
                count: waitingCount,
                selected: activeFilter == _WebAppFilter.waiting,
                onTap: () => onFilterChanged(_WebAppFilter.waiting),
              ),
              WebAdminFilterChip(
                label: _WebAppFilter.approved.label,
                count: approvedCount,
                selected: activeFilter == _WebAppFilter.approved,
                onTap: () => onFilterChanged(_WebAppFilter.approved),
              ),
              WebAdminFilterChip(
                label: _WebAppFilter.rejected.label,
                count: rejectedCount,
                selected: activeFilter == _WebAppFilter.rejected,
                onTap: () => onFilterChanged(_WebAppFilter.rejected),
              ),
            ],
          );

          if (wide) {
            return Row(
              children: [
                Expanded(flex: 5, child: searchBox),
                const SizedBox(width: 14),
                Flexible(flex: 6, child: chips),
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

class _WebApplicationRowCard extends StatelessWidget {
  const _WebApplicationRowCard({
    required this.item,
    required this.isModeratorMode,
    required this.busy,
    required this.onSetStatus,
    required this.onEscalateToAdmin,
    required this.onOpenDetails,
  });

  final _EnrichedApplication item;
  final bool isModeratorMode;
  final bool busy;
  final ValueChanged<String> onSetStatus;
  final VoidCallback onEscalateToAdmin;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final app = item.app;
    final user = item.user;
    final pro = user != null && isUserProAccount(user);
    final suspended = user != null && (user.suspended || user.isBanned);
    final stage = _stageFor(app);
    final completedChecklist =
        app.checklist.values.where((checked) => checked).length;
    final totalChecklist = app.checklist.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: app.escalatedToAdmin
              ? AppColors.warning.withValues(alpha: 0.5)
              : ScholarBirdColors.border,
          width: 1.2,
        ),
        boxShadow: AppShadows.soft,
      ),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final isWide = constraints.maxWidth >= 820;

          final leftAvatar = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WebAdminPersonAvatar(
                name: item.applicantName,
                photoUrl: item.applicantPhotoUrl,
                size: 92,
                isPro: pro,
                isSuspended: suspended,
              ),
              if (user != null) ...[
                const SizedBox(height: 8),
                Text(
                  pro ? 'Pro Applicant' : 'Free Plan',
                  style: AppText.caption.copyWith(
                    color: pro ? AppColors.success : ScholarBirdColors.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          );

          final infoColumn = Column(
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
                          item.applicantName,
                          style: AppText.title.copyWith(fontSize: 17),
                        ),
                        if (item.applicantEmail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.applicantEmail,
                            style: AppText.body.copyWith(
                              color: ScholarBirdColors.primaryDark,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ScholarBirdStatusBadge(
                    label: _stageBadgeLabel(app),
                    tone: _stageTone(app),
                  ),
                  if (app.status == ApplicationStatus.inProgress) ...[
                    const SizedBox(width: 6),
                    const ScholarBirdStatusBadge(
                      label: 'In Progress',
                      tone: ScholarBirdTone.neutral,
                    ),
                  ],
                  if (app.escalatedToAdmin) ...[
                    const SizedBox(width: 6),
                    const ScholarBirdStatusBadge(
                      label: 'Escalated',
                      tone: ScholarBirdTone.warning,
                      icon: Icons.priority_high_rounded,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: ScholarBirdColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ScholarBirdColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.school_outlined,
                      size: 17,
                      color: ScholarBirdColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.scholarshipTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.label.copyWith(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (item.university.isNotEmpty)
                    WebAdminInfoPill(
                      icon: Icons.account_balance_outlined,
                      label: item.university,
                      color: AppColors.deepNavy,
                      background: ScholarBirdColors.primarySoft,
                    ),
                  WebAdminInfoPill(
                    icon: Icons.public_rounded,
                    label: 'Country: ${item.country}',
                  ),
                  if (item.degree.isNotEmpty)
                    WebAdminInfoPill(
                      icon: Icons.workspace_premium_outlined,
                      label: 'Degree: ${item.degree}',
                      color: ScholarBirdColors.primaryDark,
                      background: ScholarBirdColors.primarySoft,
                    ),
                  WebAdminInfoPill(
                    icon: Icons.event_outlined,
                    label: 'Applied: ${formatAdminDate(app.appliedAt)}',
                  ),
                  WebAdminInfoPill(
                    icon: Icons.folder_outlined,
                    label: 'Docs: ${app.documentCount}',
                  ),
                  if (totalChecklist > 0)
                    WebAdminInfoPill(
                      icon: Icons.checklist_rounded,
                      label: 'Checklist: $completedChecklist/$totalChecklist',
                    ),
                  if (user != null && user.cgpa > 0)
                    WebAdminInfoPill(
                      icon: Icons.grade_outlined,
                      label: 'CGPA: ${user.cgpa.toStringAsFixed(2)}',
                      color: AppColors.success,
                      background: AppColors.success.withValues(alpha: 0.08),
                    ),
                  if (user != null && user.phone.trim().isNotEmpty)
                    WebAdminInfoPill(
                      icon: Icons.phone_outlined,
                      label: user.phone.trim(),
                    ),
                ],
              ),
              if (app.adminNotes.trim().isNotEmpty ||
                  app.moderationNote.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  app.adminNotes.trim().isNotEmpty
                      ? 'Admin Note: ${app.adminNotes.trim()}'
                      : 'Moderator Note: ${app.moderationNote.trim()}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(color: AppColors.deepNavy),
                ),
              ],
            ],
          );

          final decisionActions = Column(
            crossAxisAlignment:
                isWide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: onOpenDetails,
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: const Text('Review'),
                  ),
                  const SizedBox(width: 6),
                  PopupMenuButton<String>(
                    tooltip: 'Update application status',
                    enabled: !busy,
                    onSelected: (value) {
                      if (value == 'escalate') {
                        onEscalateToAdmin();
                      } else {
                        onSetStatus(value);
                      }
                    },
                    itemBuilder: (_) => isModeratorMode
                        ? const [
                            PopupMenuItem(
                              value: 'applied',
                              child: Text('Mark Applied'),
                            ),
                            PopupMenuItem(
                              value: 'reviewing',
                              child: Text('Move to Waiting'),
                            ),
                            PopupMenuItem(
                              value: 'escalate',
                              child: Text('Escalate to Admin'),
                            ),
                          ]
                        : const [
                            PopupMenuItem(
                              value: 'submitted',
                              child: Text('Mark Applied'),
                            ),
                            PopupMenuItem(
                              value: 'under_review',
                              child: Text('Move to Waiting'),
                            ),
                            PopupMenuItem(
                              value: 'accepted',
                              child: Text('Approve Application'),
                            ),
                            PopupMenuItem(
                              value: 'rejected',
                              child: Text('Reject Application'),
                            ),
                          ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment:
                    isWide ? WrapAlignment.end : WrapAlignment.start,
                children: isModeratorMode
                    ? [
                        _StageActionButton(
                          label: 'Applied',
                          active: stage == _PipelineStage.applied,
                          color: AppColors.primary,
                          busy: busy,
                          onPressed: () => onSetStatus('applied'),
                        ),
                        _StageActionButton(
                          label: 'Waiting',
                          active: stage == _PipelineStage.waiting,
                          color: AppColors.warning,
                          busy: busy,
                          onPressed: () => onSetStatus('reviewing'),
                        ),
                        OutlinedButton.icon(
                          onPressed: busy || app.escalatedToAdmin
                              ? null
                              : onEscalateToAdmin,
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          icon: const Icon(Icons.publish_rounded, size: 14),
                          label: Text(
                            app.escalatedToAdmin
                                ? 'Escalated to Admin'
                                : 'Escalate to Admin',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ]
                    : [
                        _StageActionButton(
                          label: 'Applied',
                          active: stage == _PipelineStage.applied,
                          color: AppColors.primary,
                          busy: busy,
                          onPressed: () => onSetStatus('submitted'),
                        ),
                        _StageActionButton(
                          label: 'Waiting',
                          active: stage == _PipelineStage.waiting,
                          color: AppColors.warning,
                          busy: busy,
                          onPressed: () => onSetStatus('under_review'),
                        ),
                        _StageActionButton(
                          label: 'Approved',
                          active: stage == _PipelineStage.approved,
                          color: AppColors.success,
                          busy: busy,
                          onPressed: () => onSetStatus('accepted'),
                        ),
                        _StageActionButton(
                          label: 'Rejected',
                          active: stage == _PipelineStage.rejected,
                          color: AppColors.danger,
                          busy: busy,
                          onPressed: () => onSetStatus('rejected'),
                        ),
                      ],
              ),
            ],
          );

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftAvatar,
                const SizedBox(width: 18),
                Expanded(child: infoColumn),
                const SizedBox(width: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: decisionActions,
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  leftAvatar,
                  const SizedBox(width: 14),
                  Expanded(child: infoColumn),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              decisionActions,
            ],
          );
        },
      ),
    );
  }
}

class _StageActionButton extends StatelessWidget {
  const _StageActionButton({
    required this.label,
    required this.active,
    required this.color,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool active;
  final Color color;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: busy || active ? null : onPressed,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        backgroundColor: active ? color.withValues(alpha: 0.14) : Colors.white,
        foregroundColor: color,
        disabledForegroundColor: color,
        disabledBackgroundColor: active ? color.withValues(alpha: 0.16) : null,
        side: BorderSide(
          color: active ? color : ScholarBirdColors.border,
          width: active ? 1.4 : 1.0,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    );
  }
}

class _WebApplicationDetailDialog extends StatefulWidget {
  const _WebApplicationDetailDialog({
    required this.item,
    required this.isModeratorMode,
    required this.onSaveDecision,
  });

  final _EnrichedApplication item;
  final bool isModeratorMode;
  final Future<void> Function(
    String status,
    String note,
    bool escalateToAdmin,
  ) onSaveDecision;

  @override
  State<_WebApplicationDetailDialog> createState() =>
      _WebApplicationDetailDialogState();
}

class _WebApplicationDetailDialogState
    extends State<_WebApplicationDetailDialog> {
  late String _selectedStatus;
  late final TextEditingController _notesCtrl;
  late bool _escalateToAdmin;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final stage = _stageFor(widget.item.app);
    if (widget.isModeratorMode) {
      _selectedStatus =
          stage == _PipelineStage.applied ? 'applied' : 'reviewing';
      _notesCtrl = TextEditingController(text: widget.item.app.moderationNote);
    } else {
      _selectedStatus = switch (stage) {
        _PipelineStage.approved => 'accepted',
        _PipelineStage.rejected => 'rejected',
        _PipelineStage.waiting => 'under_review',
        _ => 'submitted',
      };
      _notesCtrl = TextEditingController(text: widget.item.app.adminNotes);
    }
    _escalateToAdmin = widget.item.app.escalatedToAdmin;
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await widget.onSaveDecision(
        _selectedStatus,
        _notesCtrl.text.trim(),
        widget.isModeratorMode && _escalateToAdmin,
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final app = item.app;
    final user = item.user;
    final pro = user != null && isUserProAccount(user);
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
                    child: Text(
                      'Application & Applicant Review',
                      style: AppText.headline,
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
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
                      final leftApplicantPane = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              WebAdminPersonAvatar(
                                name: item.applicantName,
                                photoUrl: item.applicantPhotoUrl,
                                size: 96,
                                isPro: pro,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.applicantName,
                                        style: AppText.title),
                                    if (item.applicantEmail.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        item.applicantEmail,
                                        style: AppText.body,
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    ScholarBirdStatusBadge(
                                      label: _stageBadgeLabel(app),
                                      tone: _stageTone(app),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: widget.isModeratorMode && user == null
                                ? [
                                    WebAdminDetailField(
                                      icon: Icons.fingerprint_rounded,
                                      label: 'Applicant UID',
                                      value: app.userId.isEmpty
                                          ? 'Unavailable'
                                          : app.userId,
                                    ),
                                    WebAdminDetailField(
                                      icon: Icons.public_rounded,
                                      label: 'Country',
                                      value: item.country,
                                    ),
                                    WebAdminDetailField(
                                      icon: Icons.school_outlined,
                                      label: 'Degree',
                                      value: item.degree.isEmpty
                                          ? 'Not specified'
                                          : item.degree,
                                    ),
                                    WebAdminDetailField(
                                      icon: Icons.folder_outlined,
                                      label: 'Documents',
                                      value: '${app.documentCount} attached',
                                    ),
                                  ]
                                : [
                                    WebAdminDetailField(
                                      icon: Icons.phone_outlined,
                                      label: 'Phone',
                                      value: (user?.phone.trim().isNotEmpty ??
                                              false)
                                          ? user!.phone.trim()
                                          : 'Not provided',
                                    ),
                                    WebAdminDetailField(
                                      icon: Icons.public_rounded,
                                      label: 'Country',
                                      value: (user?.country.trim().isNotEmpty ??
                                              false)
                                          ? user!.country.trim()
                                          : item.country,
                                    ),
                                    WebAdminDetailField(
                                      icon: Icons.account_balance_outlined,
                                      label: 'Applicant University',
                                      value: (user?.university
                                                  .trim()
                                                  .isNotEmpty ??
                                              false)
                                          ? user!.university.trim()
                                          : 'Not set',
                                    ),
                                    WebAdminDetailField(
                                      icon: Icons.grade_outlined,
                                      label: 'Degree & CGPA',
                                      value: user != null && user.cgpa > 0
                                          ? '${user.degree.isEmpty ? "Student" : user.degree} · CGPA ${user.cgpa.toStringAsFixed(2)}'
                                          : (user?.degree.trim().isNotEmpty ??
                                                  false)
                                              ? user!.degree.trim()
                                              : 'Not set',
                                    ),
                                  ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            widget.isModeratorMode
                                ? 'Moderator Review Status'
                                : 'Decision Stage',
                            style: AppText.label,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: widget.isModeratorMode
                                ? [
                                    ChoiceChip(
                                      label: const Text('Applied'),
                                      selected: _selectedStatus == 'applied',
                                      onSelected: (_) => setState(
                                        () => _selectedStatus = 'applied',
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Waiting'),
                                      selected: _selectedStatus == 'reviewing',
                                      onSelected: (_) => setState(
                                        () => _selectedStatus = 'reviewing',
                                      ),
                                    ),
                                  ]
                                : [
                                    ChoiceChip(
                                      label: const Text('Applied'),
                                      selected: _selectedStatus == 'submitted',
                                      onSelected: (_) => setState(
                                        () => _selectedStatus = 'submitted',
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Waiting'),
                                      selected:
                                          _selectedStatus == 'under_review',
                                      onSelected: (_) => setState(
                                        () => _selectedStatus = 'under_review',
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Approved'),
                                      selected: _selectedStatus == 'accepted',
                                      onSelected: (_) => setState(
                                        () => _selectedStatus = 'accepted',
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Rejected'),
                                      selected: _selectedStatus == 'rejected',
                                      onSelected: (_) => setState(
                                        () => _selectedStatus = 'rejected',
                                      ),
                                    ),
                                  ],
                          ),
                          if (widget.isModeratorMode) ...[
                            const SizedBox(height: 12),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Escalate to Admin'),
                              subtitle: const Text(
                                'Flag for final Admin Approved / Rejected decision',
                              ),
                              value: _escalateToAdmin,
                              onChanged: (v) =>
                                  setState(() => _escalateToAdmin = v),
                            ),
                          ],
                        ],
                      );

                      final rightDetailsPane = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Applied Scholarship', style: AppText.label),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: ScholarBirdColors.background,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: ScholarBirdColors.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.scholarshipTitle,
                                    style: AppText.title),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (item.university.isNotEmpty)
                                      item.university,
                                    item.country,
                                    if (item.degree.isNotEmpty) item.degree,
                                  ].join(' · '),
                                  style: AppText.caption,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Applied on ${formatAdminDate(app.appliedAt)} · Documents: ${app.documentCount}',
                                  style: AppText.caption,
                                ),
                              ],
                            ),
                          ),
                          if (app.checklist.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text('Application Checklist', style: AppText.label),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: app.checklist.entries
                                  .map(
                                    (entry) => ScholarBirdStatusBadge(
                                      label: entry.key,
                                      tone: entry.value
                                          ? ScholarBirdTone.success
                                          : ScholarBirdTone.neutral,
                                      icon: entry.value
                                          ? Icons.check_rounded
                                          : Icons.radio_button_unchecked,
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          if (!widget.isModeratorMode &&
                              app.moderationNote.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text('Moderator Note', style: AppText.label),
                            const SizedBox(height: 6),
                            Text(app.moderationNote.trim(), style: AppText.body),
                          ],
                          const SizedBox(height: 16),
                          TextField(
                            controller: _notesCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(
                              labelText: widget.isModeratorMode
                                  ? 'Moderator Review Note'
                                  : 'Admin Review Notes',
                              hintText: widget.isModeratorMode
                                  ? 'Add verification or escalation notes...'
                                  : 'Add decision feedback or verification notes...',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                            ),
                          ),
                        ],
                      );

                      if (wide) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: leftApplicantPane),
                            const SizedBox(width: 22),
                            Expanded(flex: 6, child: rightDetailsPane),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          leftApplicantPane,
                          const SizedBox(height: 18),
                          rightDetailsPane,
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ScholarBirdColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(_saving ? 'Saving…' : 'Save Decision'),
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
