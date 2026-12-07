/// Moderator Mentors page — tabs for mentors, packages, and reviews.
/// Moderators can hide/show mentors and packages; reviews are
/// read-only because deletion belongs to the user that wrote them.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../admin/widgets/admin_data_table.dart';
import '../../admin/widgets/admin_dialogs.dart';
import '../../admin/widgets/admin_empty_state.dart';
import '../../admin/widgets/admin_section.dart';
import '../../services/moderator/moderator_service.dart';
import '../moderator_palette.dart';

class ModeratorMentorsPage extends StatefulWidget {
  const ModeratorMentorsPage({super.key});

  @override
  State<ModeratorMentorsPage> createState() => _ModeratorMentorsPageState();
}

class _ModeratorMentorsPageState extends State<ModeratorMentorsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);
  bool _showHidden = true;

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: AdminSection(
            title: 'Mentor marketplace',
            subtitle:
                'Moderator view of mentors, packages, and reviews. Hiding '
                'removes the entry from the public marketplace until restored.',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Show hidden',
                  style: TextStyle(color: ModeratorPalette.body, fontSize: 13),
                ),
                Switch(
                  value: _showHidden,
                  activeThumbColor: ModeratorPalette.primary,
                  onChanged: (v) => setState(() => _showHidden = v),
                ),
              ],
            ),
            child: Column(
              children: [
                TabBar(
                  controller: _tab,
                  labelColor: ModeratorPalette.primary,
                  indicatorColor: ModeratorPalette.primary,
                  unselectedLabelColor: ModeratorPalette.body,
                  tabs: const [
                    Tab(text: 'Mentors'),
                    Tab(text: 'Packages'),
                    Tab(text: 'Reviews'),
                  ],
                ),
                const SizedBox(height: 16),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: KeyedSubtree(
                    key: ValueKey(_tab.index),
                    child: switch (_tab.index) {
                      0 => _MentorsTab(showHidden: _showHidden),
                      1 => _PackagesTab(showHidden: _showHidden),
                      _ => _ReviewsTab(),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _MentorsTab extends StatelessWidget {
  const _MentorsTab({required this.showHidden});
  final bool showHidden;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream:
            ModeratorService.instance.watchMentors(includeHidden: showHidden),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const AdminEmptyState(
              icon: Icons.workspace_premium_outlined,
              title: 'No mentors to review',
              message: 'Flagged or hidden mentors will surface here.',
            );
          }
          final rows = docs.map(_MentorRow.new).toList();
          return AdminDataTable<_MentorRow>(
            columns: const [
              AdminTableColumn(label: 'Name'),
              AdminTableColumn(label: 'Specialty'),
              AdminTableColumn(label: 'Country'),
              AdminTableColumn(label: 'Rating'),
              AdminTableColumn(label: 'Status'),
              AdminTableColumn(label: 'Actions'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.name, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.specialty, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.country)),
              DataCell(Text(r.ratingLabel)),
              DataCell(_badge(r.isHidden)),
              DataCell(_actions(r, () => _toggle(context, r))),
            ],
            cardBuilder: (r) => _card(r, () => _toggle(context, r)),
          );
        },
      );

  Widget _badge(bool hidden) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: hidden
              ? ModeratorPalette.danger.withValues(alpha: 0.12)
              : ModeratorPalette.success.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          hidden ? 'Hidden' : 'Live',
          style: TextStyle(
            color: hidden ? ModeratorPalette.danger : ModeratorPalette.success,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      );

  Widget _actions(_MentorRow r, VoidCallback onToggle) => TextButton.icon(
        onPressed: onToggle,
        icon: Icon(r.isHidden ? Icons.visibility : Icons.visibility_off,
            size: 16),
        label: Text(r.isHidden ? 'Restore' : 'Hide'),
        style: TextButton.styleFrom(
          foregroundColor:
              r.isHidden ? ModeratorPalette.success : ModeratorPalette.danger,
        ),
      );

  Widget _card(_MentorRow r, VoidCallback onToggle) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ModeratorPalette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.name,
                style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: ModeratorPalette.heading)),
            const SizedBox(height: 4),
            Text('${r.specialty} · ${r.country}',
                style: const TextStyle(color: ModeratorPalette.body)),
            const SizedBox(height: 10),
            Row(children: [
              _badge(r.isHidden),
              const Spacer(),
              _actions(r, onToggle),
            ]),
          ],
        ),
      );

  Future<void> _toggle(BuildContext context, _MentorRow r) async {
    final confirmed = await AdminDialogs.confirm(
      context: context,
      title: r.isHidden ? 'Restore mentor?' : 'Hide mentor?',
      message:
          'It will ${r.isHidden ? 'reappear' : 'be hidden'} in the marketplace.',
    );
    if (confirmed != true) {
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
    try {
      await ModeratorService.instance.setMentorHidden(
        mentorId: r.id,
        hidden: !r.isHidden,
        moderatorUid: uid,
      );
      if (!context.mounted) {
        return;
      }
      AdminDialogs.success(
        context,
        r.isHidden ? 'Mentor restored.' : 'Mentor hidden.',
      );
    } on Exception catch (e) {
      if (!context.mounted) {
        return;
      }
      AdminDialogs.error(context, 'Could not update: $e');
    }
  }
}

