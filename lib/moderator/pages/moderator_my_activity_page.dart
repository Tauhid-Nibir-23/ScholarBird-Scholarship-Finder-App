/// Moderator My Activity page. Streams every action the current
/// moderator has taken, sourced from the `activity_logs`
/// collection.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../admin/widgets/admin_data_table.dart';
import '../../admin/widgets/admin_empty_state.dart';
import '../../admin/widgets/admin_section.dart';
import '../../services/moderator/moderator_service.dart';
import '../moderator_palette.dart';

class ModeratorMyActivityPage extends StatelessWidget {
  const ModeratorMyActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const _NotSignedIn();
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: AdminSection(
          title: 'My activity',
          subtitle: 'A live audit trail of every action you have taken as a '
              'moderator.',
          child: _ActivityTable(uid: uid),
        ),
      ),
    );
  }
}

class _ActivityTable extends StatelessWidget {
  const _ActivityTable({required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ModeratorService.instance.watchActivityLogsFor(uid: uid),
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
              icon: Icons.history_toggle_off_outlined,
              title: 'No activity yet',
              message:
                  'Once you start moderating reports, every action will be logged here.',
            );
          }
          final rows = docs.map(_ActivityRow.new).toList();
          return AdminDataTable<_ActivityRow>(
            columns: const [
              AdminTableColumn(label: 'When'),
              AdminTableColumn(label: 'Action'),
              AdminTableColumn(label: 'Report'),
              AdminTableColumn(label: 'Status'),
              AdminTableColumn(label: 'Notes'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.when)),
              DataCell(Text(r.action)),
              DataCell(Text(r.reportId, overflow: TextOverflow.ellipsis)),
              DataCell(_badge(r.status)),
              DataCell(Text(r.notes, overflow: TextOverflow.ellipsis)),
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
                  Row(
                    children: [
                      Text(r.action,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: ModeratorPalette.heading)),
                      const SizedBox(width: 8),
                      _badge(r.status),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(r.when,
                      style: const TextStyle(
                          color: ModeratorPalette.body, fontSize: 12)),
                  if (r.notes.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(r.notes,
                        style: const TextStyle(color: ModeratorPalette.body)),
                  ],
                ],
              ),
            ),
          );
        },
      );

  Widget _badge(String? status) {
    final color = switch (status) {
      'open' => ModeratorPalette.primary,
      'inReview' => ModeratorPalette.warning,
      'awaitingAdmin' => ModeratorPalette.danger,
      'resolved' => ModeratorPalette.success,
      'dismissed' => ModeratorPalette.body,
      _ => ModeratorPalette.body,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status ?? '—',
        style:
            TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

class _ActivityRow {
  _ActivityRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  Map<String, dynamic> get data => doc.data();
  String get when {
    final ts = data['createdAt'];
    if (ts is DateTime) {
      return '${ts.day.toString().padLeft(2, '0')}/'
          '${ts.month.toString().padLeft(2, '0')}/'
          '${ts.year} ${ts.hour.toString().padLeft(2, '0')}:'
          '${ts.minute.toString().padLeft(2, '0')}';
    }
    return adminFormatDate(ts);
  }

  String get action => data['action']?.toString() ?? '—';
  String get reportId => data['reportId']?.toString() ?? '—';
  String? get status {
    final v = data['afterStatus'] ?? data['status'];
    return v?.toString();
  }

  String get notes => data['notes']?.toString() ?? '';
}

class _NotSignedIn extends StatelessWidget {
  const _NotSignedIn();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('You must be signed in to view your activity.'),
        ),
      );
}
