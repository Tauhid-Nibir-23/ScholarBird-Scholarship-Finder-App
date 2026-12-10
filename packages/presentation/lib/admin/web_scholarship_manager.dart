import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'scholarship_media_capture.dart';

enum _WebScholarshipFilter {
  all('All'),
  published('Published'),
  hidden('Hidden'),
  fullyFunded('Fully Funded');

  const _WebScholarshipFilter(this.label);
  final String label;
}

enum ScholarshipEditorInitialAction { none, cameraScan, uploadScan }

/// Spacious Web-only Scholarships management studio shared between the Admin
/// Console and Moderator Workspace without altering Mobile or Desktop UI.
class WebScholarshipsManagementTab extends StatefulWidget {
  const WebScholarshipsManagementTab({
    required this.isModeratorMode,
    super.key,
  });

  final bool isModeratorMode;

  @override
  State<WebScholarshipsManagementTab> createState() =>
      _WebScholarshipsManagementTabState();
}

class _WebScholarshipsManagementTabState
    extends State<WebScholarshipsManagementTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  _WebScholarshipFilter _filter = _WebScholarshipFilter.all;
  ScholarshipSortOption _sortOption = ScholarshipSortOption.defaultOrder;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Scholarship> _applyFiltersAndSort(List<Scholarship> source) {
    final q = _query.trim().toLowerCase();
    final filtered = source.where((s) {
      switch (_filter) {
        case _WebScholarshipFilter.all:
          break;
        case _WebScholarshipFilter.published:
          if (s.isHidden) {
            return false;
          }
        case _WebScholarshipFilter.hidden:
          if (!s.isHidden) {
            return false;
          }
        case _WebScholarshipFilter.fullyFunded:
          if (!s.funding.toLowerCase().contains('full')) {
            return false;
          }
      }
      if (q.isEmpty) {
        return true;
      }
      return s.title.toLowerCase().contains(q) ||
          s.university.toLowerCase().contains(q) ||
          s.country.toLowerCase().contains(q) ||
          s.degree.toLowerCase().contains(q) ||
          s.funding.toLowerCase().contains(q) ||
          s.field.toLowerCase().contains(q) ||
          s.deadline.toLowerCase().contains(q);
    }).toList();
    return ScholarshipFilterService.sort(filtered, sortBy: _sortOption);
  }

  Future<void> _openEditor(
    BuildContext context, {
    Scholarship? existing,
    ScholarshipEditorInitialAction initialAction =
        ScholarshipEditorInitialAction.none,
  }) async {
    final repo = ScholarBirdScope.of(context).scholarshipRepository;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WebScholarshipEditorDialog(
        repo: repo,
        existing: existing,
        isModeratorMode: widget.isModeratorMode,
        initialAction: initialAction,
      ),
    );
  }

  Future<void> _togglePublished(BuildContext context, Scholarship s) async {
    try {
      await ScholarBirdScope.of(context)
          .scholarshipRepository
          .updateScholarship(s.id, <String, dynamic>{'isHidden': !s.isHidden});
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.isHidden
                ? '"${s.title}" is now Published to students.'
                : '"${s.title}" moved to Hidden Drafts.',
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update status: $e')),
        );
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, Scholarship s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Scholarship'),
        content: Text(
          'Permanently delete "${s.title}" from the scholarship catalog?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    try {
      await ScholarBirdScope.of(context)
          .scholarshipRepository
          .deleteScholarship(s.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return ColoredBox(
      color: ScholarBirdColors.background,
      child: StreamBuilder<List<Scholarship>>(
        stream: deps.scholarshipRepository.watchScholarships(
          includeHidden: true,
        ),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const ScholarBirdStateView.loading(
              message: 'Loading scholarships catalogue…',
            );
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ScholarBirdStateView.error(
                  title: 'Unable to Load Scholarships',
                  message:
                      'Could not load scholarship records (${snap.error}). Check Firestore permissions or connection.',
                ),
              ),
            );
          }
          final all = snap.data ?? const <Scholarship>[];
          final publishedCount = all.where((s) => !s.isHidden).length;
          final hiddenCount = all.length - publishedCount;
          final fullyFundedCount = all
              .where((s) => s.funding.toLowerCase().contains('full'))
              .length;
          final filtered = _applyFiltersAndSort(all);

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1680),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
                children: [
                  _CatalogHeaderCard(
                    isModeratorMode: widget.isModeratorMode,
                    totalCount: all.length,
                    publishedCount: publishedCount,
                    hiddenCount: hiddenCount,
                    fullyFundedCount: fullyFundedCount,
                    onCameraScan: () => _openEditor(
                      context,
                      initialAction:
                          ScholarshipEditorInitialAction.cameraScan,
                    ),
                    onUploadNoticeScan: () => _openEditor(
                      context,
                      initialAction:
                          ScholarshipEditorInitialAction.uploadScan,
                    ),
                    onAddManual: () => _openEditor(context),
                  ),
                  const SizedBox(height: 16),
                  _CatalogToolbar(
                    controller: _searchCtrl,
                    query: _query,
                    activeFilter: _filter,
                    sortOption: _sortOption,
                    onQueryChanged: (v) => setState(() => _query = v),
                    onFilterChanged: (f) => setState(() => _filter = f),
                    onSortChanged: (s) => setState(() => _sortOption = s),
                    onClearSearch: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  ),
                  const SizedBox(height: 16),
                  if (all.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(36),
                        child: ScholarBirdStateView.empty(
                          icon: Icons.school_outlined,
                          title: 'No Scholarships',
                          message:
                              'No scholarships yet. Click Add Scholarship or scan a university flyer with AI Camera.',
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
                              Icons.search_off_rounded,
                              size: 40,
                              color: ScholarBirdColors.primary,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'No scholarships match this search or filter.',
                              style: AppText.label,
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _query = '';
                                  _filter = _WebScholarshipFilter.all;
                                  _sortOption =
                                      ScholarshipSortOption.defaultOrder;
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
                      (s) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _WebAdminScholarshipRowCard(
                          scholarship: s,
                          allowDelete: !widget.isModeratorMode,
                          onEdit: () => _openEditor(context, existing: s),
                          onTogglePublished: () => _togglePublished(context, s),
                          onDelete: () => _confirmDelete(context, s),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CatalogHeaderCard extends StatelessWidget {
  const _CatalogHeaderCard({
    required this.isModeratorMode,
    required this.totalCount,
    required this.publishedCount,
    required this.hiddenCount,
    required this.fullyFundedCount,
    required this.onCameraScan,
    required this.onUploadNoticeScan,
    required this.onAddManual,
  });

  final bool isModeratorMode;
  final int totalCount;
  final int publishedCount;
  final int hiddenCount;
  final int fullyFundedCount;
  final VoidCallback onCameraScan;
  final VoidCallback onUploadNoticeScan;
  final VoidCallback onAddManual;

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
      child: LayoutBuilder(
        builder: (_, constraints) {
          final isWide = constraints.maxWidth >= 1060;
          final titleBlock = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      isModeratorMode
                          ? 'Moderator · Scholarships Management'
                          : 'Scholarships Catalogue',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.headline,
                    ),
                  ),
                  const SizedBox(width: 10),
                  ScholarBirdStatusBadge(
                    label: '$totalCount Total',
                    tone: ScholarBirdTone.info,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ScholarBirdStatusBadge(
                    label: '$publishedCount Published',
                    tone: ScholarBirdTone.success,
                  ),
                  ScholarBirdStatusBadge(
                    label: '$hiddenCount Hidden',
                    tone: ScholarBirdTone.warning,
                  ),
                  ScholarBirdStatusBadge(
                    label: '$fullyFundedCount Fully Funded',
                    tone: ScholarBirdTone.info,
                  ),
                ],
              ),
            ],
          );

          final actions = Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onCameraScan,
                style: OutlinedButton.styleFrom(
                  foregroundColor: ScholarBirdColors.primary,
                  side: const BorderSide(color: ScholarBirdColors.primary),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('AI Camera Scan'),
              ),
              OutlinedButton.icon(
                onPressed: onUploadNoticeScan,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.deepNavy,
                  side: const BorderSide(color: ScholarBirdColors.border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                icon: const Icon(Icons.document_scanner_outlined, size: 18),
                label: const Text('Upload Flyer (AI)'),
              ),
              ElevatedButton.icon(
                onPressed: onAddManual,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ScholarBirdColors.primary,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text('Add Scholarship'),
              ),
            ],
          );

          if (isWide) {
            return Row(
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: 16),
                actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 14),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _CatalogToolbar extends StatelessWidget {
  const _CatalogToolbar({
    required this.controller,
    required this.query,
    required this.activeFilter,
    required this.sortOption,
    required this.onQueryChanged,
    required this.onFilterChanged,
    required this.onSortChanged,
    required this.onClearSearch,
  });

  final TextEditingController controller;
  final String query;
  final _WebScholarshipFilter activeFilter;
  final ScholarshipSortOption sortOption;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<_WebScholarshipFilter> onFilterChanged;
  final ValueChanged<ScholarshipSortOption> onSortChanged;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 260, maxWidth: 440),
          child: TextField(
            controller: controller,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText:
                  'Search title, university, country, degree, funding, deadline…',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: ScholarBirdColors.primary,
              ),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: onClearSearch,
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: ScholarBirdColors.surface,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: ScholarBirdColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: ScholarBirdColors.border),
              ),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _WebScholarshipFilter.values
              .map(
                (f) => ChoiceChip(
                  label: Text(f.label),
                  selected: _isSelected(f),
                  onSelected: (_) => onFilterChanged(f),
                ),
              )
              .toList(),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 220, maxWidth: 265),
          child: DropdownButtonFormField<ScholarshipSortOption>(
            key: const ValueKey('web_scholarships_sort_dropdown'),
            isExpanded: true,
            initialValue: sortOption,
            onChanged: (value) {
              if (value != null) {
                onSortChanged(value);
              }
            },
            items: ScholarshipSortOption.values
                .map(
                  (opt) => DropdownMenuItem<ScholarshipSortOption>(
                    value: opt,
                    child: Text(
                      opt.label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                )
                .toList(),
            decoration: InputDecoration(
              labelText: 'Sort by',
              prefixIcon: const Icon(
                Icons.sort_rounded,
                color: ScholarBirdColors.primary,
                size: 20,
              ),
              filled: true,
              fillColor: ScholarBirdColors.surface,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: ScholarBirdColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: ScholarBirdColors.border),
              ),
            ),
          ),
        ),
      ],
    );
  }

  bool _isSelected(_WebScholarshipFilter f) => f == activeFilter;
}

