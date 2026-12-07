/// Compact summary row for the reports queue.
library;

import 'package:flutter/material.dart';

import '../../../models/moderation/content_report.dart';
import '../../../models/moderation/report_priority.dart';
import '../../moderator_palette.dart';

class ModeratorReportRow extends StatelessWidget {
  const ModeratorReportRow({
    required this.report,
    required this.onTap,
    super.key,
  });

  final ContentReport report;
  final VoidCallback onTap;

  Color _priorityColor(ReportPriority p) {
    switch (p) {
      case ReportPriority.urgent:
        return ModeratorPalette.danger;
      case ReportPriority.high:
        return ModeratorPalette.warning;
      case ReportPriority.medium:
        return ModeratorPalette.primary;
      case ReportPriority.low:
        return ModeratorPalette.body;
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ModeratorPalette.border),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 56,
                decoration: BoxDecoration(
                  color: _priorityColor(report.priority),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${report.contentType.label} • '
                      '${report.reason.label}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: ModeratorPalette.heading,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      report.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: ModeratorPalette.body),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    report.priority.label,
                    style: TextStyle(
                      color: _priorityColor(report.priority),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    report.status.label,
                    style: const TextStyle(
                      color: ModeratorPalette.body,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}
