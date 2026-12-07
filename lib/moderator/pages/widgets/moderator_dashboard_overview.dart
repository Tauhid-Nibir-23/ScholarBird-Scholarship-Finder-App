/// Overview widget for the Moderator Dashboard. Renders the queue
/// counts, urgent reports, and a few quick links.
library;

import 'package:flutter/material.dart';

import '../../../admin/widgets/admin_section.dart';
import '../../../admin/widgets/admin_stat_card.dart';
import '../../../services/moderator/reports_service.dart';
import '../../moderator_palette.dart';

class ModeratorDashboardOverview extends StatelessWidget {
  const ModeratorDashboardOverview({super.key, this.onNavigate});

  final ValueChanged<int>? onNavigate;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<ReportCounts>(
            future: ReportsService.instance.counts(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  child: Text('Loading queue counts…'),
                );
              }
              final c = snapshot.data!;
              final cards = <Widget>[
                AdminStatCard(
                  label: 'Open reports',
                  value: '${c.open + c.inReview}',
                  iconColor: ModeratorPalette.primary,
                  icon: Icons.inbox_outlined,
                ),
                AdminStatCard(
                  label: 'Awaiting admin',
                  value: '${c.awaitingAdmin}',
                  iconColor: ModeratorPalette.warning,
                  icon: Icons.forward_to_inbox_outlined,
                ),
                AdminStatCard(
                  label: 'Urgent priority',
                  value: '${c.urgent}',
                  iconColor: ModeratorPalette.danger,
                  icon: Icons.priority_high_outlined,
                ),
                AdminStatCard(
                  label: 'Resolved',
                  value: '${c.resolved}',
                  iconColor: ModeratorPalette.success,
                  icon: Icons.check_circle_outline,
                ),
              ];
              return LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 800;
                  if (isWide) {
                    return Row(
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          Expanded(child: cards[i]),
                          if (i != cards.length - 1) const SizedBox(width: 16),
                        ],
                      ],
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        cards[i],
                        if (i != cards.length - 1) const SizedBox(height: 12),
                      ],
                    ],
                  );
                },
              );
            },
          ),
          const SizedBox(height: 24),
          const AdminSection(
            title: 'How the queue works',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reports are sorted by priority (urgent first) then by '
                  'createdAt descending. Click into Reports for the full '
                  'queue, or open My Activity to review your previous '
                  'actions.',
                ),
                SizedBox(height: 12),
                _LegendRow(label: 'Open', color: ModeratorPalette.primary),
                _LegendRow(label: 'In review', color: ModeratorPalette.warning),
                _LegendRow(
                    label: 'Awaiting admin', color: ModeratorPalette.danger),
                _LegendRow(
                    label: 'Resolved / dismissed',
                    color: ModeratorPalette.success),
              ],
            ),
          ),
        ],
      );
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: ModeratorPalette.body)),
          ],
        ),
      );
}