class _WebAdminScholarshipRowCard extends StatelessWidget {
  const _WebAdminScholarshipRowCard({
    required this.scholarship,
    required this.allowDelete,
    required this.onEdit,
    required this.onTogglePublished,
    required this.onDelete,
  });

  final Scholarship scholarship;
  final bool allowDelete;
  final VoidCallback onEdit;
  final VoidCallback onTogglePublished;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    final fundingLabel =
        s.funding.trim().isEmpty ? 'Funding Unspecified' : s.funding.trim();
    final deadlineLabel =
        s.deadline.trim().isEmpty ? 'Open / Varies' : s.deadline.trim();
    final degreeLabel =
        s.degree.trim().isEmpty ? 'All Degrees' : s.degree.trim();
    final countryLabel =
        s.country.trim().isEmpty ? 'Global' : s.country.trim();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: s.isHidden
              ? AppColors.warning.withValues(alpha: 0.45)
              : ScholarBirdColors.border,
          width: 1.2,
        ),
        boxShadow: AppShadows.soft,
      ),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final isWide = constraints.maxWidth >= 740;
          final thumbnail = _ScholarshipPictureThumbnail(
            title: s.title,
            university: s.university,
            country: countryLabel,
            imageUrl: s.imageUrl,
            width: isWide ? 188 : double.infinity,
            height: isWide ? 128 : 160,
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      s.title,
                      style: AppText.title.copyWith(fontSize: 17.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ScholarBirdStatusBadge(
                    label: s.isHidden ? 'Hidden' : 'Published',
                    tone: s.isHidden
                        ? ScholarBirdTone.warning
                        : ScholarBirdTone.success,
                    icon: s.isHidden
                        ? Icons.visibility_off_outlined
                        : Icons.check_circle_outline,
                  ),
                  if (s.featured) ...[
                    const SizedBox(width: 6),
                    const ScholarBirdStatusBadge(
                      label: 'Featured',
                      tone: ScholarBirdTone.info,
                      icon: Icons.star_rounded,
                    ),
                  ],
                ],
              ),
              if (s.university.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.account_balance_outlined,
                      size: 15,
                      color: ScholarBirdColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        s.university.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.label.copyWith(
                          color: AppColors.deepNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MetaHighlightChip(
                    icon: Icons.public_rounded,
                    label: 'Country: $countryLabel',
                    color: ScholarBirdColors.ink,
                    background: ScholarBirdColors.background,
                  ),
                  _MetaHighlightChip(
                    icon: Icons.school_outlined,
                    label: 'Degree: $degreeLabel',
                    color: ScholarBirdColors.primaryDark,
                    background: ScholarBirdColors.primarySoft,
                  ),
                  _MetaHighlightChip(
                    icon: Icons.payments_outlined,
                    label: 'Funded: $fundingLabel',
                    color: AppColors.success,
                    background: AppColors.success.withValues(alpha: 0.1),
                  ),
                  _MetaHighlightChip(
                    icon: Icons.event_available_rounded,
                    label: 'Deadline: $deadlineLabel',
                    color: AppColors.warning,
                    background: AppColors.warning.withValues(alpha: 0.12),
                  ),
                  if (s.field.trim().isNotEmpty)
                    _MetaHighlightChip(
                      icon: Icons.category_outlined,
                      label: 'Field: ${s.field.trim()}',
                      color: AppColors.textSecondary,
                      background: ScholarBirdColors.background,
                    ),
                ],
              ),
              if (s.description.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  s.description.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body,
                ),
              ],
            ],
          );

          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Edit'),
              ),
              OutlinedButton.icon(
                onPressed: onTogglePublished,
                icon: Icon(
                  s.isHidden
                      ? Icons.publish_rounded
                      : Icons.visibility_off_outlined,
                  size: 17,
                ),
                label: Text(s.isHidden ? 'Publish' : 'Hide'),
              ),
              if (allowDelete)
                IconButton(
                  tooltip: 'Delete Scholarship',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.danger,
                  ),
                  onPressed: onDelete,
                ),
            ],
          );

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                thumbnail,
                const SizedBox(width: 18),
                Expanded(child: details),
                const SizedBox(width: 16),
                actions,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              thumbnail,
              const SizedBox(height: 12),
              details,
              const SizedBox(height: 12),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _MetaHighlightChip extends StatelessWidget {
  const _MetaHighlightChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      );
}

