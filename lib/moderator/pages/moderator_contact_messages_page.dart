/// Moderator Contact Messages page. Triages the inbox of messages
/// users submit through the "Contact us" surface and lets
/// moderators mark them handled.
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

const _contactStatuses = <String>['new', 'read', 'replied', 'archived'];

class ModeratorContactMessagesPage extends StatefulWidget {
  const ModeratorContactMessagesPage({super.key});

  @override
  State<ModeratorContactMessagesPage> createState() =>
      _ModeratorContactMessagesPageState();
}

class _ModeratorContactMessagesPageState
    extends State<ModeratorContactMessagesPage> {
  String? _statusFilter;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: AdminSection(
            title: 'Contact messages',
            subtitle:
                'User messages submitted via the Contact screen. Mark them '
                'read once you have actioned them.',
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
          for (final s in _contactStatuses)
            ChoiceChip(
              label: Text(s),
              selected: _statusFilter == s,
              onSelected: (_) => setState(() => _statusFilter = s),
            ),
        ],
      );

  Widget _buildTable() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ModeratorService.instance.watchContactMessages(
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
              icon: Icons.mail_outline,
              title: 'No messages',
              message: 'Contact-form submissions will appear here.',
            );
          }
          final rows = docs.map(_MessageRow.new).toList();
          return AdminDataTable<_MessageRow>(
            columns: const [
              AdminTableColumn(label: 'Subject'),
              AdminTableColumn(label: 'Sender'),
              AdminTableColumn(label: 'Status'),
              AdminTableColumn(label: 'Sent'),
              AdminTableColumn(label: 'Actions'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.subject, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.senderName)),
              DataCell(_statusBadge(r.status)),
              DataCell(Text(r.sentLabel)),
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
                  Text('${r.senderName} · ${r.sentLabel}',
                      style: const TextStyle(color: ModeratorPalette.body)),
                  if (r.body.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(r.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: ModeratorPalette.body)),
                  ],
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
      'new' => ModeratorPalette.warning,
      'read' => ModeratorPalette.primary,
      'replied' => ModeratorPalette.success,
      'archived' => ModeratorPalette.body,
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

  Widget _actions(BuildContext context, _MessageRow r) => TextButton.icon(
        onPressed: () => _markRead(context, r),
        icon: const Icon(Icons.mark_email_read_outlined, size: 16),
        label: const Text('Mark read'),
        style: TextButton.styleFrom(foregroundColor: ModeratorPalette.primary),
      );

  Future<void> _markRead(BuildContext context, _MessageRow r) async {
    if (r.status == 'read' || r.status == 'archived') {
      AdminDialogs.success(context, 'Already actioned.');
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
    try {
      await ModeratorService.instance.updateContactMessage(
        messageId: r.id,
        status: 'read',
        notes: null,
        moderatorUid: uid,
      );
      if (!context.mounted) {
        return;
      }
      AdminDialogs.success(context, 'Marked as read.');
    } on Exception catch (e) {
      if (!context.mounted) {
        return;
      }
      AdminDialogs.error(context, 'Could not update: $e');
    }
  }
}

class _MessageRow {
  _MessageRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  String get id => doc.id;
  Map<String, dynamic> get data => doc.data();
  String get subject => data['subject']?.toString() ?? '—';
  String get senderName =>
      data['name']?.toString() ?? data['email']?.toString() ?? '—';
  String get status => data['status']?.toString() ?? 'new';
  String get body =>
      data['body']?.toString() ?? data['message']?.toString() ?? '';
  String get sentLabel => adminFormatDate(data['createdAt']);
}
