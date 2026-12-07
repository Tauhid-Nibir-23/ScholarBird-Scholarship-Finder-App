/// User-facing Reference Resources library.
///
/// Lists the public `reference_resources` collection as a card grid with
/// category filters and a search field. Tapping a card opens the
/// detail screen which can preview or download the file.
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/reference_resource_model.dart';
import '../../services/reference_resources_service.dart';
import '../../theme/app_theme.dart';
import 'reference_resource_detail_screen.dart';

/// Full-page list of reference resources published by admins.
class ReferenceResourcesScreen extends StatefulWidget {
  const ReferenceResourcesScreen({super.key});

  @override
  State<ReferenceResourcesScreen> createState() =>
      _ReferenceResourcesScreenState();
}

class _ReferenceResourcesScreenState extends State<ReferenceResourcesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  ReferenceResourceCategory? _category;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Reference Resources',
          style: AppText.title.copyWith(fontSize: 18),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildHero(context),
            _buildCategoryChips(),
            Expanded(
              child: StreamBuilder<List<ReferenceResourceModel>>(
                stream: ReferenceResourcesService.instance
                    .streamResources(publishedOnly: true),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final items = _filterAndSort(snapshot.data ?? const []);
                  if (items.isEmpty) {
                    return _emptyState(context);
                  }
                  return _buildGrid(items);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: AppGradients.primary,
            borderRadius: BorderRadius.circular(20),
            boxShadow: AppShadows.primaryGlow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.folder_open_rounded,
                        color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sample Documents Library',
                            style: AppText.title
                                .copyWith(fontSize: 16, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text(
                          'CVs, SOPs, recommendation letters & more',
                          style: AppText.caption
                              .copyWith(color: Colors.white.withValues(alpha: 0.85)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search by title, tag, author…',
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: AppColors.textMuted),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          ),
                    border: InputBorder.none,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildCategoryChips() => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            _chip(null, 'All'),
            for (final cat in ReferenceResourceCategory.values)
              _chip(cat, cat.label),
            const SizedBox(width: 8),
          ],
        ),
      );

  Widget _chip(ReferenceResourceCategory? cat, String label) {
    final selected = _category == cat;
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _category = cat),
        backgroundColor: Colors.white,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(
          color: selected ? Colors.white : AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.cardBorder,
        ),
      ),
    );
  }

  List<ReferenceResourceModel> _filterAndSort(
      List<ReferenceResourceModel> source) {
    final query = _searchCtrl.text.trim().toLowerCase();
    Iterable<ReferenceResourceModel> filtered = source;
    if (_category != null) {
      filtered = filtered.where((r) => r.category == _category);
    }
    if (query.isNotEmpty) {
      filtered = filtered.where((r) {
        final hay = <String>[
          r.title,
          r.description,
          r.authorName ?? '',
          ...r.tags,
        ].join(' ').toLowerCase();
        return hay.contains(query);
      });
    }
    final list = filtered.toList()
      ..sort((a, b) {
        final at = a.publishedAt ?? a.updatedAt;
        final bt = b.publishedAt ?? b.updatedAt;
        if (at == null && bt == null) return 0;
        if (at == null) return 1;
        if (bt == null) return -1;
        return bt.compareTo(at);
      });
    return list;
  }

  Widget _buildGrid(List<ReferenceResourceModel> items) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: GridView.builder(
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return _ResourceCard(item: item);
          },
        ),
      );

  Widget _emptyState(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.inbox_rounded,
                    size: 40, color: AppColors.primary),
              ),
              const SizedBox(height: 16),
              Text('No resources yet',
                  style: AppText.title.copyWith(fontSize: 16)),
              const SizedBox(height: 6),
              Text(
                'Sample CVs, SOPs and other reference documents will appear here once admins publish them.',
                style: AppText.caption,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
}

/// Single card in the reference resources grid.
class _ResourceCard extends StatelessWidget {
  const _ResourceCard({required this.item});

  final ReferenceResourceModel item;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ReferenceResourceDetailScreen(resourceId: item.id),
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.cardBorder),
            boxShadow: AppShadows.soft,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _iconForCategory(item.category),
                      color: AppColors.primary,
                    ),
                  ),
                  const Spacer(),
                  _fileBadge(item.fileType),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.title.copyWith(fontSize: 14),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  item.description,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(fontSize: 12),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(item.category.label,
                        style: AppText.caption.copyWith(
                          fontSize: 10,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        )),
                  ),
                  const Spacer(),
                  const Icon(Icons.arrow_forward_rounded,
                      size: 18, color: AppColors.primary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fileBadge(String fileType) {
    final ext = fileType.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primaryDark.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        ext.isEmpty ? 'PDF' : ext,
        style: AppText.caption.copyWith(
          fontSize: 10,
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  IconData _iconForCategory(ReferenceResourceCategory cat) {
    switch (cat) {
      case ReferenceResourceCategory.template:
        return Icons.description_outlined;
      case ReferenceResourceCategory.guide:
        return Icons.menu_book_outlined;
      case ReferenceResourceCategory.checklist:
        return Icons.checklist_rtl_rounded;
      case ReferenceResourceCategory.sample:
        return Icons.star_rate_rounded;
      case ReferenceResourceCategory.other:
        return Icons.folder_open_rounded;
    }
  }
}

/// Utility for opening external URLs in a browser tab.
@visibleForTesting
Future<bool> launchResourceUrl(String url) async {
  if (url.trim().isEmpty) return false;
  return launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}