class _MentorRow {
  _MentorRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  String get id => doc.id;
  Map<String, dynamic> get data => doc.data();
  String get name =>
      data['name']?.toString() ?? data['displayName']?.toString() ?? '—';
  String get specialty =>
      data['specialty']?.toString() ?? data['expertise']?.toString() ?? '—';
  String get country => data['country']?.toString() ?? '—';
  bool get isHidden => data['isHidden'] == true;
  String get ratingLabel {
    final r = data['rating'];
    if (r is num) {
      return r.toStringAsFixed(1);
    }
    return '—';
  }
}

class _PackagesTab extends StatelessWidget {
  const _PackagesTab({required this.showHidden});
  final bool showHidden;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ModeratorService.instance.watchMentorPackages(
          includeHidden: showHidden,
        ),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const AdminEmptyState(
              icon: Icons.card_giftcard_outlined,
              title: 'No mentor packages to review',
              message: 'Packages that are hidden will appear here.',
            );
          }
          final rows = docs.map(_PackageRow.new).toList();
          return AdminDataTable<_PackageRow>(
            columns: const [
              AdminTableColumn(label: 'Title'),
              AdminTableColumn(label: 'Mentor'),
              AdminTableColumn(label: 'Price'),
              AdminTableColumn(label: 'Status'),
              AdminTableColumn(label: 'Actions'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.title, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.mentorName)),
              DataCell(Text(r.priceLabel)),
              DataCell(_badge(r.isHidden)),
              DataCell(_actions(r, () => _toggle(context, r))),
            ],
            cardBuilder: (r) => Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ModeratorPalette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ModeratorPalette.heading)),
                  const SizedBox(height: 4),
                  Text('${r.mentorName} · ${r.priceLabel}',
                      style: const TextStyle(color: ModeratorPalette.body)),
                  const SizedBox(height: 10),
                  Row(children: [
                    _badge(r.isHidden),
                    const Spacer(),
                    _actions(r, () => _toggle(context, r)),
                  ]),
                ],
              ),
            ),
          );
        },
      );

  Widget _badge(bool hidden) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: hidden
              ? ModeratorPalette.danger.withValues(alpha: 0.12)
              : ModeratorPalette.success.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          hidden ? 'Hidden' : 'Live',
          style: TextStyle(
            color: hidden ? ModeratorPalette.danger : ModeratorPalette.success,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      );

  Widget _actions(_PackageRow r, VoidCallback onToggle) => TextButton.icon(
        onPressed: onToggle,
        icon: Icon(r.isHidden ? Icons.visibility : Icons.visibility_off,
            size: 16),
        label: Text(r.isHidden ? 'Restore' : 'Hide'),
        style: TextButton.styleFrom(
          foregroundColor:
              r.isHidden ? ModeratorPalette.success : ModeratorPalette.danger,
        ),
      );

  Future<void> _toggle(BuildContext context, _PackageRow r) async {
    final confirmed = await AdminDialogs.confirm(
      context: context,
      title: r.isHidden ? 'Restore package?' : 'Hide package?',
      message:
          'It will ${r.isHidden ? 'reappear' : 'be hidden'} in the marketplace.',
    );
    if (confirmed != true) {
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
    try {
      await ModeratorService.instance.setMentorPackageHidden(
        packageId: r.id,
        hidden: !r.isHidden,
        moderatorUid: uid,
      );
      if (!context.mounted) {
        return;
      }
      AdminDialogs.success(
        context,
        r.isHidden ? 'Package restored.' : 'Package hidden.',
      );
    } on Exception catch (e) {
      if (!context.mounted) {
        return;
      }
      AdminDialogs.error(context, 'Could not update: $e');
    }
  }
}

