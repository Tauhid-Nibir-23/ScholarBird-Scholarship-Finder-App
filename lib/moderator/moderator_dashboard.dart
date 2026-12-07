/// Moderator Panel shell. Mirrors the structure of `AdminDashboard`
/// but uses the moderator palette and exposes the 10 moderator
/// destinations.
library;

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'moderator_palette.dart';
import 'pages/moderator_community_page.dart';
import 'pages/moderator_contact_messages_page.dart';
import 'pages/moderator_dashboard_page.dart';
import 'pages/moderator_mentors_page.dart';
import 'pages/moderator_my_activity_page.dart';
import 'pages/moderator_profile_page.dart';
import 'pages/moderator_reference_points_page.dart';
import 'pages/moderator_reports_page.dart';
import 'pages/moderator_scholarships_page.dart';
import 'pages/moderator_support_tickets_page.dart';

class ModeratorDashboard extends StatefulWidget {
  const ModeratorDashboard({super.key});

  @override
  State<ModeratorDashboard> createState() => _ModeratorDashboardState();
}

class _ModeratorDashboardState extends State<ModeratorDashboard> {
  int _selectedIndex = 0;

  static const _primaryItems = <_ModeratorDestination>[
    _ModeratorDestination(
      'Dashboard',
      Icons.space_dashboard_outlined,
      Icons.space_dashboard,
    ),
    _ModeratorDestination(
      'Reports',
      Icons.report_outlined,
      Icons.report,
    ),
    _ModeratorDestination(
      'Scholarships',
      Icons.school_outlined,
      Icons.school,
    ),
    _ModeratorDestination(
      'Mentors',
      Icons.workspace_premium_outlined,
      Icons.workspace_premium,
    ),
    _ModeratorDestination(
      'Community',
      Icons.forum_outlined,
      Icons.forum,
    ),
  ];

  static const _secondaryItems = <_ModeratorDestination>[
    _ModeratorDestination(
      'Support tickets',
      Icons.support_outlined,
      Icons.support,
    ),
    _ModeratorDestination(
      'Contact messages',
      Icons.mail_outline,
      Icons.mail,
    ),
    _ModeratorDestination(
      'Reference points',
      Icons.place_outlined,
      Icons.place,
    ),
    _ModeratorDestination(
      'My activity',
      Icons.history_toggle_off_outlined,
      Icons.history_toggle_off,
    ),
    _ModeratorDestination(
      'Profile',
      Icons.account_circle_outlined,
      Icons.account_circle,
    ),
  ];

  List<_ModeratorDestination> get _allItems =>
      [..._primaryItems, ..._secondaryItems];

  List<Widget> get _pages => [
        ModeratorDashboardPage(onNavigate: _select),
        const ModeratorReportsPage(),
        const ModeratorScholarshipsPage(),
        const ModeratorMentorsPage(),
        const ModeratorCommunityPage(),
        const ModeratorSupportTicketsPage(),
        const ModeratorContactMessagesPage(),
        const ModeratorReferencePointsPage(),
        const ModeratorMyActivityPage(),
        const ModeratorProfilePage(),
      ];