class _ScholarshipPictureThumbnail extends StatelessWidget {
  const _ScholarshipPictureThumbnail({
    required this.title,
    required this.university,
    required this.country,
    required this.imageUrl,
    required this.width,
    required this.height,
  });

  final String title;
  final String university;
  final String country;
  final String imageUrl;
  final double width;
  final double height;

  Widget _placeholder() {
    final displayText = university.trim().isNotEmpty
        ? university.trim()
        : (title.trim().isNotEmpty ? title.trim() : country);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AppGradients.primary,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.account_balance_rounded,
              color: Colors.white,
              size: 28,
            ),
            const SizedBox(height: 6),
            Text(
              displayText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cleanUrl = imageUrl.trim();
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ScholarBirdColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: cleanUrl.isEmpty
          ? _placeholder()
          : Image.network(
              cleanUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder(),
            ),
    );
  }
}

/// Spacious Web Scholarship create/edit modal featuring left university picture
/// preview, Supabase banner upload, AI Camera / Flyer Vision scanning, and clear
/// Publish / Deadline / Degree / Funding controls for Admins and Moderators.
class WebScholarshipEditorDialog extends StatefulWidget {
  const WebScholarshipEditorDialog({
    required this.repo,
    required this.isModeratorMode,
    this.existing,
    this.initialAction = ScholarshipEditorInitialAction.none,
    super.key,
  });

  final ScholarshipRepository repo;
  final bool isModeratorMode;
  final Scholarship? existing;
  final ScholarshipEditorInitialAction initialAction;

  @override
  State<WebScholarshipEditorDialog> createState() =>
      _WebScholarshipEditorDialogState();
}

