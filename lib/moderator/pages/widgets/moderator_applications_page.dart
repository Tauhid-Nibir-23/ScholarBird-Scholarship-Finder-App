/// Moderator Applications page — review queue for applications, with
/// per-document status updates and an "escalate to admin" action.
///
/// Reads from `ApplicationModerationService` (the moderator-side view of
/// the `applications` collection) and writes back through the same
/// service so the moderator's restricted field set is enforced.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../models/document_model.dart';
import '../../../services/admin_cloud_functions.dart';
import '../../moderator_palette.dart';
import '../../services/application_moderation_service.dart';

class ModeratorApplicationsPage extends StatefulWidget {
  const ModeratorApplicationsPage({super.key});

  @override
  State<ModeratorApplicationsPage> createState() =>
      _ModeratorApplicationsPageState();
}

class _ModeratorApplicationsPageState extends State<ModeratorApplicationsPage> {
  ApplicationQueueFilter _filter = ApplicationQueueFilter.all;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();
  String? _selectedId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _Header(
              filter: _filter,
              onFilter: _onFilter,
              onApplyOnBehalf: _applyOnBehalf,
            ),
            const SizedBox(height: 16),
            _Toolbar(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              onClear: () {
                _searchController.clear();
                setState(() => _query = '');
              },
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                if (c.maxWidth >= 980) {
                  return _WideLayout(
                    filter: _filter,
                    query: _query,
                    selectedId: _selectedId,
                    onSelect: (id) => setState(() => _selectedId = id),
                  );
                }
                return _NarrowLayout(
                  filter: _filter,
                  query: _query,
                  selectedId: _selectedId,
                  onSelect: (id) => setState(() => _selectedId = id),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _onFilter(ApplicationQueueFilter f) {
    setState(() => _filter = f);
  }

  Future<void> _applyOnBehalf() async {
    final result = await showDialog<_ApplyOnBehalfResult>(
      context: context,
      builder: (_) => const _ApplyOnBehalfDialog(),
    );
    if (result == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await AdminCloudFunctions.instance.moderatorApplyForApplicant(
        applicantUid: result.applicantUid,
        scholarshipId: result.scholarshipId,
      );
      final created = res['created'] == true;
      final appId = (res['applicationId'] ?? '').toString();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            created
                ? 'Application $appId created on behalf of applicant.'
                : 'Existing application $appId updated.',
          ),
          backgroundColor: ModeratorPalette.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Apply on behalf failed: $e'),
          backgroundColor: ModeratorPalette.danger,
        ),
      );
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.filter,
    required this.onFilter,
    required this.onApplyOnBehalf,
  });

  final ApplicationQueueFilter filter;
  final ValueChanged<ApplicationQueueFilter> onFilter;
  final VoidCallback onApplyOnBehalf;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: ModeratorPalette.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.fact_check_rounded,
                  color: ModeratorPalette.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Application review queue',
                      style: TextStyle(
                        color: ModeratorPalette.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Verify documents per application, leave moderation '
                      'notes, and escalate issues to an admin.',
                      style:
                          TextStyle(color: ModeratorPalette.body, fontSize: 13),
                    ),
                  ],
                ),
              ),
              StreamBuilder<List<ApplicationModerationRow>>(
                stream: ApplicationModerationService.instance
                    .watch(filter: ApplicationQueueFilter.escalated),
                builder: (context, snapshot) {
                  final count = snapshot.data?.length ?? 0;
                  if (count == 0) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: ModeratorPalette.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.priority_high_rounded,
                          size: 16,
                          color: ModeratorPalette.danger,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$count escalated',
                          style: const TextStyle(
                            color: ModeratorPalette.danger,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onApplyOnBehalf,
                icon: const Icon(Icons.assignment_turned_in_rounded, size: 18),
                label: const Text('Apply on behalf'),
                style: TextButton.styleFrom(
                  foregroundColor: ModeratorPalette.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: ModeratorPalette.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ApplicationQueueFilter.values
                .map(
                  (f) => ChoiceChip(
                    label: Text(f.label),
                    selected: f == filter,
                    onSelected: (_) => onFilter(f),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.search_rounded, color: ModeratorPalette.body),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              decoration: const InputDecoration(
                hintText: 'Search by scholarship, university, or user…',
                border: InputBorder.none,
                isCollapsed: true,
                contentPadding: EdgeInsets.symmetric(vertical: 14),
              ),
              style: const TextStyle(
                color: ModeratorPalette.heading,
                fontSize: 14,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded, size: 18),
              color: ModeratorPalette.body,
              tooltip: 'Clear search',
            ),
        ],
      ),
    );
  }
}

class _WideLayout extends StatelessWidget {
  const _WideLayout({
    required this.filter,
    required this.query,
    required this.selectedId,
    required this.onSelect,
  });

