/// Moderator Profile page. Read-only summary of the signed-in
/// moderator: name, email, role, and a logout button.
library;

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../admin/widgets/admin_section.dart';
import '../../services/moderator/moderator_auth_service.dart';
import '../moderator_palette.dart';
import 'moderator_contact_messages_page.dart';
import 'moderator_mentors_page.dart';
import 'moderator_my_activity_page.dart';
import 'moderator_reference_points_page.dart';
import 'moderator_reports_page.dart';
import 'moderator_support_tickets_page.dart';

/// Description of a single tool entry reachable from the moderator
/// profile. The data lives here (rather than inline) so the menu can
/// be exercised in widget tests without touching Firebase.
class ModeratorToolEntry {
  const ModeratorToolEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.routeName,
    required this.builder,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String routeName;
  final WidgetBuilder builder;
}

/// Canonical list of tools shown under the moderator profile. Order
/// here is the order shown in the menu.
const List<ModeratorToolEntry> kModeratorTools = <ModeratorToolEntry>[
  ModeratorToolEntry(
    icon: Icons.report_outlined,
    title: 'Reports queue',
    subtitle: 'All content reports across the platform.',
    routeName: '/moderator/reports',
    builder: _buildReportsPage,
  ),
  ModeratorToolEntry(
    icon: Icons.support_agent_outlined,
    title: 'Support tickets',
    subtitle: 'Triage user-submitted help requests.',
    routeName: '/moderator/tickets',
    builder: _buildSupportTicketsPage,
  ),
  ModeratorToolEntry(
    icon: Icons.location_on_outlined,
    title: 'Reference points',
    subtitle: 'Flag or hide reference data (universities, embassies).',
    routeName: '/moderator/reference-points',
    builder: _buildReferencePointsPage,
  ),
  ModeratorToolEntry(
    icon: Icons.history_rounded,
    title: 'My activity',
    subtitle: 'A live audit trail of actions you have taken.',
    routeName: '/moderator/activity',
    builder: _buildMyActivityPage,
  ),
  ModeratorToolEntry(
    icon: Icons.groups_outlined,
    title: 'Mentors',
    subtitle: 'Hide or restore mentor marketplace entries.',
    routeName: '/moderator/mentors',
    builder: _buildMentorsPage,
  ),
  ModeratorToolEntry(
    icon: Icons.mail_outline,
    title: 'Contact messages',
    subtitle: 'Inbox of user-submitted contact-form messages.',
    routeName: '/moderator/contact',
    builder: _buildContactMessagesPage,
  ),
];

Widget _buildReportsPage(BuildContext _) => const ModeratorReportsPage();
Widget _buildSupportTicketsPage(BuildContext _) =>
    const ModeratorSupportTicketsPage();
Widget _buildReferencePointsPage(BuildContext _) =>
    const ModeratorReferencePointsPage();
Widget _buildMyActivityPage(BuildContext _) =>
    const ModeratorMyActivityPage();
Widget _buildMentorsPage(BuildContext _) => const ModeratorMentorsPage();
Widget _buildContactMessagesPage(BuildContext _) =>
    const ModeratorContactMessagesPage();

/// Maps a tool route name to the title used in the tool's app bar.
String moderatorToolTitleForRoute(String routeName) {
  for (final entry in kModeratorTools) {
    if (entry.routeName == routeName) {
      return entry.title;
    }
  }
  return 'Tool';
}

class ModeratorProfilePage extends StatelessWidget {
  const ModeratorProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AdminSection(
              title: 'Profile',
              subtitle: 'Account details for your moderator session.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Row(
                    label: 'Name',
                    value: user?.displayName ?? '—',
                  ),
                  _Row(
                    label: 'Email',
                    value: user?.email ?? '—',
                  ),
                  _Row(
                    label: 'UID',
                    value: user?.uid ?? '—',
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<ModeratorRole>(
                    future: ModeratorAuthService.instance.currentRole(),
                    builder: (context, snapshot) {
                      final role = snapshot.data;
                      final label = switch (role) {
                        ModeratorRole.moderator => 'Moderator',
                        ModeratorRole.signedOut => 'Signed out',
                        ModeratorRole.denied => 'Not a moderator',
                        _ => 'Loading…',
                      };
                      return _Row(label: 'Role', value: label);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AdminSection(
              title: 'Quick access',
              subtitle:
                  'Direct routes to the rest of the moderator surface. '
                  'Each opens in its own full-screen view.',
              child: _ToolsMenu(),
            ),
            const SizedBox(height: 20),
            AdminSection(
              title: 'Session',
              subtitle:
                  'Sign out to switch accounts. The app will route back to '
                  'the login screen.',
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _logout(context),
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                  style: FilledButton.styleFrom(
                    backgroundColor: ModeratorPalette.danger,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!context.mounted) {
        return;
      }
      unawaited(
        Navigator.of(context)
            .pushNamedAndRemoveUntil('/login', (route) => false),
      );
    } on Exception catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not sign out: $e')),
      );
    }
  }
}

class _ToolsMenu extends StatelessWidget {
  const _ToolsMenu();
  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < kModeratorTools.length; i++) {
      final entry = kModeratorTools[i];
      if (i > 0) {
        children.add(const Divider(height: 1));
      }
      children.add(
        _ToolTile(
          icon: entry.icon,
          title: entry.title,
          subtitle: entry.subtitle,
          onTap: () => _openTool(context, entry),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  void _openTool(BuildContext context, ModeratorToolEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: entry.routeName),
        builder: (BuildContext context) => Theme(
          data: ModeratorTheme.data(context),
          child: _ToolScaffold(
            title: moderatorToolTitleForRoute(entry.routeName),
            onBack: () => Navigator.of(context).pop(),
            child: entry.builder(context),
          ),
        ),
      ),
    );
  }
}

class _ToolScaffold extends StatelessWidget {
  const _ToolScaffold(
      {required this.title, required this.onBack, required this.child});

  final String title;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: ModeratorPalette.background,
        appBar: AppBar(
          backgroundColor: ModeratorPalette.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            color: ModeratorPalette.heading,
            onPressed: onBack,
          ),
          title: Text(
            title,
            style: const TextStyle(
              color: ModeratorPalette.heading,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ),
        body: SafeArea(child: child),
      );
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: ModeratorPalette.primary.withValues(alpha: 0.06),
          highlightColor: ModeratorPalette.primary.withValues(alpha: 0.10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: ModeratorPalette.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: ModeratorPalette.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: const TextStyle(
                          color: ModeratorPalette.heading,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: ModeratorPalette.body,
                          fontSize: 12,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: ModeratorPalette.body,
                ),
              ],
            ),
          ),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text(
                label,
                style: const TextStyle(
                  color: ModeratorPalette.body,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  color: ModeratorPalette.heading,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
}
