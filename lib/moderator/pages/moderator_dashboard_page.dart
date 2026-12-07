/// Moderator dashboard landing page. Shows queue counters, urgent
/// reports, and a couple of quick links. Implementation lives in
/// `pages/widgets/moderator_dashboard_overview.dart` to keep this
/// file small.
library;

import 'package:flutter/material.dart';

import '../moderator_palette.dart';
import 'widgets/moderator_dashboard_overview.dart';

class ModeratorDashboardPage extends StatelessWidget {
  const ModeratorDashboardPage({super.key, this.onNavigate});

  final ValueChanged<int>? onNavigate;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      ModeratorPalette.primary,
                      ModeratorPalette.primaryDark,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Colors.white, size: 32),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Moderator Dashboard',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              ModeratorDashboardOverview(onNavigate: onNavigate),
            ],
          ),
        ),
      );
}
