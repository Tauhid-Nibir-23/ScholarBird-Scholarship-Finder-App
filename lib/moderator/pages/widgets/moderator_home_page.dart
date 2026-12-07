// Moderator Home page — stats, urgent queue, recent activity.
// New dashboard destination for the redesigned moderator shell.

library;

import 'package:flutter/material.dart';

import '../../moderator_palette.dart';

class ModeratorHomePage extends StatelessWidget {
  const ModeratorHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const _Header(),
            const SizedBox(height: 24),
            const _StatsGrid(),
            const SizedBox(height: 24),
            const _UrgentQueue(),
            const SizedBox(height: 24),
            const _RecentActivity(),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[ModeratorPalette.primary, ModeratorPalette.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.shield_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Moderator Dashboard',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Review queue, document verification, and recent activity.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid();

  @override
  Widget build(BuildContext context) {
    final List<_Stat> stats = <_Stat>[
      _Stat(label: 'Open reports', value: '—', icon: Icons.report_outlined, color: ModeratorPalette.warning),
      _Stat(label: 'Pending applications', value: '—', icon: Icons.fact_check_outlined, color: ModeratorPalette.primary),
      _Stat(label: 'Pending documents', value: '—', icon: Icons.description_outlined, color: ModeratorPalette.success),
      _Stat(label: 'Hidden scholarships', value: '—', icon: Icons.visibility_off_outlined, color: ModeratorPalette.danger),
    ];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final int cols = c.maxWidth >= 1100 ? 4 : (c.maxWidth >= 720 ? 2 : 1);
        return GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: cols == 4 ? 1.9 : (cols == 2 ? 2.4 : 3.2),
          children: stats.map((_Stat s) => _StatCard(stat: s)).toList(),
        );
      },
    );
  }
}

class _Stat {
  const _Stat({required this.label, required this.value, required this.icon, required this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.stat});
  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: stat.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(stat.icon, color: stat.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  stat.label,
                  style: const TextStyle(
                    color: ModeratorPalette.body,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  stat.value,
                  style: const TextStyle(
                    color: ModeratorPalette.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UrgentQueue extends StatelessWidget {
  const _UrgentQueue();

  @override
  Widget build(BuildContext context) {
    return const _Section(
      title: 'Urgent queue',
      subtitle: 'Highest priority items awaiting your review.',
      child: _EmptyHint(text: 'No urgent items right now.'),
    );
  }
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity();

  @override
  Widget build(BuildContext context) {
    return const _Section(
      title: 'Recent activity',
      subtitle: 'Your actions in the last 24 hours.',
      child: _EmptyHint(text: 'Activity will appear here.'),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ModeratorPalette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: const TextStyle(color: ModeratorPalette.heading, fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: ModeratorPalette.body, fontSize: 13)),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          const Icon(Icons.inbox_outlined, color: ModeratorPalette.body, size: 18),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(color: ModeratorPalette.body, fontSize: 13)),
        ],
      ),
    );
  }
}