class _WebScholarshipEditorDialogState
    extends State<WebScholarshipEditorDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleCtrl =
      TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _universityCtrl =
      TextEditingController(text: widget.existing?.university ?? '');
  late final TextEditingController _countryCtrl =
      TextEditingController(text: widget.existing?.country ?? '');
  late final TextEditingController _degreeCtrl =
      TextEditingController(text: widget.existing?.degree ?? 'Master');
  late final TextEditingController _fieldCtrl =
      TextEditingController(text: widget.existing?.field ?? '');
  late final TextEditingController _fundingCtrl =
      TextEditingController(text: widget.existing?.funding ?? 'Fully Funded');
  late final TextEditingController _amountCtrl =
      TextEditingController(text: widget.existing?.amount ?? '');
  late final TextEditingController _deadlineCtrl =
      TextEditingController(text: widget.existing?.deadline ?? '');
  late final TextEditingController _officialUrlCtrl =
      TextEditingController(text: widget.existing?.officialUrl ?? '');
  late final TextEditingController _imageUrlCtrl =
      TextEditingController(text: widget.existing?.imageUrl ?? '');
  late final TextEditingController _minCgpaCtrl = TextEditingController(
    text: widget.existing?.minCgpa != null
        ? widget.existing!.minCgpa!.toStringAsFixed(2)
        : '',
  );
  late final TextEditingController _eligibilityCtrl = TextEditingController(
    text: widget.existing?.eligibility.join('\n') ?? '',
  );
  late final TextEditingController _benefitsCtrl = TextEditingController(
    text: widget.existing?.benefits.join('\n') ?? '',
  );
  late final TextEditingController _documentsCtrl = TextEditingController(
    text: widget.existing?.documents.join('\n') ?? '',
  );
  late final TextEditingController _descCtrl =
      TextEditingController(text: widget.existing?.description ?? '');
  final TextEditingController _pasteNoticeCtrl = TextEditingController();

  late bool _published = !(widget.existing?.isHidden ?? false);
  late bool _featured = widget.existing?.featured ?? false;
  late bool _ieltsRequired = widget.existing?.ieltsRequired ?? false;
  late bool _englishMediumAccepted =
      widget.existing?.englishMediumAccepted ?? false;
  late bool _researchRequired = widget.existing?.researchRequired ?? false;

  bool _saving = false;
  bool _scanningAi = false;
  bool _uploadingBanner = false;
  bool _fetchingThumbnail = false;
  bool _useFlyerAsBanner = false;
  bool _showPasteTextTool = false;
  String? _statusMessage;
  bool _statusIsError = false;
  PickedScholarshipMedia? _scannedMedia;

  static const _degreeSuggestions = <String>[
    'Bachelor',
    'Master',
    'PhD',
    'Postgraduate Diploma',
  ];

  static const _fundingSuggestions = <String>[
    'Fully Funded',
    'Partial Funding',
    'Tuition Waiver',
    'Stipend',
  ];

  @override
  void initState() {
    super.initState();
    _imageUrlCtrl.addListener(_onImageUrlChanged);
    if (widget.initialAction == ScholarshipEditorInitialAction.cameraScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_scanWithCamera());
        }
      });
    } else if (widget.initialAction ==
        ScholarshipEditorInitialAction.uploadScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_scanWithUploadedFile());
        }
      });
    }
  }

  void _onImageUrlChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _imageUrlCtrl.removeListener(_onImageUrlChanged);
    _titleCtrl.dispose();
    _universityCtrl.dispose();
    _countryCtrl.dispose();
    _degreeCtrl.dispose();
    _fieldCtrl.dispose();
    _fundingCtrl.dispose();
    _amountCtrl.dispose();
    _deadlineCtrl.dispose();
    _officialUrlCtrl.dispose();
    _imageUrlCtrl.dispose();
    _minCgpaCtrl.dispose();
    _eligibilityCtrl.dispose();
    _benefitsCtrl.dispose();
    _documentsCtrl.dispose();
    _descCtrl.dispose();
    _pasteNoticeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDeadlineDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 30)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() {
        _deadlineCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _uploadBannerPic() async {
    final picked = await ScholarshipMediaCaptureScope.pickImageFile(context);
    if (picked == null || !mounted) {
      return;
    }
    final keyFieldsEmpty = _titleCtrl.text.trim().isEmpty &&
        _universityCtrl.text.trim().isEmpty;
    if (keyFieldsEmpty) {
      await _runAiFlyerExtraction(
        picked,
        preferBannerFallbackOnMiss: true,
      );
      return;
    }

    setState(() {
      _scannedMedia = picked;
      _useFlyerAsBanner = true;
      _uploadingBanner = true;
      _statusMessage = 'Uploading university / scholarship picture…';
      _statusIsError = false;
    });
    await _uploadMediaToBannerRepo(picked);
  }

  Future<bool> _fetchUniversityThumbnailFromLink({
    bool silentWhenEmpty = false,
  }) async {
    final url = _officialUrlCtrl.text.trim();
    final university = _universityCtrl.text.trim();
    final country = _countryCtrl.text.trim();
    final title = _titleCtrl.text.trim();

    if (url.isEmpty && university.isEmpty && title.isEmpty) {
      if (!silentWhenEmpty && mounted) {
        setState(() {
          _statusMessage =
              'Enter an Official Apply Link or University name first to fetch a webpage photo.';
          _statusIsError = true;
        });
      }
      return false;
    }

    final resolver = ScholarBirdScope.of(context).thumbnailResolver;
    if (resolver == null) {
      if (!silentWhenEmpty && mounted) {
        setState(() {
          _statusMessage =
              'Webpage thumbnail fetcher is not configured in this test scope.';
          _statusIsError = true;
        });
      }
      return false;
    }

    if (mounted) {
      setState(() {
        _fetchingThumbnail = true;
        if (!silentWhenEmpty) {
          _statusMessage = 'Fetching university photo from link…';
          _statusIsError = false;
        }
      });
    }

    try {
      final resolved = await resolver.resolveThumbnail(
        officialUrl: url,
        university: university,
        country: country,
        title: title,
      );
      if (!mounted) return false;
      final imageUrl = resolved?.imageUrl.trim() ?? '';
      if (imageUrl.isEmpty) {
        setState(() {
          _fetchingThumbnail = false;
          if (!silentWhenEmpty) {
            _statusMessage =
                'No suitable campus photo was found on that webpage; paste an image URL or upload one directly.';
            _statusIsError = false;
          }
        });
        return false;
      }

      setState(() {
        _fetchingThumbnail = false;
        _imageUrlCtrl.text = imageUrl;
        if (!silentWhenEmpty) {
          _statusMessage = resolved?.source == 'wikimedia'
              ? 'Attached university campus photo from Wikimedia Commons.'
              : 'Fetched & attached thumbnail photo from the scholarship webpage!';
          _statusIsError = false;
        }
      });
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _fetchingThumbnail = false;
        if (!silentWhenEmpty) {
          _statusMessage = 'Could not fetch webpage photo: $e';
          _statusIsError = true;
        }
      });
      return false;
    }
  }

  Future<void> _uploadMediaToBannerRepo(PickedScholarshipMedia media) async {
    final repo = widget.repo;
    if (repo is! ScholarshipBannerRepository) {
      setState(() {
        _uploadingBanner = false;
        _statusMessage =
            'Banner preview ready locally. Paste or confirm image URL if using custom storage.';
        _statusIsError = false;
      });
      return;
    }
    try {
      final url = await (repo as ScholarshipBannerRepository)
          .uploadScholarshipBanner(
        fileName: media.fileName,
        bytes: media.bytes,
        contentType: media.mimeType,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _uploadingBanner = false;
        _imageUrlCtrl.text = url;
        _statusMessage = 'Scholarship banner uploaded cleanly.';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _uploadingBanner = false;
        _statusMessage = 'Banner upload notice: $e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _scanWithCamera() async {
    final captured =
        await ScholarshipMediaCaptureScope.captureCameraOrPick(context);
    if (captured == null || !mounted) {
      return;
    }
    await _runAiFlyerExtraction(captured);
  }

  Future<void> _scanWithUploadedFile() async {
    final picked = await ScholarshipMediaCaptureScope.pickImageFile(context);
    if (picked == null || !mounted) {
      return;
    }
    await _runAiFlyerExtraction(picked);
  }

  Future<void> _runAiFlyerExtraction(
    PickedScholarshipMedia media, {
    bool preferBannerFallbackOnMiss = false,
  }) async {
    setState(() {
      _scannedMedia = media;
      _scanningAi = true;
      _statusMessage =
          'Analyzing "${media.fileName}" with ScholarBird AI Vision…';
      _statusIsError = false;
    });

    final aiRepo = ScholarBirdScope.of(context).aiRepository;
    try {
      String raw;
      if (aiRepo is MultimodalAiRepository) {
        raw = await (aiRepo as MultimodalAiRepository).generateFromImage(
          prompt: ScholarshipFlyerParser.buildFlyerExtractionPrompt(),
          imageBytes: media.bytes,
          mimeType: media.mimeType,
          responseMimeType: 'application/json',
        );
      } else {
        throw const AppException(
          'AI image vision requires Gemini proxy/key configuration. Paste flyer text below to auto-fill.',
        );
      }

      final draft = ScholarshipFlyerParser.parseGeminiResponse(raw);
      if (!draft.hasMeaningfulContent) {
        throw const AppException(
          'AI could not read clear scholarship details from that photo.',
        );
      }
      if (!mounted) {
        return;
      }
      _applyExtractedDraft(draft);

      var attachedPhotoFromWeb = false;
      var uploadedFlyerBanner = false;
      if (_useFlyerAsBanner && !preferBannerFallbackOnMiss) {
        await _uploadMediaToBannerRepo(media);
        uploadedFlyerBanner = _imageUrlCtrl.text.trim().isNotEmpty;
      } else {
        setState(() {
          _statusMessage =
              'AI extracted details! Fetching university photo from webpage link…';
          _statusIsError = false;
        });
        attachedPhotoFromWeb = await _fetchUniversityThumbnailFromLink(
          silentWhenEmpty: true,
        );
        if (!attachedPhotoFromWeb &&
            (preferBannerFallbackOnMiss || _useFlyerAsBanner) &&
            _imageUrlCtrl.text.trim().isEmpty) {
          await _uploadMediaToBannerRepo(media);
          uploadedFlyerBanner = _imageUrlCtrl.text.trim().isNotEmpty;
        }
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _scanningAi = false;
        _statusMessage = attachedPhotoFromWeb
            ? 'AI auto-filled scholarship details and attached the university thumbnail from the webpage link!'
            : uploadedFlyerBanner
                ? 'AI auto-filled details and uploaded the picture cleanly.'
                : 'AI extracted fields from flyer! Review left preview & right fields, or click Fetch Pic for a webpage photo.';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      if ((preferBannerFallbackOnMiss || _useFlyerAsBanner) &&
          _imageUrlCtrl.text.trim().isEmpty) {
        unawaited(_uploadMediaToBannerRepo(media));
      }
      setState(() {
        _scanningAi = false;
        _showPasteTextTool = true;
        _statusMessage =
            'Flyer attached! Vision auto-fill unavailable right now ($e). You can paste notice text below to AI-fill or edit directly.';
        _statusIsError = true;
      });
    }
  }

  Future<void> _extractFromPastedText() async {
    final rawText = _pasteNoticeCtrl.text.trim();
    if (rawText.isEmpty) {
      setState(() {
        _statusMessage = 'Paste notice/email text first before parsing.';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _scanningAi = true;
      _statusMessage = 'Extracting scholarship details from notice text…';
      _statusIsError = false;
    });

    final aiRepo = ScholarBirdScope.of(context).aiRepository;
    ExtractedScholarshipDraft draft;
    var usedAi = false;
    try {
      final raw = await aiRepo.generateRaw(
        ScholarshipFlyerParser.buildNoticeTextExtractionPrompt(rawText),
      );
      draft = ScholarshipFlyerParser.parseGeminiResponse(raw);
      usedAi = draft.hasMeaningfulContent;
    } catch (_) {
      draft = const ExtractedScholarshipDraft();
    }

    if (!draft.hasMeaningfulContent) {
      draft = ScholarshipFlyerParser.parseNoticeTextHeuristic(rawText);
    }

    if (!mounted) {
      return;
    }
    _applyExtractedDraft(draft);
    var attachedPhoto = false;
    if (_imageUrlCtrl.text.trim().isEmpty) {
      attachedPhoto = await _fetchUniversityThumbnailFromLink(
        silentWhenEmpty: true,
      );
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _scanningAi = false;
      _statusMessage = attachedPhoto
          ? (usedAi
              ? 'AI parsed notice text & attached university thumbnail!'
              : 'Auto-filled fields from text & attached university thumbnail!')
          : (usedAi
              ? 'AI parsed notice text cleanly — review fields and save!'
              : 'Auto-filled fields from notice text using local structured parser.');
      _statusIsError = false;
    });
  }

  void _applyExtractedDraft(ExtractedScholarshipDraft draft) {
    setState(() {
      if (draft.title.isNotEmpty) {
        _titleCtrl.text = draft.title;
      }
      if (draft.university.isNotEmpty) {
        _universityCtrl.text = draft.university;
      }
      if (draft.country.isNotEmpty) {
        _countryCtrl.text = draft.country;
      }
      if (draft.degree.isNotEmpty) {
        _degreeCtrl.text = draft.degree;
      }
      if (draft.field.isNotEmpty) {
        _fieldCtrl.text = draft.field;
      }
      if (draft.funding.isNotEmpty) {
        _fundingCtrl.text = draft.funding;
      }
      if (draft.amount.isNotEmpty) {
        _amountCtrl.text = draft.amount;
      }
      if (draft.deadline.isNotEmpty) {
        _deadlineCtrl.text = draft.deadline;
      }
      if (draft.officialUrl.isNotEmpty) {
        _officialUrlCtrl.text = draft.officialUrl;
      }
      if (draft.eligibility.isNotEmpty) {
        _eligibilityCtrl.text = draft.eligibility.join('\n');
      }
      if (draft.benefits.isNotEmpty) {
        _benefitsCtrl.text = draft.benefits.join('\n');
      }
      if (draft.documents.isNotEmpty) {
        _documentsCtrl.text = draft.documents.join('\n');
      }
      if (draft.minCgpa != null) {
        _minCgpaCtrl.text = draft.minCgpa!.toStringAsFixed(2);
      }
      _ieltsRequired = draft.ieltsRequired;
      _researchRequired = draft.researchRequired;
      if (draft.description.isNotEmpty) {
        _descCtrl.text = draft.description;
      }
    });
  }

  List<String> _splitLines(String raw) => raw
      .split(RegExp(r'[\n,;]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _statusMessage = 'Please complete all required (*) fields before saving.';
        _statusIsError = true;
      });
      return;
    }

    final title = _titleCtrl.text.trim();
    final university = _universityCtrl.text.trim();
    final country = _countryCtrl.text.trim();
    final degree = _degreeCtrl.text.trim();
    final rawField = _fieldCtrl.text.trim();
    final field = rawField.isEmpty ? 'All Fields' : rawField;
    final funding = _fundingCtrl.text.trim().isEmpty
        ? 'Fully Funded'
        : _fundingCtrl.text.trim();
    final amount = _amountCtrl.text.trim();
    final rawDeadline = _deadlineCtrl.text.trim();
    final deadline = rawDeadline.isEmpty ? 'Open / Varies' : rawDeadline;
    final link = _officialUrlCtrl.text.trim();
    final image = _imageUrlCtrl.text.trim();
    final minCgpa = double.tryParse(_minCgpaCtrl.text.trim());
    var description = _descCtrl.text.trim();
    if (university.isNotEmpty &&
        widget.isModeratorMode &&
        widget.existing != null &&
        !description.toLowerCase().contains(university.toLowerCase())) {
      description = 'Host University: $university\n\n$description';
    }

    // Keep payload compliant with Firestore rules: moderators updating an
    // existing scholarship must only mutate the explicit moderator allowlist.
    final isModeratorUpdate =
        widget.isModeratorMode && widget.existing != null;
    final payload = <String, dynamic>{
      'title': title,
      'country': country,
      'degree': degree,
      'field': field,
      'funding': funding,
      'fundingType': funding,
      'amount': amount.isNotEmpty ? amount : funding,
      'deadline': deadline,
      'description': description,
      'image': image,
      'link': link,
      'sourceUrl': link,
      'minCgpa': minCgpa,
      'ieltsRequired': _ieltsRequired,
      'researchRequired': _researchRequired,
      'isHidden': !_published,
      if (!isModeratorUpdate) ...<String, dynamic>{
        if (university.isNotEmpty) 'university': university,
        'imageUrl': image,
        'officialUrl': link,
        'englishMediumAccepted': _englishMediumAccepted,
        'eligibility': _splitLines(_eligibilityCtrl.text),
        'benefits': _splitLines(_benefitsCtrl.text),
        'documents': _splitLines(_documentsCtrl.text),
        'featured': _featured,
        'isFeatured': _featured,
      },
    };

    setState(() => _saving = true);
    try {
      if (widget.existing == null) {
        await widget.repo.createScholarship(payload);
      } else {
        await widget.repo.updateScholarship(widget.existing!.id, payload);
      }
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existing == null
                ? 'Scholarship saved (${_published ? "Published" : "Hidden"}).'
                : 'Scholarship updated (${_published ? "Published" : "Hidden"}).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _statusMessage = 'Save failed: $e';
        _statusIsError = true;
      });
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    Widget? suffixIcon,
  }) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: ScholarBirdColors.surface,
        suffixIcon: suffixIcon,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ScholarBirdColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ScholarBirdColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: ScholarBirdColors.primary,
            width: 1.5,
          ),
        ),
      );

  String? _requireNonEmpty(String? v, String fieldName) {
    if (v == null || v.trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth = (screenSize.width * 0.92).clamp(320.0, 1180.0);
    final dialogMaxHeight = (screenSize.height * 0.92).clamp(480.0, 900.0);

    final leftMediaPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ScholarBirdColors.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ScholarBirdColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'University / Scholarship Picture',
                style: AppText.title,
              ),
              const SizedBox(height: 10),
              Container(
                height: 196,
                decoration: BoxDecoration(
                  color: ScholarBirdColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: ScholarBirdColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: _imageUrlCtrl.text.trim().isNotEmpty
                    ? Image.network(
                        _imageUrlCtrl.text.trim(),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _scannedMedia != null
                            ? Image.memory(
                                _scannedMedia!.bytes,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _PreviewPlaceholder(
                                  title: _titleCtrl.text,
                                  university: _universityCtrl.text,
                                  country: _countryCtrl.text,
                                ),
                              )
                            : _PreviewPlaceholder(
                                title: _titleCtrl.text,
                                university: _universityCtrl.text,
                                country: _countryCtrl.text,
                              ),
                      )
                    : _scannedMedia != null
                        ? Image.memory(
                            _scannedMedia!.bytes,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _PreviewPlaceholder(
                              title: _titleCtrl.text,
                              university: _universityCtrl.text,
                              country: _countryCtrl.text,
                            ),
                          )
                        : _PreviewPlaceholder(
                            title: _titleCtrl.text,
                            university: _universityCtrl.text,
                            country: _countryCtrl.text,
                          ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: (_uploadingBanner || _scanningAi)
                          ? null
                          : _uploadBannerPic,
                      icon: const Icon(Icons.add_photo_alternate_outlined,
                          size: 17),
                      label: Text(
                        _uploadingBanner ? 'Uploading…' : 'Upload Card Pic',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _fetchingThumbnail
                          ? null
                          : () => unawaited(_fetchUniversityThumbnailFromLink()),
                      icon: _fetchingThumbnail
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.travel_explore_rounded, size: 17),
                      label: Text(
                        _fetchingThumbnail ? 'Fetching…' : 'Fetch Link Pic',
                      ),
                    ),
                  ),
                ],
              ),
              if (_scannedMedia != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _uploadingBanner
                            ? null
                            : () => _uploadMediaToBannerRepo(_scannedMedia!),
                        icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                        label: const Text('Use Scan Pic'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _scanningAi
                            ? null
                            : () => unawaited(
                                  _runAiFlyerExtraction(_scannedMedia!),
                                ),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                        label: const Text('Re-scan AI'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _imageUrlCtrl,
                decoration: _fieldDecoration(
                  label: 'Image / University Photo URL',
                  hint: 'https://… or uploaded banner URL',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: ScholarBirdColors.primarySoft.withValues(alpha: 0.45),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: ScholarBirdColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.document_scanner_rounded,
                    color: ScholarBirdColors.primary,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'AI Notice & Camera Scanner',
                      style: AppText.label,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(
                      () => _showPasteTextTool = !_showPasteTextTool,
                    ),
                    child: Text(_showPasteTextTool ? 'Hide Text' : 'Paste Text'),
                  ),
                ],
              ),
              const Text(
                'Scan a notice photo or flyer sent by university faculty — AI auto-fills title, university, country, degree, funding, deadline & apply link.',
                style: AppText.caption,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _scanningAi ? null : _scanWithCamera,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ScholarBirdColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.photo_camera_rounded, size: 17),
                      label: const Text('Camera AI'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _scanningAi ? null : _scanWithUploadedFile,
                      icon: const Icon(Icons.upload_file_rounded, size: 17),
                      label: const Text('Upload Notice'),
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _useFlyerAsBanner,
                onChanged: (v) =>
                    setState(() => _useFlyerAsBanner = v ?? false),
                title: const Text(
                  'Prefer scanned image as scholarship pic',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              if (_scanningAi) ...[
                const SizedBox(height: 6),
                const LinearProgressIndicator(),
              ],
              if (_showPasteTextTool) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _pasteNoticeCtrl,
                  minLines: 3,
                  maxLines: 5,
                  decoration: _fieldDecoration(
                    label: 'Paste Notice / Flyer Text',
                    hint: 'Paste announcement text or summary table here…',
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _scanningAi ? null : _extractFromPastedText,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('Auto-Fill Fields from Text'),
                ),
              ],
            ],
          ),
        ),
        ),
        const SizedBox(height: 12),
        Material(
          color: ScholarBirdColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: ScholarBirdColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Publish & Requirements', style: AppText.title),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _published,
                onChanged: (v) => setState(() => _published = v),
                title: Text(
                  _published ? 'Published (Live)' : 'Hidden Draft',
                  style: AppText.label.copyWith(
                    color:
                        _published ? AppColors.success : AppColors.warning,
                  ),
                ),
                subtitle: Text(
                  _published
                      ? 'Visible immediately in Web & App search'
                      : 'Only visible in Admin & Moderator console',
                  style: AppText.caption,
                ),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _ieltsRequired,
                onChanged: (v) => setState(() => _ieltsRequired = v),
                title: const Text('IELTS Required'),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _researchRequired,
                onChanged: (v) => setState(() => _researchRequired = v),
                title: const Text('Research Proposal Required'),
              ),
              if (!widget.isModeratorMode || widget.existing == null) ...[
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _englishMediumAccepted,
                  onChanged: (v) =>
                      setState(() => _englishMediumAccepted = v),
                  title: const Text('English Medium (MOI) Accepted'),
                ),
                if (!widget.isModeratorMode)
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _featured,
                    onChanged: (v) => setState(() => _featured = v),
                    title: const Text('Featured Scholarship'),
                  ),
              ],
            ],
          ),
        ),
        ),
      ],
    );

    final rightFieldsPanel = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _titleCtrl,
            validator: (v) => _requireNonEmpty(v, 'Title'),
            decoration: _fieldDecoration(
              label: 'Scholarship Title *',
              hint: 'e.g. High Commission of New Zealand Scholarships 2027',
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _universityCtrl,
                  decoration: _fieldDecoration(
                    label: 'Host University / Organization',
                    hint: 'e.g. University of Auckland, Otago University',
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextFormField(
                  controller: _countryCtrl,
                  validator: (v) => _requireNonEmpty(v, 'Country'),
                  decoration: _fieldDecoration(
                    label: 'Award Country *',
                    hint: 'e.g. New Zealand, Germany, UK',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _degreeCtrl,
                      validator: (v) => _requireNonEmpty(v, 'Degree'),
                      decoration: _fieldDecoration(
                        label: 'Degree Level *',
                        hint: 'Bachelor, Master, PhD',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _degreeSuggestions
                          .map(
                            (d) => ActionChip(
                              label: Text(
                                d,
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () {
                                final current = _degreeCtrl.text.trim();
                                setState(() {
                                  if (current.isEmpty ||
                                      _degreeSuggestions.contains(current)) {
                                    _degreeCtrl.text = d;
                                  } else if (!current
                                      .toLowerCase()
                                      .contains(d.toLowerCase())) {
                                    _degreeCtrl.text = '$current, $d';
                                  }
                                });
                              },
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _fundingCtrl,
                      validator: (v) => _requireNonEmpty(v, 'Funding'),
                      decoration: _fieldDecoration(
                        label: 'Funding Type *',
                        hint: 'Fully Funded, Partial Funding',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _fundingSuggestions
                          .map(
                            (f) => ActionChip(
                              label: Text(
                                f,
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () =>
                                  setState(() => _fundingCtrl.text = f),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _deadlineCtrl,
                  validator: (v) => _requireNonEmpty(v, 'Deadline'),
                  decoration: _fieldDecoration(
                    label: 'Application Deadline *',
                    hint: 'YYYY-MM-DD or Varies',
                    suffixIcon: IconButton(
                      tooltip: 'Pick deadline date',
                      onPressed: _pickDeadlineDate,
                      icon: const Icon(Icons.calendar_month_rounded),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextFormField(
                  controller: _amountCtrl,
                  decoration: _fieldDecoration(
                    label: 'Grant Amount / Coverage',
                    hint: 'e.g. Full Tuition + NZD 25,000/yr stipend',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _fieldCtrl,
                  decoration: _fieldDecoration(
                    label: 'Subject / Program Areas',
                    hint: 'e.g. IT, Engineering, Environmental Science',
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextFormField(
                  controller: _minCgpaCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: _fieldDecoration(
                    label: 'Minimum CGPA',
                    hint: 'e.g. 3.00',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _officialUrlCtrl,
            keyboardType: TextInputType.url,
            decoration: _fieldDecoration(
              label: 'Official Apply Link / Website URL',
              hint: 'https://…',
            ).copyWith(
              suffixIcon: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: TextButton.icon(
                  onPressed: _fetchingThumbnail
                      ? null
                      : () => unawaited(_fetchUniversityThumbnailFromLink()),
                  icon: _fetchingThumbnail
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.image_search_rounded, size: 16),
                  label: Text(
                    _fetchingThumbnail ? 'Fetching…' : 'Fetch Pic',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
          if (!widget.isModeratorMode || widget.existing == null) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _eligibilityCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: _fieldDecoration(
                label: 'Eligibility Criteria (one per line)',
                hint:
                    'Citizens of 80+ partner countries\nMeet university English requirements',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _benefitsCtrl,
                    minLines: 2,
                    maxLines: 4,
                    decoration: _fieldDecoration(
                      label: 'Benefits (one per line)',
                      hint: 'Full tuition fees\nLiving allowance & health cover',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: TextFormField(
                    controller: _documentsCtrl,
                    minLines: 2,
                    maxLines: 4,
                    decoration: _fieldDecoration(
                      label: 'Required Documents (one per line)',
                      hint: 'Passport, Academic Transcripts, CV, SOP',
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextFormField(
            controller: _descCtrl,
            validator: (v) => _requireNonEmpty(v, 'Description'),
            minLines: 4,
            maxLines: 8,
            decoration: _fieldDecoration(
              label: 'Scholarship Description *',
              hint:
                  'Full overview, offer terms, timeline expectations, and instructions for applicants…',
            ),
          ),
        ],
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: dialogMaxHeight,
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(22, 16, 16, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.deepNavy, ScholarBirdColors.primary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: LayoutBuilder(
                builder: (_, headerConstraints) {
                  final wideHeader = headerConstraints.maxWidth >= 740;
                  final titleArea = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircleAvatar(
                        radius: 20,
                        backgroundColor: Colors.white,
                        child: Icon(
                          Icons.school_rounded,
                          color: ScholarBirdColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.existing == null
                                  ? 'Add Scholarship'
                                  : 'Edit Scholarship',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Use AI Camera / Flyer Upload to extract university notice info automatically.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  final quickButtons = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _scanningAi ? null : _scanWithCamera,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: ScholarBirdColors.primary,
                        ),
                        icon: const Icon(Icons.photo_camera_rounded, size: 17),
                        label: const Text('AI Camera Scan'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _scanningAi ? null : _scanWithUploadedFile,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                        icon: const Icon(Icons.upload_file_rounded, size: 17),
                        label: const Text('Upload Notice'),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white),
                      ),
                    ],
                  );

                  if (wideHeader) {
                    return Row(
                      children: [
                        Expanded(child: titleArea),
                        const SizedBox(width: 12),
                        quickButtons,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleArea,
                      const SizedBox(height: 10),
                      quickButtons,
                    ],
                  );
                },
              ),
            ),
            if (_statusMessage != null)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                color: _statusIsError
                    ? AppColors.warning.withValues(alpha: 0.14)
                    : AppColors.success.withValues(alpha: 0.12),
                child: Row(
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.info_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color:
                          _statusIsError ? AppColors.warning : AppColors.success,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: AppText.caption.copyWith(
                          color: ScholarBirdColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _statusMessage = null),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (_, bodyConstraints) {
                  final wideBody = bodyConstraints.maxWidth >= 820;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: wideBody
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 340, child: leftMediaPanel),
                              const SizedBox(width: 22),
                              Expanded(child: rightFieldsPanel),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              leftMediaPanel,
                              const SizedBox(height: 18),
                              rightFieldsPanel,
                            ],
                          ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: ScholarBirdColors.surface,
                border: Border(
                  top: BorderSide(color: ScholarBirdColors.border),
                ),
              ),
              child: Row(
                children: [
                  ScholarBirdStatusBadge(
                    label: widget.isModeratorMode ? 'Moderator' : 'Admin',
                    tone: ScholarBirdTone.info,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ScholarBirdColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 14,
                      ),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _published
                                ? Icons.publish_rounded
                                : Icons.save_outlined,
                            size: 18,
                          ),
                    label: Text(
                      _saving
                          ? 'Saving…'
                          : (_published
                              ? 'Save & Publish'
                              : 'Save Hidden Draft'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewPlaceholder extends StatelessWidget {
  const _PreviewPlaceholder({
    required this.title,
    required this.university,
    required this.country,
  });

  final String title;
  final String university;
  final String country;

  @override
  Widget build(BuildContext context) {
    final subtitle = university.trim().isNotEmpty
        ? university.trim()
        : (country.trim().isNotEmpty ? country.trim() : 'University Banner');
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            ScholarBirdColors.primarySoft,
            ScholarBirdColors.primary.withValues(alpha: 0.14),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.account_balance_rounded,
            size: 38,
            color: ScholarBirdColors.primary,
          ),
          const SizedBox(height: 8),
          Text(
            title.trim().isNotEmpty ? title.trim() : 'Scholarship Preview',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(color: AppColors.deepNavy),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppText.caption,
          ),
        ],
      ),
    );
  }
}
