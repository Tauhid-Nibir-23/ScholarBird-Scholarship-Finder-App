/// Moderator reports queue page — list of all `content_reports` with
/// filters, detail dialog, and action runner. Reads through
/// `ReportsService`.
library;

import 'package:flutter/material.dart';

import '../../admin/widgets/admin_empty_state.dart';
import '../../admin/widgets/admin_section.dart';
import '../../models/moderation/content_report.dart';
import '../../models/moderation/report_status.dart';
import '../../services/moderator/reports_service.dart';
import 'widgets/moderator_report_detail_dialog.dart';
import 'widgets/moderator_report_row.dart';

class ModeratorReportsPage extends StatefulWidget {
  const ModeratorReportsPage({super.key});

  @override
  State<ModeratorReportsPage> createState() => _ModeratorReportsPageState();
}

class _ModeratorReportsPageState extends State<ModeratorReportsPage> {
  ReportStatus? _filter;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: AdminSection(
            title: 'Reports queue',
            subtitle: 'Every report filed by users, sorted by priority.',
            action: _buildFilterChips(),
            child: _buildList(),
          ),
        ),
      );

  Widget _buildFilterChips() => Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: _filter == null,
            onSelected: (_) => setState(() => _filter = null),
          ),
          for (final s in ReportStatus.values)
            ChoiceChip(
              label: Text(s.label),
              selected: _filter == s,
              onSelected: (_) => setState(() => _filter = s),
            ),
        ],
      );

  Widget _buildList() {
    final stream = _filter == null
        ? ReportsService.instance.watchQueue()
        : ReportsService.instance.watchByStatus(_filter!);
    return StreamBuilder<List<ContentReport>>(
      stream: stream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final reports = snapshot.data!;
        if (reports.isEmpty) {
          return const AdminEmptyState(
            icon: Icons.inbox_outlined,
            title: 'No reports to review',
            message:
                'The queue is clear. New reports filed by users will appear here.',
          );
        }
        return Column(
          children: [
            for (final r in reports)
              ModeratorReportRow(
                report: r,
                onTap: () => _openDetail(context, r),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openDetail(BuildContext context, ContentReport report) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => ModeratorReportDetailDialog(reportId: report.id),
    );
  }
}
