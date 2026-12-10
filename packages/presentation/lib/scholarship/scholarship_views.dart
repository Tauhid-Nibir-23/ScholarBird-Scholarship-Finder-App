import 'dart:async';

import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:url_launcher/url_launcher.dart';

import '../subscription/subscription_views.dart';

typedef ScholarshipCardBuilder = Widget Function(
  BuildContext context,
  Scholarship scholarship,
  bool isSaved,
  bool isSelected,
  VoidCallback onTap,
  VoidCallback? onToggleSave,
);

class ScholarshipDiscoveryView extends StatefulWidget {
  const ScholarshipDiscoveryView({
    super.key,
    this.onOpenScholarship,
    this.initialSavedOnly = false,
    this.showFundingAndSortControls = false,
    this.cardBuilder,
  });

  final ValueChanged<Scholarship>? onOpenScholarship;
  final bool initialSavedOnly;
  final bool showFundingAndSortControls;
  final ScholarshipCardBuilder? cardBuilder;

  @override
  State<ScholarshipDiscoveryView> createState() =>
      _ScholarshipDiscoveryViewState();
}

class _ScholarshipDiscoveryViewState extends State<ScholarshipDiscoveryView> {
  static const int _pageSize = 20;

  final _searchCtrl = TextEditingController();
  final _filterUseCase = const FilterScholarshipsUseCase();
  String _query = '';
  String _country = 'All';
  String _degree = 'All';
  String _subject = 'All';
  String _funding = 'All';
  String _sortBy = 'Default';
  String _ielts = 'All';
  double? _maxMinCgpa;
  int? _maxBacklogs;
  late bool _savedOnly = widget.initialSavedOnly;
  int _visibleCount = _pageSize;
  int _retryNonce = 0;
  Timer? _searchDebounce;
  Scholarship? _selectedScholarship;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() {
        _query = value;
        _visibleCount = _pageSize;
      });
    });
  }

  bool get _hasActiveFilters =>
      _query.trim().isNotEmpty ||
      _country != 'All' ||
      _degree != 'All' ||
      _subject != 'All' ||
      _funding != 'All' ||
      _sortBy != 'Default' ||
      _advancedFilterCount > 0 ||
      _savedOnly;

  int get _advancedFilterCount =>
      (_ielts != 'All' ? 1 : 0) +
      (_maxMinCgpa != null ? 1 : 0) +
      (_maxBacklogs != null ? 1 : 0);

  void _clearFilters() {
    _searchDebounce?.cancel();
    setState(() {
      _searchCtrl.clear();
      _query = '';
      _country = 'All';
      _degree = 'All';
      _subject = 'All';
      _funding = 'All';
      _sortBy = 'Default';
      _ielts = 'All';
      _maxMinCgpa = null;
      _maxBacklogs = null;
      _savedOnly = widget.initialSavedOnly;
      _visibleCount = _pageSize;
    });
  }

  Future<void> _openMoreFilters() async {
    var ielts = _ielts;
    var cgpa = _maxMinCgpa;
    var backlogs = _maxBacklogs;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Expanded(child: Text('More filters')),
              TextButton(
                onPressed: () => setDialogState(() {
                  ielts = 'All';
                  cgpa = null;
                  backlogs = null;
                }),
                child: const Text('Reset'),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: ielts,
                    decoration: const InputDecoration(
                      labelText: 'IELTS Required',
                      isDense: true,
                    ),
                    items: const ['All', 'Required', 'Not Required']
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => ielts = v ?? 'All'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<double?>(
                    initialValue: cgpa,
                    decoration: const InputDecoration(
                      labelText: 'Maximum Min-CGPA',
                      isDense: true,
                    ),
                    items: const <DropdownMenuItem<double?>>[
                      DropdownMenuItem(value: null, child: Text('Any CGPA')),
                      DropdownMenuItem(value: 2.0, child: Text('<= 2.0')),
                      DropdownMenuItem(value: 2.5, child: Text('<= 2.5')),
                      DropdownMenuItem(value: 3.0, child: Text('<= 3.0')),
                      DropdownMenuItem(value: 3.5, child: Text('<= 3.5')),
                    ],
                    onChanged: (v) => setDialogState(() => cgpa = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: backlogs,
                    decoration: const InputDecoration(
                      labelText: 'Maximum Backlogs',
                      isDense: true,
                    ),
                    items: const <DropdownMenuItem<int?>>[
                      DropdownMenuItem(
                        value: null,
                        child: Text('Any Backlogs'),
                      ),
                      DropdownMenuItem(value: 0, child: Text('0 Backlogs')),
                      DropdownMenuItem(value: 1, child: Text('<= 1')),
                      DropdownMenuItem(value: 2, child: Text('<= 2')),
                      DropdownMenuItem(value: 3, child: Text('<= 3')),
                      DropdownMenuItem(value: 5, child: Text('<= 5')),
                    ],
                    onChanged: (v) => setDialogState(() => backlogs = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _ielts = ielts;
                  _maxMinCgpa = cgpa;
                  _maxBacklogs = backlogs;
                  _visibleCount = _pageSize;
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);

    return StreamBuilder<List<Scholarship>>(
      key: ValueKey(_retryNonce),
      stream: deps.scholarshipRepository.watchScholarships(),
      builder: (context, snap) {
        if (snap.hasError) {
          return ScholarBirdStateView.error(
            title: 'Connection Unavailable',
            message:
                'Unable to load scholarships. Check your connection and try again.',
            onAction: () => setState(() => _retryNonce++),
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(
            message: 'Loading scholarship catalogue…',
          );
        }
        final all = snap.data ?? const <Scholarship>[];
        final subInfo = SubscriptionScope.maybeOf(context)?.info;
        final visiblePool = EntitlementPolicy.visibleScholarships(all, subInfo);
        final isTruncated =
            EntitlementPolicy.isCatalogueTruncated(all.length, subInfo);
        final countries = <String>[
          'All',
          ...visiblePool
              .map((s) => s.country.trim())
              .where((c) => c.isNotEmpty)
              .toSet()
              .toList()
            ..sort(),
        ];
        final subjects = <String>[
          'All',
          ...visiblePool
              .map((s) => s.field.trim())
              .where((f) => f.isNotEmpty)
              .toSet()
              .toList()
            ..sort(),
        ];
        final fundings = <String>[
          'All',
          ...visiblePool
              .map((s) => s.funding.trim())
              .where((f) => f.isNotEmpty)
              .toSet()
              .toList()
            ..sort(),
        ];
        var filtered = _filterUseCase(
          scholarships: visiblePool,
          query: _query,
          country: _country,
          degree: _degree,
          subject: _subject,
          funding: _funding,
          ieltsFilter: _ielts,
          maxMinCgpa: _maxMinCgpa,
          maxBacklogsAllowed: _maxBacklogs,
        );
        final sortOption = switch (_sortBy) {
          'Deadline' => ScholarshipSortOption.deadlineSoonest,
          'Deadline (Latest)' => ScholarshipSortOption.deadlineLatest,
          'Title A–Z' => ScholarshipSortOption.titleAsc,
          'Funding (Full First)' => ScholarshipSortOption.fundingPriority,
          'Country (A–Z)' => ScholarshipSortOption.countryAsc,
          'Newest Added' => ScholarshipSortOption.newestFirst,
          _ => ScholarshipSortOption.defaultOrder,
        };
        filtered = ScholarshipFilterService.sort(
          filtered,
          sortBy: sortOption,
        );

        return StreamBuilder<Set<String>>(
          stream: uid == null
              ? Stream.value(const <String>{})
              : deps.scholarshipRepository.watchSavedIds(uid),
          builder: (context, savedSnap) {
            final savedIds = savedSnap.data ?? const <String>{};
            final displayedAll = _savedOnly
                ? filtered.where((s) => savedIds.contains(s.id)).toList()
                : filtered;
            final paged = displayedAll.take(_visibleCount).toList();
            final hasMore = paged.length < displayedAll.length;
            final activeDetail = _selectedScholarship != null &&
                    displayedAll.any((s) => s.id == _selectedScholarship!.id)
                ? _selectedScholarship
                : null;

            final master = LayoutBuilder(
              builder: (context, constraints) {
                final cols = ScholarBirdBreakpoints.gridColumns(
                  constraints.maxWidth,
                  maxColumns: activeDetail != null ? 2 : 3,
                );
                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: _searchCtrl,
                              decoration: InputDecoration(
                                hintText:
                                    'Search scholarships by title, country, subject, or degree…',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _query.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Clear search',
                                        icon: const Icon(Icons.close),
                                        onPressed: () => setState(() {
                                          _searchCtrl.clear();
                                          _query = '';
                                          _visibleCount = _pageSize;
                                        }),
                                      )
                                    : null,
                              ),
                              onChanged: _onSearchChanged,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: 200,
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: countries.contains(_country)
                                        ? _country
                                        : 'All',
                                    decoration: const InputDecoration(
                                      labelText: 'Country',
                                      isDense: true,
                                    ),
                                    items: countries
                                        .map((c) => DropdownMenuItem(
                                              value: c,
                                              child: Text(
                                                c,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) => setState(() {
                                      _country = v ?? 'All';
                                      _visibleCount = _pageSize;
                                    }),
                                  ),
                                ),
                                SizedBox(
                                  width: 180,
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: _degree,
                                    decoration: const InputDecoration(
                                      labelText: 'Degree',
                                      isDense: true,
                                    ),
                                    items: const [
                                      'All',
                                      'Bachelor',
                                      'Master',
                                      'PhD'
                                    ]
                                        .map((d) => DropdownMenuItem(
                                              value: d,
                                              child: Text(
                                                d,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) => setState(() {
                                      _degree = v ?? 'All';
                                      _visibleCount = _pageSize;
                                    }),
                                  ),
                                ),
                                SizedBox(
                                  width: 210,
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: subjects.contains(_subject)
                                        ? _subject
                                        : 'All',
                                    decoration: const InputDecoration(
                                      labelText: 'Subject',
                                      isDense: true,
                                    ),
                                    items: subjects
                                        .map((sub) => DropdownMenuItem(
                                              value: sub,
                                              child: Text(
                                                sub,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) => setState(() {
                                      _subject = v ?? 'All';
                                      _visibleCount = _pageSize;
                                    }),
                                  ),
                                ),
                                if (widget.showFundingAndSortControls) ...[
                                  SizedBox(
                                    width: 190,
                                    child: DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      initialValue: fundings.contains(_funding)
                                          ? _funding
                                          : 'All',
                                      decoration: const InputDecoration(
                                        labelText: 'Funding',
                                        isDense: true,
                                      ),
                                      items: fundings
                                          .map((f) => DropdownMenuItem(
                                                value: f,
                                                child: Text(
                                                  f,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ))
                                          .toList(),
                                      onChanged: (v) => setState(() {
                                        _funding = v ?? 'All';
                                        _visibleCount = _pageSize;
                                      }),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 165,
                                    child: DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      initialValue: _sortBy,
                                      decoration: const InputDecoration(
                                        labelText: 'Sort By',
                                        isDense: true,
                                      ),
                                      items: const [
                                        'Default',
                                        'Deadline',
                                        'Deadline (Latest)',
                                        'Funding (Full First)',
                                        'Country (A–Z)',
                                        'Title A–Z',
                                        'Newest Added',
                                      ]
                                          .map((s) => DropdownMenuItem(
                                                value: s,
                                                child: Text(s),
                                              ))
                                          .toList(),
                                      onChanged: (v) => setState(
                                        () => _sortBy = v ?? 'Default',
                                      ),
                                    ),
                                  ),
                                  ActionChip(
                                    avatar: const Icon(Icons.tune, size: 16),
                                    label: Text(
                                      _advancedFilterCount == 0
                                          ? 'More filters'
                                          : 'More filters ($_advancedFilterCount)',
                                    ),
                                    onPressed: _openMoreFilters,
                                  ),
                                ],
                                if (uid != null)
                                  FilterChip(
                                    label: Text('Saved (${savedIds.length})'),
                                    selected: _savedOnly,
                                    onSelected: (v) => setState(() {
                                      _savedOnly = v;
                                      _visibleCount = _pageSize;
                                    }),
                                  ),
                                if (_hasActiveFilters)
                                  ActionChip(
                                    avatar: const Icon(Icons.filter_alt_off,
                                        size: 16),
                                    label: const Text('Clear filters'),
                                    onPressed: _clearFilters,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ValueListenableBuilder<NetworkStatusSnapshot>(
                              valueListenable: NetworkStatusMonitor.shared,
                              builder: (_, net, __) {
                                if (net.isOnline) {
                                  return const SizedBox.shrink();
                                }
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.warningSoft,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AppColors.warning
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.wifi_off_rounded,
                                        size: 18,
                                        color: AppColors.warning,
                                      ),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'Offline mode: showing cached scholarships where available.',
                                          style: AppText.caption,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            setState(() => _retryNonce++),
                                        child: const Text('Retry'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            Text(
                              'Showing ${paged.length} of ${displayedAll.length} opportunities',
                              style: AppText.caption,
                            ),
                            if (isTruncated) ...[
                              const SizedBox(height: 12),
                              Card(
                                color: AppColors.primarySoft,
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.workspace_premium_outlined,
                                        color: ScholarBirdColors.primaryDark,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          'Free plan displays the first ${EntitlementPolicy.freeCatalogueLimit} of ${all.length} scholarships. Upgrade to Pro for full catalogue access.',
                                          style: AppText.subtitle.copyWith(
                                            color:
                                                ScholarBirdColors.primaryDark,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        onPressed: () =>
                                            Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const SubscriptionUpgradeView(),
                                          ),
                                        ),
                                        child: const Text('Upgrade to Pro'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (paged.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: ScholarBirdStateView.empty(
                          icon: _savedOnly
                              ? Icons.bookmark_border
                              : Icons.search_off_rounded,
                          title: _savedOnly
                              ? 'No Saved Scholarships'
                              : 'No Matching Results',
                          message: _savedOnly
                              ? 'No saved scholarships yet.'
                              : 'No scholarships match your filters.',
                          actionLabel:
                              _hasActiveFilters ? 'Clear filters' : null,
                          onAction: _hasActiveFilters ? _clearFilters : null,
                        ),
                      )
                    else ...[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            mainAxisExtent:
                                (widget.cardBuilder != null ? 320 : 222) *
                                    textScale,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (ctx, idx) {
                              final item = paged[idx];
                              final saved = savedIds.contains(item.id);
                              final isSelected = activeDetail?.id == item.id;
                              final onToggleSave = uid == null
                                  ? null
                                  : () => deps.scholarshipRepository
                                      .toggleSaved(uid, item.id);
                              void onTap() {
                                if (widget.onOpenScholarship != null) {
                                  widget.onOpenScholarship!(item);
                                  return;
                                }
                                final wideSplit =
                                    MediaQuery.sizeOf(context).width >= 1024;
                                if (wideSplit) {
                                  setState(() => _selectedScholarship = item);
                                  return;
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ScholarshipDetailView(
                                      scholarship: item,
                                    ),
                                  ),
                                );
                              }

                              return RepaintBoundary(
                                child: widget.cardBuilder != null
                                    ? widget.cardBuilder!(
                                        ctx,
                                        item,
                                        saved,
                                        isSelected,
                                        onTap,
                                        onToggleSave,
                                      )
                                    : _ScholarshipCard(
                                        scholarship: item,
                                        isSaved: saved,
                                        selected: isSelected,
                                        onToggleSave: onToggleSave,
                                        onTap: onTap,
                                      ),
                              );
                            },
                            childCount: paged.length,
                          ),
                        ),
                      ),
                      if (hasMore)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Center(
                              child: OutlinedButton(
                                onPressed: () =>
                                    setState(() => _visibleCount += _pageSize),
                                child: Text(
                                  'Load More (${displayedAll.length - paged.length} remaining)',
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                );
              },
            );

            final allowSplit = MediaQuery.sizeOf(context).width >= 1024 &&
                activeDetail != null;

            return ScholarBirdMasterDetail(
              master: master,
              detail: allowSplit
                  ? Column(
                      children: [
                        Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom:
                                  BorderSide(color: ScholarBirdColors.border),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  activeDetail.title,
                                  style: AppText.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (uid != null)
                                IconButton(
                                  tooltip: savedIds.contains(activeDetail.id)
                                      ? 'Unsave scholarship'
                                      : 'Save scholarship',
                                  icon: Icon(
                                    savedIds.contains(activeDetail.id)
                                        ? Icons.bookmark
                                        : Icons.bookmark_border,
                                    color: ScholarBirdColors.primary,
                                  ),
                                  onPressed: () => deps.scholarshipRepository
                                      .toggleSaved(uid, activeDetail.id),
                                ),
                              IconButton(
                                tooltip: 'Close preview',
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    setState(() => _selectedScholarship = null),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child:
                              _ScholarshipDetailBody(scholarship: activeDetail),
                        ),
                      ],
                    )
                  : null,
            );
          },
        );
      },
    );
  }
}

class _ScholarshipCard extends StatelessWidget {
  const _ScholarshipCard({
    required this.scholarship,
    required this.isSaved,
    required this.onTap,
    this.selected = false,
    this.onToggleSave,
  });

  final Scholarship scholarship;
  final bool isSaved;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onToggleSave;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${scholarship.title}, ${scholarship.country.isEmpty ? 'Global' : scholarship.country}',
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color:
                selected ? ScholarBirdColors.primary : ScholarBirdColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: ScholarBirdStatusBadge(
                        label: scholarship.country.isEmpty
                            ? 'Global'
                            : scholarship.country,
                        tone: ScholarBirdTone.info,
                      ),
                    ),
                    if (onToggleSave != null)
                      IconButton(
                        tooltip:
                            isSaved ? 'Remove bookmark' : 'Save scholarship',
                        icon: Icon(
                          isSaved ? Icons.bookmark : Icons.bookmark_border,
                          color: ScholarBirdColors.primary,
                        ),
                        onPressed: onToggleSave,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  scholarship.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title,
                ),
                const Spacer(),
                Text(
                  [
                    if (scholarship.degree.isNotEmpty) scholarship.degree,
                    if (scholarship.field.isNotEmpty) scholarship.field,
                    if (scholarship.funding.isNotEmpty) scholarship.funding,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.subtitle,
                ),
                const SizedBox(height: 4),
                Text(
                  scholarship.deadline.isEmpty
                      ? 'Rolling deadline'
                      : 'Deadline: ${scholarship.deadline}',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ScholarshipDetailView extends StatelessWidget {
  const ScholarshipDetailView({
    super.key,
    required this.scholarship,
  });

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          scholarship.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (uid != null)
            StreamBuilder<Set<String>>(
              stream: deps.scholarshipRepository.watchSavedIds(uid),
              builder: (_, savedSnap) {
                final isSaved = (savedSnap.data ?? const <String>{})
                    .contains(scholarship.id);
                return IconButton(
                  tooltip: isSaved ? 'Unsave scholarship' : 'Save scholarship',
                  icon: Icon(
                    isSaved ? Icons.bookmark : Icons.bookmark_border,
                  ),
                  onPressed: () => deps.scholarshipRepository
                      .toggleSaved(uid, scholarship.id),
                );
              },
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: _ScholarshipDetailBody(scholarship: scholarship),
        ),
      ),
    );
  }
}

class _ScholarshipDetailBody extends StatefulWidget {
  const _ScholarshipDetailBody({required this.scholarship});

  final Scholarship scholarship;

  @override
  State<_ScholarshipDetailBody> createState() => _ScholarshipDetailBodyState();
}

class _ScholarshipDetailBodyState extends State<_ScholarshipDetailBody> {
  bool _starting = false;

  Future<void> _startTracking() async {
    setState(() => _starting = true);
    try {
      await ScholarBirdScope.of(context)
          .applicationRepository
          .startTracking(widget.scholarship.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Application tracking started.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scholarship;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(s.title, style: AppText.display),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ScholarBirdStatusBadge(
              label: s.country.isEmpty ? 'Global' : s.country,
              tone: ScholarBirdTone.info,
            ),
            if (s.degree.isNotEmpty)
              ScholarBirdStatusBadge(
                label: s.degree,
                tone: ScholarBirdTone.neutral,
              ),
            if (s.field.isNotEmpty)
              ScholarBirdStatusBadge(
                label: s.field,
                tone: ScholarBirdTone.neutral,
              ),
            if (s.funding.isNotEmpty)
              ScholarBirdStatusBadge(
                label: s.funding,
                tone: ScholarBirdTone.success,
              ),
            if (s.deadline.isNotEmpty)
              ScholarBirdStatusBadge(
                label: 'Deadline: ${s.deadline}',
                tone: ScholarBirdTone.warning,
              ),
          ],
        ),
        const SizedBox(height: 20),
        if (s.description.isNotEmpty) ...[
          const Text('Overview', style: AppText.title),
          const SizedBox(height: 6),
          Text(s.description, style: AppText.body),
          const SizedBox(height: 18),
        ],
        if (s.eligibility.isNotEmpty) ...[
          const Text('Eligibility', style: AppText.title),
          const SizedBox(height: 6),
          ...s.eligibility.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $e', style: AppText.body),
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (s.benefits.isNotEmpty) ...[
          const Text('Benefits', style: AppText.title),
          const SizedBox(height: 6),
          ...s.benefits.map(
            (b) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $b', style: AppText.body),
            ),
          ),
          const SizedBox(height: 18),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: _starting ? null : _startTracking,
              icon: const Icon(Icons.playlist_add_check),
              label: Text(_starting ? 'Starting…' : 'Track Application'),
            ),
            if (s.officialUrl.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () {
                  final uri = Uri.tryParse(s.officialUrl);
                  if (uri != null) launchUrl(uri);
                },
                icon: const Icon(Icons.open_in_new),
                label: const Text('Official Site'),
              ),
          ],
        ),
      ],
    );
  }
}

class ApplicationsListView extends StatelessWidget {
  const ApplicationsListView({super.key});

  ScholarBirdTone _tone(ScholarshipApplication app) {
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
    final uid = deps.authRepository.currentUser?.uid;
    if (uid == null) {
      return const ScholarBirdStateView.empty(
        icon: Icons.lock_outline,
        title: 'Sign In Required',
        message: 'Please log in to view applications.',
      );
    }

    return StreamBuilder<List<ScholarshipApplication>>(
      stream: deps.applicationRepository.watchUserApplications(uid),
      builder: (context, snap) {
        if (snap.hasError) {
          return const ScholarBirdStateView.error(
            message: 'Unable to load applications right now.',
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const ScholarBirdStateView.loading(
            message: 'Loading your applications…',
          );
        }
        final apps = snap.data ?? const <ScholarshipApplication>[];
        if (apps.isEmpty) {
          return const ScholarBirdStateView.empty(
            icon: Icons.assignment_outlined,
            title: 'No Applications Yet',
            message: 'No applications yet. Track a scholarship to begin.',
          );
        }

        return StreamBuilder<List<Scholarship>>(
          stream: deps.scholarshipRepository.watchScholarships(),
          builder: (context, scholSnap) {
            final scholarships = scholSnap.data ?? const <Scholarship>[];
            final byId = <String, Scholarship>{
              for (final s in scholarships) s.id: s,
            };
            final byTitle = <String, Scholarship>{
              for (final s in scholarships)
                if (s.title.trim().isNotEmpty) s.title.trim().toLowerCase(): s,
            };

            return Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isWideCard = constraints.maxWidth >= 640;
                    return ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: apps.length + 1,
                      separatorBuilder: (_, idx) =>
                          SizedBox(height: idx == 0 ? 16 : 14),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('My Applications',
                                        style: AppText.headline),
                                    SizedBox(height: 4),
                                    Text(
                                      'Track submission status and complete required checklists',
                                      style: AppText.subtitle,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              ScholarBirdStatusBadge(
                                label: apps.length == 1
                                    ? '1 Application'
                                    : '${apps.length} Applications',
                                icon: Icons.assignment_turned_in_outlined,
                              ),
                            ],
                          );
                        }

                        final app = apps[index - 1];
                        final matched = byId[app.scholarshipId] ??
                            byTitle[app.scholarshipTitle.trim().toLowerCase()];
                        return _ApplicationCard(
                          application: app,
                          matchedScholarship: matched,
                          tone: _tone(app),
                          isWideCard: isWideCard,
                          onOpen: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ApplicationDetailView(application: app),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.matchedScholarship,
    required this.tone,
    required this.isWideCard,
    required this.onOpen,
  });

  static const int _totalChecklistItems = 7;

  final ScholarshipApplication application;
  final Scholarship? matchedScholarship;
  final ScholarBirdTone tone;
  final bool isWideCard;
  final VoidCallback onOpen;

  String _formatDate(DateTime? date) {
    if (date == null) {
      return 'Tracked application';
    }
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = application.imageUrl.trim().isNotEmpty
        ? application.imageUrl.trim()
        : (matchedScholarship?.imageUrl.trim() ?? '');
    final country = application.country.trim().isNotEmpty
        ? application.country.trim()
        : (matchedScholarship?.country.trim().isNotEmpty == true
            ? matchedScholarship!.country.trim()
            : 'Global');
    final degree = application.degree.trim().isNotEmpty
        ? application.degree.trim()
        : (matchedScholarship?.degree.trim() ?? '');
    final completed = application.checklist.values.where((v) => v).length;
    final clampedCompleted = completed.clamp(0, _totalChecklistItems);
    final progress = clampedCompleted / _totalChecklistItems;
    final title = application.scholarshipTitle.trim().isEmpty
        ? 'Scholarship Application'
        : application.scholarshipTitle.trim();

    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: isWideCard ? 248 : double.infinity,
        height: isWideCard ? 184 : 168,
        child: imageUrl.isEmpty
            ? const _ApplicationBannerFallback()
            : Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const _ApplicationBannerFallback(),
              ),
      ),
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.headline.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ScholarBirdStatusBadge(
              label: application.status.label,
              tone: tone,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            _ApplicationMetaItem(
              icon: Icons.public_rounded,
              label: country,
            ),
            if (degree.isNotEmpty)
              _ApplicationMetaItem(
                icon: Icons.school_outlined,
                label: degree,
              ),
            _ApplicationMetaItem(
              icon: Icons.event_outlined,
              label: _formatDate(application.appliedAt),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Checklist · $clampedCompleted / $_totalChecklistItems completed',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.label,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            backgroundColor: ScholarBirdColors.primarySoft,
            color: ScholarBirdColors.primary,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (application.adminNotes.trim().isNotEmpty)
              Expanded(
                child: Text(
                  application.adminNotes.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption,
                ),
              )
            else
              const Spacer(),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.checklist_rounded, size: 18),
              label: const Text('Checklist'),
            ),
          ],
        ),
      ],
    );

    return Material(
      color: ScholarBirdColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ScholarBirdColors.border),
            boxShadow: [
              BoxShadow(
                color: ScholarBirdColors.ink.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: isWideCard
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    picture,
                    const SizedBox(width: 20),
                    Expanded(child: details),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    picture,
                    const SizedBox(height: 14),
                    details,
                  ],
                ),
        ),
      ),
    );
  }
}