  final ApplicationQueueFilter filter;
  final String query;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          flex: 5,
          child: _Queue(
            filter: filter,
            query: query,
            selectedId: selectedId,
            onSelect: onSelect,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 7,
          child: _DetailHost(
            filter: filter,
            query: query,
            selectedId: selectedId,
          ),
        ),
      ],
    );
  }
}

class _NarrowLayout extends StatelessWidget {
  const _NarrowLayout({
    required this.filter,
    required this.query,
    required this.selectedId,
    required this.onSelect,
  });

  final ApplicationQueueFilter filter;
  final String query;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Queue(
          filter: filter,
          query: query,
          selectedId: selectedId,
          onSelect: onSelect,
        ),
        const SizedBox(height: 16),
        if (selectedId != null)
          _DetailHost(
            filter: filter,
            query: query,
            selectedId: selectedId,
          ),
      ],
    );
  }
}

class _Queue extends StatelessWidget {
  const _Queue({
    required this.filter,
    required this.query,
    required this.selectedId,
    required this.onSelect,
  });

  final ApplicationQueueFilter filter;
  final String query;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ApplicationModerationRow>>(
      stream: ApplicationModerationService.instance
          .watch(filter: filter, query: query),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return _Panel(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Loading queue…',
                  style: TextStyle(color: ModeratorPalette.body),
                ),
              ),
            ),
          );
        }
        final rows = snapshot.data!;
        if (rows.isEmpty) {
          return _Panel(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.inbox_outlined,
                      size: 32,
                      color: ModeratorPalette.body,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No applications match this filter.',
                      style: TextStyle(color: ModeratorPalette.body),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return _Panel(
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rows.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: ModeratorPalette.border),
            itemBuilder: (context, i) {
              final row = rows[i];
              return _QueueRow(
                row: row,
                selected: row.id == selectedId,
                onTap: () => onSelect(row.id),
              );
            },
          ),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.row,
    required this.selected,
    required this.onTap,
  });

  final ApplicationModerationRow row;
  final bool selected;
  final VoidCallback onTap;

  Color _statusColor() {
    switch (row.status) {
      case 'SUBMITTED':
      case 'AWAITING_REVIEW':
        return ModeratorPalette.primary;
      case 'IN_PROGRESS':
        return ModeratorPalette.warning;
      case 'RESULT_DECIDED':
        return ModeratorPalette.success;
    }
    return ModeratorPalette.body;
  }

  @override
  Widget build(BuildContext context) {
    final accent = _statusColor();
    return Material(
      color: selected
          ? ModeratorPalette.primary.withValues(alpha: 0.06)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: ModeratorPalette.primary.withValues(alpha: 0.05),
        highlightColor: ModeratorPalette.primary.withValues(alpha: 0.10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      row.scholarshipTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ModeratorPalette.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (row.escalatedToAdmin) ...<Widget>[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ModeratorPalette.danger.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Escalated',
                        style: TextStyle(
                          color: ModeratorPalette.danger,
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      row.status,
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${row.university} · ${row.country}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ModeratorPalette.body,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: row.totalDocs == 0
                            ? 0
                            : row.verifiedCount / row.totalDocs,
                        minHeight: 6,
                        backgroundColor:
                            ModeratorPalette.primary.withValues(alpha: 0.10),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          row.hasIssues
                              ? ModeratorPalette.warning
                              : ModeratorPalette.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${row.verifiedCount}/${row.totalDocs}',
                    style: const TextStyle(
                      color: ModeratorPalette.body,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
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

class _DetailHost extends StatelessWidget {
  const _DetailHost({
    required this.filter,
    required this.query,
    required this.selectedId,
  });

  final ApplicationQueueFilter filter;
  final String query;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    if (selectedId == null) {
      return _Panel(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.touch_app_outlined,
                  size: 28,
                  color: ModeratorPalette.body,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Select an application from the queue to review documents.',
                  style: TextStyle(color: ModeratorPalette.body),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return StreamBuilder<List<ApplicationModerationRow>>(
      stream: ApplicationModerationService.instance
          .watch(filter: filter, query: query),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? <ApplicationModerationRow>[];
        final row = rows.firstWhere(
          (r) => r.id == selectedId,
          orElse: () => ApplicationModerationRow(
            id: selectedId!,
            userId: '',
            scholarshipId: '',
            scholarshipTitle: '—',
            university: '—',
            country: '—',
            deadline: null,
            status: '',
            progress: 0,
            moderationNote: '',
            escalatedToAdmin: false,
            documents: <ApplicationDocumentReview>[],
            appliedAt: null,
            lastUpdated: null,
          ),
        );
        return _DetailPanel(row: row);
      },
    );
  }
}

class _DetailPanel extends StatefulWidget {
  const _DetailPanel({required this.row});

  final ApplicationModerationRow row;

  @override
  State<_DetailPanel> createState() => _DetailPanelState();
}

class _DetailPanelState extends State<_DetailPanel> {
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(text: widget.row.moderationNote);
  }

  @override
  void didUpdateWidget(covariant _DetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.row.id != widget.row.id ||
        oldWidget.row.moderationNote != widget.row.moderationNote) {
      // Avoid clobbering the user's in-progress edits.
      if (!_noteController.text.startsWith(widget.row.moderationNote)) {
        _noteController.text = widget.row.moderationNote;
      }
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _saveNote() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await ApplicationModerationService.instance.setModerationNote(
        applicationId: widget.row.id,
        note: _noteController.text.trim(),
        moderatorUid: uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Moderation note saved.')),
      );
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save note: $e')),
      );
    }
  }

  Future<void> _escalate() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await ApplicationModerationService.instance.requestAdminReview(
        applicationId: widget.row.id,
        moderatorUid: uid,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escalated to admin.')),
      );
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not escalate: $e')),
      );
    }
  }

  Future<void> _setStatus(
      DocumentType type, DocumentReviewStatus status) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await ApplicationModerationService.instance.setDocumentStatus(
        applicationId: widget.row.id,
        userId: widget.row.userId,
        documentId: type.firestoreId,
        status: status,
        moderatorUid: uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${type.label} marked ${status.label}.')),
      );
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        row.scholarshipTitle,
                        style: const TextStyle(
                          color: ModeratorPalette.heading,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${row.university} · ${row.country}',
                        style: const TextStyle(
                          color: ModeratorPalette.body,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (row.escalatedToAdmin)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: ModeratorPalette.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const <Widget>[
                        Icon(
                          Icons.priority_high_rounded,
                          size: 16,
                          color: ModeratorPalette.danger,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Escalated',
                          style: TextStyle(
                            color: ModeratorPalette.danger,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'User: ${row.userId.isEmpty ? '—' : row.userId}'
              '${row.appliedAt != null ? '   ·   Applied ${_fmt(row.appliedAt!)}' : ''}',
              style: const TextStyle(
                color: ModeratorPalette.body,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            const Text(
              'Documents',
              style: TextStyle(
                color: ModeratorPalette.heading,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            ...DocumentType.values.map(
              (type) => _DocumentRow(
                doc: row.documents.firstWhere(
                  (d) => d.type == type,
                  orElse: () => ApplicationDocumentReview(
                    type: type,
                    status: DocumentReviewStatus.pending,
                    note: '',
                  ),
                ),
                onSetStatus: (s) => _setStatus(type, s),
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            const Text(
              'Moderation note',
              style: TextStyle(
                color: ModeratorPalette.heading,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: 'Internal note visible to moderators and admins. '
                    'Describe any issues, requests, or context.',
                hintStyle: const TextStyle(
                  color: ModeratorPalette.body,
                  fontSize: 13,
                ),
                filled: true,
                fillColor: ModeratorPalette.background,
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
                  borderSide: const BorderSide(
                    color: ModeratorPalette.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: _saveNote,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save note'),
                  style: FilledButton.styleFrom(
                    backgroundColor: ModeratorPalette.primary,
                  ),
                ),
                FilledButton.icon(
                  onPressed: _escalate,
                  icon: const Icon(Icons.forward_to_inbox_outlined, size: 18),
                  label: const Text('Escalate to admin'),
                  style: FilledButton.styleFrom(
                    backgroundColor: ModeratorPalette.danger,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(DateTime d) {
    final dt = d.toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow({required this.doc, required this.onSetStatus});

  final ApplicationDocumentReview doc;
  final ValueChanged<DocumentReviewStatus> onSetStatus;

  Color _color() {
    switch (doc.status) {
      case DocumentReviewStatus.verified:
        return ModeratorPalette.success;
      case DocumentReviewStatus.flagged:
        return ModeratorPalette.warning;
      case DocumentReviewStatus.rejected:
        return ModeratorPalette.danger;
      case DocumentReviewStatus.pending:
        return ModeratorPalette.body;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: ModeratorPalette.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ModeratorPalette.border),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(doc.type.icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    doc.type.label,
                    style: const TextStyle(
                      color: ModeratorPalette.heading,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  if (doc.note.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      doc.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ModeratorPalette.body,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                doc.status.label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 4),
            PopupMenuButton<DocumentReviewStatus>(
              tooltip: 'Set status',
              icon: const Icon(
                Icons.more_vert_rounded,
                color: ModeratorPalette.body,
                size: 20,
              ),
              onSelected: onSetStatus,
              itemBuilder: (context) =>
                  const <PopupMenuEntry<DocumentReviewStatus>>[
                PopupMenuItem(
                  value: DocumentReviewStatus.verified,
                  child: Text('Mark verified'),
                ),
                PopupMenuItem(
                  value: DocumentReviewStatus.flagged,
                  child: Text('Flag for follow-up'),
                ),
                PopupMenuItem(
                  value: DocumentReviewStatus.pending,
                  child: Text('Reset to pending'),
                ),
                PopupMenuItem(
                  value: DocumentReviewStatus.rejected,
                  child: Text('Reject document'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Apply-on-behalf dialog (moderator privileged submission)
// ---------------------------------------------------------------------------

class _ApplyOnBehalfResult {
  const _ApplyOnBehalfResult({
    required this.applicantUid,
    required this.scholarshipId,
  });
  final String applicantUid;
  final String scholarshipId;
}

class _ApplyOnBehalfDialog extends StatefulWidget {
  const _ApplyOnBehalfDialog();

  @override
  State<_ApplyOnBehalfDialog> createState() => _ApplyOnBehalfDialogState();
}

class _ApplyOnBehalfDialogState extends State<_ApplyOnBehalfDialog> {
  final _applicantCtrl = TextEditingController();
  final _scholarshipCtrl = TextEditingController();
  String? _selectedScholarshipId;
  List<_ScholarshipChoice> _scholarships = const [];
  bool _loadingScholarships = true;
  String? _scholarshipError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadScholarships();
  }

  @override
  void dispose() {
    _applicantCtrl.dispose();
    _scholarshipCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadScholarships() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('scholarships')
          .orderBy('title')
          .limit(150)
          .get();
      final items = snap.docs.map((d) {
        final data = d.data();
        final title = (data['title'] ?? data['name'] ?? d.id).toString();
        final country = (data['country'] ?? data['region'] ?? '').toString();
        return _ScholarshipChoice(
          id: d.id,
          title: title,
          subtitle: country.isEmpty ? null : country,
        );
      }).toList(growable: false);
      if (!mounted) return;
      setState(() {
        _scholarships = items;
        _loadingScholarships = false;
        _scholarshipError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingScholarships = false;
        _scholarshipError = 'Could not load scholarships: $e';
      });
    }
  }

  void _submit() {
    final uid = _applicantCtrl.text.trim();
    final sid = _selectedScholarshipId ?? _scholarshipCtrl.text.trim();
    if (uid.isEmpty || sid.isEmpty) return;
    setState(() => _submitting = true);
    Navigator.of(context).pop(
      _ApplyOnBehalfResult(applicantUid: uid, scholarshipId: sid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _scholarships
        .where((s) =>
            _scholarshipCtrl.text.isEmpty ||
            s.title.toLowerCase().contains(_scholarshipCtrl.text.toLowerCase()))
        .toList(growable: false);
    return AlertDialog(
      title: const Text('Apply on behalf of applicant'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Submit a scholarship application for a user. '
              'The applicant UID and a scholarship must both be provided.',
              style: TextStyle(color: ModeratorPalette.body, fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _applicantCtrl,
              decoration: const InputDecoration(
                labelText: 'Applicant UID',
                hintText: 'paste user uid from Firestore',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 16),
            if (_loadingScholarships)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Loading scholarships…'),
                  ],
                ),
              )
            else if (_scholarshipError != null)
              Text(
                _scholarshipError!,
                style: const TextStyle(
                  color: ModeratorPalette.danger,
                  fontSize: 12,
                ),
              )
            else ...<Widget>[
              TextField(
                controller: _scholarshipCtrl,
                decoration: InputDecoration(
                  labelText: 'Search scholarships',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: _scholarshipCtrl.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () => setState(() {
                            _scholarshipCtrl.clear();
                          }),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 220,
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No scholarships match.',
                          style: TextStyle(
                            color: ModeratorPalette.body,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final s = filtered[i];
                          final selected = s.id == _selectedScholarshipId;
                          return ListTile(
                            dense: true,
                            title: Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle:
                                s.subtitle == null ? null : Text(s.subtitle!),
                            trailing: selected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: ModeratorPalette.success,
                                  )
                                : null,
                            selected: selected,
                            onTap: () => setState(() {
                              _selectedScholarshipId = s.id;
                              _scholarshipCtrl.text = s.title;
                            }),
                          );
                        },
                      ),
              ),
            ],
            if (_selectedScholarshipId != null) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.check_circle,
                    color: ModeratorPalette.success,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Selected: $_selectedScholarshipId',
                      style: const TextStyle(
                        color: ModeratorPalette.heading,
                        fontSize: 12,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Submit application'),
        ),
      ],
    );
  }
}

class _ScholarshipChoice {
  const _ScholarshipChoice({
    required this.id,
    required this.title,
    this.subtitle,
  });
  final String id;
  final String title;
  final String? subtitle;
}
