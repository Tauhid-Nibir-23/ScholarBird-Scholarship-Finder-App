// Moderator-side scholarship moderation page.
//
// Moderators can:
//   - review the full scholarship list (live + hidden + flagged)
//   - view full scholarship details in a dialog
//   - create new scholarships via the shared form
//   - edit catalogue fields (title/country/degree/...) via the shared form
//   - hide or restore scholarships (the `isHidden` toggle)
//   - attach a moderation note
//   - flag a scholarship that needs admin verification
//
// Admin-only fields (`adminVerified`, `verifiedBy`, `verifiedAt`) are
// read here for display only; the moderation banner makes the gate
// explicit so moderators know the next step.
//
// All writes go through [ScholarshipModerationService] for moderation
// metadata, and through the shared `ScholarshipFormPage` for catalogue
// content. The Firestore rules restrict moderator updates to the
// combined allowlist (`isHidden / isFlagged / moderationNote /
// adminVerificationRequestedAt|By / hiddenAt|By / updatedAt` plus the
// form's content fields) so admin-only fields stay protected.

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../shared/scholarship/scholarship_form_page.dart';
import '../moderator_palette.dart';
import '../services/scholarship_moderation_service.dart';
import 'widgets/scholarship_view_dialog.dart';

class ModeratorScholarshipsPage extends StatefulWidget {
  const ModeratorScholarshipsPage({super.key});

  @override
  State<ModeratorScholarshipsPage> createState() =>
      _ModeratorScholarshipsPageState();
}