class _PackageRow {
  _PackageRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  String get id => doc.id;
  Map<String, dynamic> get data => doc.data();
  String get title => data['title']?.toString() ?? '—';
  String get mentorName =>
      data['mentorName']?.toString() ?? data['mentorId']?.toString() ?? '—';
  bool get isHidden => data['isHidden'] == true;
  String get priceLabel {
    final p = data['price'];
    if (p is num) {
      return '${p.toStringAsFixed(0)} ${data['currency'] ?? ''}';
    }
    return p?.toString() ?? '—';
  }
}

class _ReviewsTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ModeratorService.instance.watchMentorReviews(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const AdminEmptyState(
              icon: Icons.reviews_outlined,
              title: 'No reviews to review',
              message: 'Reviews are user-generated and can be hidden via the '
                  'Reports queue. They cannot be edited by moderators.',
            );
          }
          final rows = docs.map(_ReviewRow.new).toList();
          return AdminDataTable<_ReviewRow>(
            columns: const [
              AdminTableColumn(label: 'Mentor'),
              AdminTableColumn(label: 'Reviewer'),
              AdminTableColumn(label: 'Rating'),
              AdminTableColumn(label: 'Excerpt'),
              AdminTableColumn(label: 'Posted'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.mentorName)),
              DataCell(Text(r.reviewerName)),
              DataCell(Text('${r.rating.toStringAsFixed(1)} ★')),
              DataCell(Text(r.excerpt, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.postedLabel)),
            ],
            cardBuilder: (r) => Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ModeratorPalette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r.mentorName} — ${r.rating.toStringAsFixed(1)} ★',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ModeratorPalette.heading)),
                  const SizedBox(height: 6),
                  Text(r.excerpt,
                      style: const TextStyle(color: ModeratorPalette.body)),
                  const SizedBox(height: 6),
                  Text('${r.reviewerName} · ${r.postedLabel}',
                      style: const TextStyle(
                          color: ModeratorPalette.body, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      );
}

class _ReviewRow {
  _ReviewRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  Map<String, dynamic> get data => doc.data();
  String get mentorName =>
      data['mentorName']?.toString() ?? data['mentorId']?.toString() ?? '—';
  String get reviewerName =>
      data['reviewerName']?.toString() ?? data['reviewerId']?.toString() ?? '—';
  double get rating =>
      (data['rating'] is num) ? (data['rating'] as num).toDouble() : 0;
  String get excerpt {
    final body = data['body']?.toString() ?? data['text']?.toString() ?? '';
    return body.length > 80 ? '${body.substring(0, 80)}…' : body;
  }

  String get postedLabel => adminFormatDate(data['createdAt']);
}
