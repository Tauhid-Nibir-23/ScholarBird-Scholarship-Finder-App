/// Moderator Reference Points page. Lets moderators flag and hide
/// reference points surfaced to users (universities, embassies, test
/// centres).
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

class ModeratorReferencePointsPage extends StatefulWidget {
  const ModeratorReferencePointsPage({super.key});

  @override
  State<ModeratorReferencePointsPage> createState() =>
      _ModeratorReferencePointsPageState();
}

class _ModeratorReferencePointsPageState
    extends State<ModeratorReferencePointsPage> {
  bool _showHidden = true;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: AdminSection(
            title: 'Reference points',
            subtitle:
                'Universities, embassies and other contact points shown in '
                'the app. Moderators can hide a point when it is no longer '
                'accurate or has been reported.',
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
            child: _buildTable(),
          ),
        ),
      );

  Widget _buildTable() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ModeratorService.instance.watchReferencePoints(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final docs = snapshot.data!.docs.where((d) {
            if (_showHidden) {
              return true;
            }
            return d.data()['isHidden'] != true;
          }).toList();
          if (docs.isEmpty) {
            return const AdminEmptyState(
              icon: Icons.place_outlined,
              title: 'No reference points to review',
              message: 'Hidden entries will surface here.',
            );
          }
          final rows = docs.map(_ReferenceRow.new).toList();
          return AdminDataTable<_ReferenceRow>(
            columns: const [
              AdminTableColumn(label: 'Name'),
              AdminTableColumn(label: 'Type'),
              AdminTableColumn(label: 'Country'),
              AdminTableColumn(label: 'Status'),
              AdminTableColumn(label: 'Actions'),
            ],
            rows: rows,
            rowBuilder: (r) => [
              DataCell(Text(r.name, overflow: TextOverflow.ellipsis)),
              DataCell(Text(r.type)),
              DataCell(Text(r.country)),
              DataCell(_badge(r.isHidden)),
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
                  Text(r.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ModeratorPalette.heading)),
                  const SizedBox(height: 4),
                  Text('${r.type} · ${r.country}',
                      style: const TextStyle(color: ModeratorPalette.body)),
                  const SizedBox(height: 10),
                  Row(children: [
                    _badge(r.isHidden),
                    const Spacer(),
                    _actions(context, r),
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

  Widget _actions(BuildContext context, _ReferenceRow r) => TextButton.icon(
        onPressed: () => _toggle(context, r),
        icon: Icon(r.isHidden ? Icons.visibility : Icons.visibility_off,
            size: 16),
        label: Text(r.isHidden ? 'Restore' : 'Hide'),
        style: TextButton.styleFrom(
          foregroundColor:
              r.isHidden ? ModeratorPalette.success : ModeratorPalette.danger,
        ),
      );

  Future<void> _toggle(BuildContext context, _ReferenceRow r) async {
    final confirmed = await AdminDialogs.confirm(
      context: context,
      title: r.isHidden ? 'Restore reference point?' : 'Hide reference point?',
      message:
          'It will ${r.isHidden ? 'reappear' : 'be hidden'} in the public list.',
    );
    if (confirmed != true) {
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
    try {
      await ModeratorService.instance.setReferencePointHidden(
        referenceId: r.id,
        hidden: !r.isHidden,
        moderatorUid: uid,
      );
      if (!context.mounted) {
        return;
      }
      AdminDialogs.success(
        context,
        r.isHidden ? 'Reference restored.' : 'Reference hidden.',
      );
    } on Exception catch (e) {
      if (!context.mounted) {
        return;
      }
      AdminDialogs.error(context, 'Could not update: $e');
    }
  }
}

class _ReferenceRow {
  _ReferenceRow(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  String get id => doc.id;
  Map<String, dynamic> get data => doc.data();
  String get name => data['name']?.toString() ?? '—';
  String get type => data['type']?.toString() ?? '—';
  String get country => data['country']?.toString() ?? '—';
  bool get isHidden => data['isHidden'] == true;
}