class _ModeratorScholarshipsPageState extends State<ModeratorScholarshipsPage> {
  final TextEditingController _searchController = TextEditingController();
  ScholarshipVisibilityFilter _filter = ScholarshipVisibilityFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _addScholarship() async {
    final String? newId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => ScholarshipFormPage(
          onSaved: (String? id) => Navigator.of(_).pop(id),
        ),
      ),
    );
    if (newId != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Scholarship created.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ScholarshipModerationRow>>(
      stream: ScholarshipModerationService.instance.watch(
        filter: _filter,
        query: _searchController.text,
      ),
      builder: (BuildContext context,
          AsyncSnapshot<List<ScholarshipModerationRow>> snap) {
        final List<ScholarshipModerationRow> rows = snap.data ?? <ScholarshipModerationRow>[];

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _Header(
                  filter: _filter,
                  count: rows.length,
                  onAdd: _addScholarship,
                ),
                const SizedBox(height: 16),
                _AdminGateBanner(),
                const SizedBox(height: 16),
                _Toolbar(
                  searchController: _searchController,
                  filter: _filter,
                  onFilter: (ScholarshipVisibilityFilter f) =>
                      setState(() => _filter = f),
                  onSearch: (String _) => setState(() {}),
                ),
                const SizedBox(height: 16),
                if (snap.connectionState == ConnectionState.waiting)
                  const _LoadingBlock()
                else if (rows.isEmpty)
                  const _EmptyBlock()
                else
                  _ScholarshipTable(rows: rows),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.filter,
    required this.count,
    required this.onAdd,
  });
  final ScholarshipVisibilityFilter filter;
  final int count;
  final Future<void> Function() onAdd;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Scholarships',
                style: TextStyle(
                  color: ModeratorPalette.heading,
                  fontWeight: FontWeight.w700,
                  fontSize: 24,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Review the live scholarship catalogue. Moderators can view, edit, hide, restore, or escalate for admin verification.',
                style: TextStyle(color: ModeratorPalette.body, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: ModeratorPalette.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: ModeratorPalette.border),
          ),
          child: Text(
            '${filter.label} · $count',
            style: const TextStyle(
              color: ModeratorPalette.body,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add scholarship'),
          style: FilledButton.styleFrom(
            backgroundColor: ModeratorPalette.primary,
            foregroundColor: Colors.white,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle:
                const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _AdminGateBanner extends StatelessWidget {
  const _AdminGateBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ModeratorPalette.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ModeratorPalette.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: ModeratorPalette.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.admin_panel_settings_outlined,
                color: ModeratorPalette.warning, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const <Widget>[
                Text(
                  'Admin verification required',
                  style: TextStyle(
                    color: ModeratorPalette.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'You can hide or flag scholarships, but only an admin can mark a scholarship as admin-verified.',
                  style: TextStyle(color: ModeratorPalette.body, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.searchController,
    required this.filter,
    required this.onFilter,
    required this.onSearch,
  });

  final TextEditingController searchController;
  final ScholarshipVisibilityFilter filter;
  final ValueChanged<ScholarshipVisibilityFilter> onFilter;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool stacked = c.maxWidth < 720;
        final Widget searchField = TextField(
          controller: searchController,
          onChanged: onSearch,
          decoration: InputDecoration(
            hintText: 'Search title, provider, country…',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            filled: true,
            fillColor: ModeratorPalette.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: ModeratorPalette.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: ModeratorPalette.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: ModeratorPalette.primary),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            isDense: true,
          ),
        );

        final Widget filterChips = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ScholarshipVisibilityFilter.values
              .map((ScholarshipVisibilityFilter f) => _Chip(
                    label: f.label,
                    selected: f == filter,
                    onTap: () => onFilter(f),
                  ))
              .toList(),
        );

        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              searchField,
              const SizedBox(height: 12),
              filterChips,
            ],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: searchField),
            const SizedBox(width: 16),
            filterChips,
          ],
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? ModeratorPalette.primary.withValues(alpha: 0.10)
              : ModeratorPalette.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? ModeratorPalette.primary
                : ModeratorPalette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected
                ? ModeratorPalette.primary
                : ModeratorPalette.body,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _ScholarshipTable extends StatelessWidget {
  const _ScholarshipTable({required this.rows});
  final List<ScholarshipModerationRow> rows;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool dense = c.maxWidth >= 880;
        if (dense) return _Table(rows: rows);
        return Column(
          children: rows.map((ScholarshipModerationRow r) => _Card(row: r)).toList(),
        );
      },
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.rows});
  final List<ScholarshipModerationRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 20,
          headingRowHeight: 44,
          dataRowMinHeight: 60,
          dataRowMaxHeight: 80,
          columns: const <DataColumn>[
            DataColumn(label: Text('Title')),
            DataColumn(label: Text('Provider')),
            DataColumn(label: Text('Country')),
            DataColumn(label: Text('Level')),
            DataColumn(label: Text('Deadline')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Admin')),
            DataColumn(label: Text('Actions')),
          ],
          rows: rows
              .map((ScholarshipModerationRow r) => DataRow(
                    cells: <DataCell>[
                      DataCell(Text(r.title,
                          style: const TextStyle(
                              color: ModeratorPalette.heading,
                              fontWeight: FontWeight.w600))),
                      DataCell(Text(r.provider)),
                      DataCell(Text(r.country)),
                      DataCell(Text(r.level)),
                      DataCell(Text(_fmtDate(r.deadline))),
                      DataCell(_StatusBadge(row: r)),
                      DataCell(_AdminVerifiedBadge(verified: r.adminVerified)),
                      DataCell(_RowActions(row: r)),
                    ],
                  ))
              .toList(),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.row});
  final ScholarshipModerationRow row;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  row.title,
                  style: const TextStyle(
                    color: ModeratorPalette.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              _StatusBadge(row: row),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${row.provider} · ${row.country} · ${row.level}',
            style: const TextStyle(color: ModeratorPalette.body, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Icon(Icons.event_outlined, size: 14, color: ModeratorPalette.body),
              const SizedBox(width: 4),
              Text(
                'Deadline ${_fmtDate(row.deadline)}',
                style: const TextStyle(color: ModeratorPalette.body, fontSize: 12),
              ),
              const SizedBox(width: 12),
              _AdminVerifiedBadge(verified: row.adminVerified),
            ],
          ),
          const SizedBox(height: 12),
          _RowActions(row: row),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.row});
  final ScholarshipModerationRow row;

  @override
  Widget build(BuildContext context) {
    final bool hidden = row.isHidden;
    final Color c = hidden ? ModeratorPalette.danger : ModeratorPalette.success;
    final String label = hidden ? 'Hidden' : 'Live';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: c,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AdminVerifiedBadge extends StatelessWidget {
  const _AdminVerifiedBadge({required this.verified});
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final Color c = verified ? ModeratorPalette.success : ModeratorPalette.warning;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          verified ? Icons.verified_rounded : Icons.verified_outlined,
          size: 14,
          color: c,
        ),
        const SizedBox(width: 4),
        Text(
          verified ? 'Verified' : 'Pending',
          style: TextStyle(
            color: c,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _RowActions extends StatelessWidget {
  const _RowActions({required this.row});
  final ScholarshipModerationRow row;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: <Widget>[
        _ActionButton(
          icon: Icons.info_outline_rounded,
          color: ModeratorPalette.primary,
          label: 'View',
          onTap: () => _viewDetails(context),
        ),
        _ActionButton(
          icon: Icons.edit_outlined,
          color: ModeratorPalette.primary,
          label: 'Edit',
          onTap: () => _edit(context),
        ),
        _ActionButton(
          icon: row.isHidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
          color: row.isHidden ? ModeratorPalette.success : ModeratorPalette.danger,
          label: row.isHidden ? 'Restore' : 'Hide',
          onTap: () => _confirmToggle(context),
        ),
        _ActionButton(
          icon: Icons.admin_panel_settings_outlined,
          color: ModeratorPalette.warning,
          label: 'Escalate',
          onTap: () => _escalate(context),
        ),
        _ActionButton(
          icon: Icons.note_alt_outlined,
          color: ModeratorPalette.primary,
          label: 'Note',
          onTap: () => _editNote(context),
        ),
      ],
    );
  }

  Future<void> _viewDetails(BuildContext context) async {
    await ScholarshipViewDialog.show(context, scholarshipId: row.id);
  }

  Future<void> _edit(BuildContext context) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await FirebaseFirestore.instance.collection('scholarships').doc(row.id).get();
      if (!doc.exists) {
        _showError(context, 'Scholarship no longer exists.');
        return;
      }
      if (!context.mounted) return;
      final String? newId = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => ScholarshipFormPage(
            scholarship: doc,
            onSaved: (String? id) => Navigator.of(_).pop(id),
          ),
        ),
      );
      if (newId != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Scholarship updated.')),
        );
      }
    } on Exception catch (e) {
      if (!context.mounted) return;
      _showError(context, 'Could not open editor: $e');
    }
  }

  Future<void> _confirmToggle(BuildContext context) async {
    final bool next = !row.isHidden;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(next ? 'Hide scholarship?' : 'Restore scholarship?'),
        content: Text(next
            ? 'Students will no longer see "${row.title}". You can restore it later.'
            : '"${row.title}" will become visible to students again.'),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: next ? ModeratorPalette.danger : ModeratorPalette.success,
            ),
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(next ? 'Hide' : 'Restore'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _showError(context, 'You must be signed in to take moderation actions.');
      return;
    }
    try {
      await ScholarshipModerationService.instance.setHidden(
        scholarshipId: row.id,
        hidden: next,
        moderatorUid: uid,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(next
              ? '"${row.title}" is now hidden from students.'
              : '"${row.title}" is visible to students again.'),
          backgroundColor:
              next ? ModeratorPalette.danger : ModeratorPalette.success,
        ),
      );
    } on Exception catch (e) {
      if (!context.mounted) return;
      _showError(context, 'Could not update scholarship: $e');
    }
  }

  Future<void> _escalate(BuildContext context) async {
    final TextEditingController c = TextEditingController();
    final String? note = await showDialog<String>(
      context: context,
      builder: (BuildContext c2) => AlertDialog(
        title: const Text('Escalate to admin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Send this scholarship to an admin for verification. '
              'Add a short reason so the admin knows what to look at.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              maxLines: 3,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Reason for admin verification…',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c2).pop(),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.of(c2).pop(c.text.trim()),
            child: const Text('Escalate'),
          ),
        ],
      ),
    );
    c.dispose();
    if (note == null || note.isEmpty) return;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _showError(context, 'You must be signed in to escalate.');
      return;
    }
    try {
      await ScholarshipModerationService.instance.requestAdminVerification(
        scholarshipId: row.id,
        note: note,
        moderatorUid: uid,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${row.title}" sent to admin for verification.'),
          backgroundColor: ModeratorPalette.warning,
        ),
      );
    } on Exception catch (e) {
      if (!context.mounted) return;
      _showError(context, 'Could not escalate: $e');
    }
  }

  Future<void> _editNote(BuildContext context) async {
    final TextEditingController c = TextEditingController(text: row.moderationNote);
    final String? next = await showDialog<String>(
      context: context,
      builder: (BuildContext c2) => AlertDialog(
        title: const Text('Moderation note'),
        content: TextField(
          controller: c,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Note visible to admins…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c2).pop(),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(c2).pop(c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (next == null) return;
    try {
      await ScholarshipModerationService.instance.setModerationNote(
        scholarshipId: row.id,
        note: next,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Moderation note saved.')),
      );
    } on Exception catch (e) {
      if (!context.mounted) return;
      _showError(context, 'Could not save note: $e');
    }
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: ModeratorPalette.danger,
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingBlock extends StatelessWidget {
  const _LoadingBlock();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: const CircularProgressIndicator(),
    );
  }
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(32),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const <Widget>[
          Icon(Icons.search_off_rounded, color: ModeratorPalette.body, size: 36),
          SizedBox(height: 8),
          Text(
            'No scholarships match the current filter.',
            style: TextStyle(color: ModeratorPalette.body, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

String _fmtDate(DateTime? d) {
  if (d == null) return '—';
  return DateFormat.yMMMd().format(d);
}
