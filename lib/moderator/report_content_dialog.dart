/// User-facing dialog for filing a moderation report. Invoked from
/// scholarship / mentor / community / etc. surfaces. Writes go
/// through `ReportsService.submitUserReport` which is rules-
/// validated on the server.
library;

import 'package:flutter/material.dart';

import '../models/moderation/report_content_type.dart';
import '../models/moderation/report_priority.dart';
import '../models/moderation/report_reason.dart';
import '../services/moderator/reports_service.dart';
import 'moderator_palette.dart';

/// Shows the report dialog. Returns the created report's ID, or
/// `null` if the user cancelled.
Future<String?> showReportContentDialog(
  BuildContext context, {
  required ReportContentType contentType,
  String? contentId,
  String? contentTitle,
}) =>
    showDialog<String>(
      context: context,
      builder: (ctx) => ReportContentDialog(
        contentType: contentType,
        contentId: contentId,
        contentTitle: contentTitle,
      ),
    );

class ReportContentDialog extends StatefulWidget {
  const ReportContentDialog({
    required this.contentType,
    super.key,
    this.contentId,
    this.contentTitle,
  });

  final ReportContentType contentType;
  final String? contentId;
  final String? contentTitle;

  @override
  State<ReportContentDialog> createState() => _ReportContentDialogState();
}

class _ReportContentDialogState extends State<ReportContentDialog> {
  ReportReason _reason = ReportReason.spam;
  ReportPriority _priority = ReportPriority.medium;
  final _description = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final desc = _description.text.trim();
    if (desc.length < 10) {
      setState(() => _error = 'Please describe the issue (at least 10 chars).');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final id = await ReportsService.instance.submitUserReport(
        contentType: widget.contentType,
        contentId: widget.contentId,
        reason: _reason,
        description: desc,
        priority: _priority,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(id);
    } on Exception catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _error = 'Could not file report: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Report content'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.contentTitle != null) ...[
                  Text(
                    widget.contentTitle!,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: ModeratorPalette.heading,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                DropdownButtonFormField<ReportReason>(
                  initialValue: _reason,
                  decoration: const InputDecoration(labelText: 'Reason'),
                  items: [
                    for (final r in ReportReason.values)
                      DropdownMenuItem(value: r, child: Text(r.label)),
                  ],
                  onChanged: (v) => setState(() => _reason = v ?? _reason),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ReportPriority>(
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: [
                    for (final p in ReportPriority.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: (v) => setState(() => _priority = v ?? _priority),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'What happened?',
                    hintText:
                        'Briefly describe the issue so moderators can act on it.',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(color: ModeratorPalette.danger),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? 'Submitting…' : 'File report'),
          ),
        ],
      );
}