class _ApplicationBannerFallback extends StatelessWidget {
  const _ApplicationBannerFallback();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              ScholarBirdColors.primary.withValues(alpha: 0.16),
              ScholarBirdColors.primarySoft,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Center(
          child: Icon(
            Icons.school_rounded,
            size: 46,
            color: ScholarBirdColors.primary,
          ),
        ),
      );
}

class _ApplicationMetaItem extends StatelessWidget {
  const _ApplicationMetaItem({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.textMuted),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      );
}

class ApplicationDetailView extends StatefulWidget {
  const ApplicationDetailView({
    super.key,
    required this.application,
  });

  final ScholarshipApplication application;

  @override
  State<ApplicationDetailView> createState() => _ApplicationDetailViewState();
}

class _ApplicationDetailViewState extends State<ApplicationDetailView> {
  static const _labels = <String, String>{
    'passport': 'Valid Passport',
    'cv': 'Curriculum Vitae (CV)',
    'sop': 'Statement of Purpose (SOP)',
    'recommendationLetter': 'Recommendation Letters',
    'transcript': 'Academic Transcripts',
    'ielts': 'IELTS / Language Proof',
    'researchProposal': 'Research Proposal',
  };

  late Map<String, bool> _checklist;
  late ApplicationStatus _status;

  @override
  void initState() {
    super.initState();
    _checklist = Map<String, bool>.from(widget.application.checklist);
    _status = widget.application.status;
  }

