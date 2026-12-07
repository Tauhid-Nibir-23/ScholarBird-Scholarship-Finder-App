/// Moderator Support Tickets page. Lets moderators triage user-
/// submitted support tickets, change status, and leave internal
/// notes. Tickets are read-only on the user side, so this is the
/// primary workspace for support.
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

const _supportStatuses = <String>['open', 'inProgress', 'resolved', 'closed'];

class ModeratorSupportTicketsPage extends StatefulWidget {
  const ModeratorSupportTicketsPage({super.key});

  @override
  State<ModeratorSupportTicketsPage> createState() =>
      _ModeratorSupportTicketsPageState();
}

class _ModeratorSupportTicketsPageState
    extends State<ModeratorSupportTicketsPage> {
  String? _statusFilter;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: AdminSection(
            title: 'Support tickets',
            subtitle:
                'User-submitted help requests. Change status and leave notes '
                'as you work through them.',
            action: _buildFilterChips(),
            child: _buildTable(),
          ),
        ),
      );

  Widget _buildFilterChips() => Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: _statusFilter == null,
            onSelected: (_) => setState(() => _statusFilter = null),
          ),
          for (final s in _supportStatuses)
            ChoiceChip(
              label: Text(s),
              selected: _statusFilter == s,
              onSelected: (_) => setState(() => _statusFilter = s),
            ),
        ],
      );

  Widget _buildTable() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ModeratorService.instance.watchSupportTickets(
          statusFilter: _statusFilter,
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
              icon: Icons.support_outlined,
              title: 'No support tickets',
              message: 'Tickets filed from the help screen will appear here.',
            );
          }
          final rows = docs.map(_TicketRow.new).toList();
          return AdminDataTable<_TicketRow>(
            columns: const [
              AdminTableColumn(label: 'Subject'),
              AdminTableColumn(label: 'User'),
              AdminTableColumn(label: 'Status'),
              AdminTableColumn(label: 'Updated'),
              AdminTableColumn(label: 'Actions'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.subject, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.userName)),
              DataCell(_statusBadge(r.status)),
              DataCell(Text(r.updatedAtLabel)),
              DataCell(_actions(context, r)),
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
                  Text(r.subject,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ModeratorPalette.heading)),
                  const SizedBox(height: 4),
                  Text('${r.userName} · ${r.updatedAtLabel}',
                      style: const TextStyle(color: ModeratorPalette.body)),
                  const SizedBox(height: 10),
                  Row(children: [
                    _statusBadge(r.status),
                    const Spacer(),
                    _actions(context, r),
                  ]),
                ],
              ),
            ),
          );
        },
      );

  Widget _statusBadge(String status) {
    final color = switch (status) {
      'open' => ModeratorPalette.warning,
      'inProgress' => ModeratorPalette.primary,
      'resolved' => ModeratorPalette.success,
      'closed' => ModeratorPalette.body,
      _ => ModeratorPalette.body,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, _TicketRow r) => TextButton.icon(
        onPressed: () => _editTicket(context, r),
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: const Text('Update'),
        style: TextButton.styleFrom(foregroundColor: ModeratorPalette.primary),
      );

  Future<void> _editTicket(BuildContext context, _TicketRow r) async {
    final status = await showDialog<String>(
      context: context,
      builder: (ctx) =>
          _UpdateTicketDialog(initialStatus: r.status, initialNotes: r.notes),
    );
    if (status == null) {
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
    try {
      await ModeratorService.instance.updateSupportTicket(
        ticketId: r.id,
        status: status,
        notes: r.notes,
        moderatorUid: uid,
      );
      if (!context.mounted) {
        return;
      }
      AdminDialogs.success(context, 'Ticket updated.');
    } on Exception catch (e) {
      if (!context.mounted) {
        return;
      }
      AdminDialogs.error(context, 'Could not update: $e');
    }
  }
}

class _TicketRow {
  _TicketRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  String get id => doc.id;
  Map<String, dynamic> get data => doc.data();
  String get subject => data['subject']?.toString() ?? '—';
  String get userName =>
      data['userName']?.toString() ?? data['userId']?.toString() ?? '—';
  String get status => data['status']?.toString() ?? 'open';
  String get notes => data['lastModeratorNotes']?.toString() ?? '';
  String get updatedAtLabel => adminFormatDate(data['updatedAt']);
}

class _UpdateTicketDialog extends StatefulWidget {
  const _UpdateTicketDialog({
    required this.initialStatus,
    required this.initialNotes,
  });
  final String initialStatus;
  final String initialNotes;

  @override
  State<_UpdateTicketDialog> createState() => _UpdateTicketDialogState();
}

class _UpdateTicketDialogState extends State<_UpdateTicketDialog> {
  late String _status;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _notes = TextEditingController(text: widget.initialNotes);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Update ticket'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                for (final s in _supportStatuses)
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: (v) => setState(() => _status = v ?? _status),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Internal notes'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_status),
            child: const Text('Save'),
          ),
        ],
      );
}