  void _select(int flatIndex) => setState(() => _selectedIndex = flatIndex);

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!mounted) {
        return;
      }
      unawaited(
        Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false),
      );
    } on Exception catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not sign out. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final currentLabel = _allItems[_selectedIndex].label;

    return Theme(
      data: ModeratorTheme.data(context),
      child: Scaffold(
        drawer: isWide
            ? null
            : Drawer(
                child: _Sidebar(
                  primaryItems: _primaryItems,
                  secondaryItems: _secondaryItems,
                  selectedIndex: _selectedIndex,
                  onSelected: _select,
                  onLogout: _logout,
                  closeOnSelect: true,
                ),
              ),
        appBar: AppBar(
          title: Text(currentLabel),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _ModeratorProfileButton(),
            ),
          ],
        ),
        body: Row(
          children: [
            if (isWide)
              SizedBox(
                width: 260,
                child: _Sidebar(
                  primaryItems: _primaryItems,
                  secondaryItems: _secondaryItems,
                  selectedIndex: _selectedIndex,
                  onSelected: _select,
                  onLogout: _logout,
                  closeOnSelect: false,
                ),
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: KeyedSubtree(
                  key: ValueKey(_selectedIndex),
                  child: _pages[_selectedIndex],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.primaryItems,
    required this.secondaryItems,
    required this.selectedIndex,
    required this.onSelected,
    required this.onLogout,
    required this.closeOnSelect,
  });

  final List<_ModeratorDestination> primaryItems;
  final List<_ModeratorDestination> secondaryItems;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onLogout;
  final bool closeOnSelect;

  int _flatFor(int groupIndex, int index, {required bool primary}) {
    if (primary) {
      return index;
    }
    return primaryItems.length + index;
  }

  @override
  Widget build(BuildContext context) => Material(
        color: ModeratorPalette.background,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Row(children: [
                  Image.asset(
                    'assets/images/Logo_ScholarBird.png',
                    height: 36,
                    width: 36,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(width: 12),
                  const Text('ScholarBird',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: ModeratorPalette.heading,
                      )),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 12,
                  ),
                  children: [
                    _NavGroup(
                      label: 'MODERATION',
                      children: [
                        for (var i = 0; i < primaryItems.length; i++)
                          _NavTile(
                            item: primaryItems[i],
                            selected:
                                selectedIndex == _flatFor(0, i, primary: true),
                            onTap: () {
                              onSelected(_flatFor(0, i, primary: true));
                              if (closeOnSelect) {
                                Navigator.of(context).pop();
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _NavGroup(
                      label: 'TOOLS',
                      children: [
                        for (var i = 0; i < secondaryItems.length; i++)
                          _NavTile(
                            item: secondaryItems[i],
                            selected:
                                selectedIndex == _flatFor(0, i, primary: false),
                            onTap: () {
                              onSelected(_flatFor(0, i, primary: false));
                              if (closeOnSelect) {
                                Navigator.of(context).pop();
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: onLogout,
                    icon: const Icon(Icons.logout),
                    label: const Text('Logout'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ModeratorPalette.primaryDark,
                      side: const BorderSide(color: ModeratorPalette.primary),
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

class _NavGroup extends StatelessWidget {
  const _NavGroup({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                color: ModeratorPalette.body,
              ),
            ),
          ),
          ...children,
        ],
      );
}

class _NavTile extends StatefulWidget {
  const _NavTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _ModeratorDestination item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: widget.selected
                  ? ModeratorPalette.primary.withValues(alpha: 0.12)
                  : (_hovered
                      ? ModeratorPalette.primary.withValues(alpha: 0.06)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: Icon(
                widget.selected ? widget.item.selectedIcon : widget.item.icon,
                color: widget.selected
                    ? ModeratorPalette.primary
                    : ModeratorPalette.heading,
              ),
              title: Text(
                widget.item.label,
                style: TextStyle(
                  color: widget.selected
                      ? ModeratorPalette.primary
                      : ModeratorPalette.heading,
                  fontWeight:
                      widget.selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              onTap: widget.onTap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      );
}

class _ModeratorDestination {
  const _ModeratorDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _ModeratorProfileButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName ?? user?.email ?? 'Moderator';
    final initials =
        displayName.isEmpty ? 'M' : displayName.characters.first.toUpperCase();

    return Tooltip(
      message: 'Account',
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: ModeratorPalette.primary.withValues(alpha: 0.6),
            width: 1.5,
          ),
        ),
        child: CircleAvatar(
          radius: 18,
          backgroundColor: ModeratorPalette.primary.withValues(alpha: 0.12),
          child: Text(
            initials,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: ModeratorPalette.primary,
            ),
          ),
        ),
      ),
    );
  }
}