  Future<void> _toggle(String key, bool val) async {
    final uid = ScholarBirdScope.of(context).authRepository.currentUser?.uid;
    if (uid == null) return;
    setState(() => _checklist[key] = val);
    await ScholarBirdScope.of(context).applicationRepository.updateChecklist(
          uid,
          widget.application.id,
          _checklist,
        );
  }

  Future<void> _markSubmitted() async {
    final uid = ScholarBirdScope.of(context).authRepository.currentUser?.uid;
    if (uid == null) return;
    setState(() => _status = ApplicationStatus.submitted);
    await ScholarBirdScope.of(context).applicationRepository.updateStatus(
          uid,
          widget.application.id,
          'SUBMITTED',
        );
  }

  @override
  Widget build(BuildContext context) {
    final completed = _checklist.values.where((v) => v).length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.application.scholarshipTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: ListTile(
                  title: const Text('Application Status'),
                  subtitle: Text(_status.label),
                  trailing: _status == ApplicationStatus.inProgress
                      ? ElevatedButton(
                          onPressed: _markSubmitted,
                          child: const Text('Mark Submitted'),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Checklist · $completed / ${_labels.length} Completed',
                style: AppText.title,
              ),
              const SizedBox(height: 8),
              ..._labels.entries.map((entry) => CheckboxListTile(
                    value: _checklist[entry.key] == true,
                    title: Text(entry.value),
                    onChanged: (v) => _toggle(entry.key, v ?? false),
                  )),
              if (widget.application.adminNotes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    title: const Text('Admin Notes'),
                    subtitle: Text(widget.application.adminNotes),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
