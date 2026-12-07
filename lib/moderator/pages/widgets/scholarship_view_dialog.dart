// Read-only "View Details" dialog used by the moderator scholarship
// moderation page. Shows every catalogue field, the moderation
// metadata, and a lightweight activity log of recent actions taken
// on this scholarship (read from `activity_logs`).
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../moderator_palette.dart';
import '../../services/scholarship_moderation_service.dart';

class ScholarshipViewDialog extends StatelessWidget {
  const ScholarshipViewDialog({super.key, required this.scholarshipId});

  final String scholarshipId;

  static Future<void> show(
    BuildContext context, {
    required String scholarshipId,
  }) =>
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
            child: ScholarshipViewDialog(scholarshipId: scholarshipId),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future:
          ScholarshipModerationService.instance.fetchDoc(scholarshipId),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 320,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Could not load scholarship',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text('${snapshot.error}',
                    style: const TextStyle(color: ModeratorPalette.body)),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          );
        }
        final data = snapshot.data!.data() ?? const <String, dynamic>{};
        return _Body(data: data, scholarshipId: scholarshipId);
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.data, required this.scholarshipId});
  final Map<String, dynamic> data;
  final String scholarshipId;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    (data['title'] as String?) ?? 'Untitled scholarship',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: ModeratorPalette.heading,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _section(context, 'Catalogue fields'),
                  _kv(context, 'Country', _str(data['country'])),
                  _kv(context, 'Provider', _str(data['provider'])),
                  _kv(context, 'Level', _str(data['level'])),
                  _kv(context, 'Field of study', _str(data['field'])),
                  _kv(context, 'Funding', _str(data['funding'])),
                  _kv(context, 'Amount', _str(data['amount'])),
                  _kv(context, 'Deadline', _str(data['deadline'])),
                  _kv(context, 'Minimum CGPA', _str(data['minCgpa'])),
                  _kv(context, 'Official link',
                      _str(data['sourceUrl'] ?? data['link'])),
                  _kv(context, 'IELTS required',
                      (data['ieltsRequired'] == true) ? 'Yes' : 'No'),
                  _kv(context, 'Research required',
                      (data['researchRequired'] == true) ? 'Yes' : 'No'),
                  if ((data['description'] as String?)?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 8),
                    Text(
                      (data['description'] as String?) ?? '',
                      style: const TextStyle(
                        color: ModeratorPalette.heading,
                        height: 1.45,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _section(context, 'Moderation state'),
                  _kv(context, 'Hidden',
                      (data['isHidden'] == true) ? 'Yes' : 'No'),
                  _kv(context, 'Flagged',
                      (data['isFlagged'] == true) ? 'Yes' : 'No'),
                  _kv(context, 'Admin verified',
                      (data['adminVerified'] == true) ? 'Yes' : 'No'),
                  _kv(context, 'Hidden at',
                      _dateText(data['hiddenAt'])),
                  _kv(context, 'Hidden by', _str(data['hiddenBy'])),
                  _kv(context, 'Escalated at',
                      _dateText(data['adminVerificationRequestedAt'])),
                  _kv(context, 'Escalated by',
                      _str(data['adminVerificationRequestedBy'])),
                  _kv(context, 'Last updated', _dateText(data['updatedAt'])),
                  if ((data['moderationNote'] as String?)?.isNotEmpty ??
                      false) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            ModeratorPalette.warning.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: ModeratorPalette.warning
                              .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.sticky_note_2_outlined,
                              size: 16, color: ModeratorPalette.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              (data['moderationNote'] as String?) ?? '',
                              style: const TextStyle(
                                color: ModeratorPalette.heading,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  _section(context, 'Recent activity'),
                  _ActivityLog(scholarshipId: scholarshipId),
                ],
              ),
            ),
          ),
        ],
      );

  static Widget _section(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          style: const TextStyle(
            color: ModeratorPalette.primary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      );

  static Widget _kv(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 150,
              child: Text(
                k,
                style: const TextStyle(
                  color: ModeratorPalette.body,
                  fontSize: 12,
                ),
              ),
            ),
            Expanded(
              child: Text(
                v.isEmpty ? '—' : v,
                style: const TextStyle(
                  color: ModeratorPalette.heading,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  static String _str(dynamic v) {
    if (v == null) return '';
    final s = v.toString().trim();
    return s.isEmpty ? '—' : s;
  }

  static String _dateText(dynamic value) {
    final date = value is Timestamp
        ? value.toDate()
        : value is DateTime
            ? value
            : null;
    if (date == null) return '—';
    return DateFormat.yMMMd().add_jm().format(date);
  }
}

class _ActivityLog extends StatelessWidget {
  const _ActivityLog({required this.scholarshipId});
  final String scholarshipId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream:
          ScholarshipModerationService.instance.watchActivityLog(
        scholarshipId: scholarshipId,
      ),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(minHeight: 2),
          );
        }
        final entries = snapshot.data!;
        if (entries.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'No moderator activity recorded for this scholarship yet.',
              style: TextStyle(
                color: ModeratorPalette.body,
                fontSize: 12,
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: entries
              .map((e) => Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ModeratorPalette.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ModeratorPalette.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.history_rounded,
                            size: 14, color: ModeratorPalette.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (e['action'] ?? e['type'] ?? 'action')
                                    .toString(),
                                style: const TextStyle(
                                  color: ModeratorPalette.heading,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              if ((e['note'] ?? e['reason']) != null)
                                Text(
                                  (e['note'] ?? e['reason']).toString(),
                                  style: const TextStyle(
                                    color: ModeratorPalette.body,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _dateLabel(e['createdAt']),
                          style: const TextStyle(
                            color: ModeratorPalette.body,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ))
              .toList(),
        );
      },
    );
  }

  static String _dateLabel(dynamic value) {
    final date = value is Timestamp
        ? value.toDate()
        : value is DateTime
            ? value
            : null;
    if (date == null) return '';
    return DateFormat.yMMMd().add_jm().format(date);
  }
}