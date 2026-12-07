/// Detail dialog for a single [ContentReport]. Streams live updates
/// from Firestore, lets the moderator resolve/dismiss/refer the
/// report, and surfaces the report's reason + reporter notes.
library;

import 'package:flutter/material.dart';

import '../../../admin/widgets/admin_dialogs.dart';
import '../../../models/moderation/content_report.dart';
import '../../../models/moderation/report_priority.dart';
import '../../../models/moderation/report_resolution.dart';
import '../../../models/moderation/report_status.dart';
import '../../../services/moderator/moderation_action_runner.dart';
import '../../../services/moderator/reports_service.dart';
import '../../moderator_palette.dart';

class ModeratorReportDetailDialog extends StatefulWidget {
  const ModeratorReportDetailDialog({required this.reportId, super.key});

  final String reportId;

  @override
  State<ModeratorReportDetailDialog> createState() =>
      _ModeratorReportDetailDialogState();
}

class _ModeratorReportDetailDialogState
    extends State<ModeratorReportDetailDialog> {
  final _notesController = TextEditingController();
  ReportPriority? _priority;
  bool _busy = false;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit(ContentReport report, ModerationAction action) async {
    setState(() => _busy = true);
    try {
      ModerationActionRunner.validate(report: report, action: action);
      await ReportsService.instance.applyAction(
        reportId: report.id,
        action: action,
      );
      if (!mounted) {
        return;
      }
      AdminDialogs.success(context, 'The report has been updated.');
      Navigator.of(context).pop();
    } on ModerationValidationError catch (e) {
      if (!mounted) {
        return;
      }
      AdminDialogs.error(context, 'Validation failed: $e');
    } on Exception catch (e) {
      if (!mounted) {
        return;
      }
      AdminDialogs.error(context, 'Could not apply action: $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _referToAdmin(ContentReport report) async {
    setState(() => _busy = true);
    try {
      await ReportsService.instance.referToAdmin(
        reportId: report.id,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
    } on Exception catch (e) {
      if (!mounted) {
        return;
      }
      AdminDialogs.error(context, 'Referral failed: $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: StreamBuilder<ContentReport?>(
            stream: ReportsService.instance.watchSingle(widget.reportId),
            builder: (context, snapshot) {
              final report = snapshot.data;
              if (report == null) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${report.contentType.label} • ${report.reason.label}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: ModeratorPalette.heading,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Status: ${report.status.label} • '
                      'Priority: ${report.priority.label}',
                      style: const TextStyle(color: ModeratorPalette.body),
                    ),
                    const SizedBox(height: 14),
                    Text(report.description),
                    const SizedBox(height: 18),
                    DropdownButtonFormField<ReportPriority>(
                      initialValue: _priority ?? report.priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: [
                        for (final p in ReportPriority.values)
                          DropdownMenuItem(value: p, child: Text(p.label)),
                      ],
                      onChanged: (v) => setState(() => _priority = v),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _notesController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Moderator notes',
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _submit(
                                    report,
                                    ModerationAction(
                                      targetStatus: ReportStatus.resolved,
                                      resolution:
                                          ReportResolution.contentHidden,
                                      priority: _priority,
                                      notes:
                                          _notesController.text.trim().isEmpty
                                              ? null
                                              : _notesController.text.trim(),
                                    ),
                                  ),
                          icon: const Icon(Icons.visibility_off_outlined),
                          label: const Text('Hide content & resolve'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _busy
                              ? null
                              : () => _submit(
                                    report,
                                    ModerationActionRunner.dismiss(
                                      notes:
                                          _notesController.text.trim().isEmpty
                                              ? null
                                              : _notesController.text.trim(),
                                    ),
                                  ),
                          icon: const Icon(Icons.close),
                          label: const Text('Dismiss'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _referToAdmin(report),
                          icon: const Icon(Icons.forward_to_inbox_outlined),
                          label: const Text('Refer to admin'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed:
                            _busy ? null : () => Navigator.of(context).pop(),
                        child: const Text('Close'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
}
