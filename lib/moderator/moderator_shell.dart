// Moderator shell — persistent desktop sidebar + 5-item mobile bottom nav.
// Breakpoint: ≥900px → sidebar; <900px → bottom NavigationBar.
//
// Destinations (in order):
//   0 Home             — dashboard, stats, urgent queue
//   1 Scholarships     — review-only scholarships, admin-verification gate
//   2 Applications     — application review queue + document verification
//   3 Community        — posts/reports moderation
//   4 Profile          — moderator profile + access to remaining tools
//                        (Reports, Tickets, Reference points, Activity, Mentors)

library;

import 'package:flutter/material.dart';

import 'moderator_palette.dart';
import 'pages/moderator_community_page.dart';
import 'pages/moderator_profile_page.dart';
import 'pages/moderator_scholarships_page.dart';
import 'pages/widgets/moderator_applications_page.dart';
import 'pages/widgets/moderator_home_page.dart';

const double kModeratorBreakpoint = 900;

enum ModeratorDestination {
  home,
  scholarships,
  applications,
  community,
  profile,
}

class ModeratorDestinationSpec {
  const ModeratorDestinationSpec({
    required this.destination,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final ModeratorDestination destination;
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  static const List<ModeratorDestinationSpec> all = <ModeratorDestinationSpec>[
    ModeratorDestinationSpec(
      destination: ModeratorDestination.home,
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard_rounded,
      label: 'Home',
    ),
    ModeratorDestinationSpec(
      destination: ModeratorDestination.scholarships,
      icon: Icons.school_outlined,
      selectedIcon: Icons.school_rounded,
      label: 'Scholarships',
    ),
    ModeratorDestinationSpec(
      destination: ModeratorDestination.applications,
      icon: Icons.fact_check_outlined,
      selectedIcon: Icons.fact_check_rounded,
      label: 'Applications',
    ),
    ModeratorDestinationSpec(
      destination: ModeratorDestination.community,
      icon: Icons.forum_outlined,
      selectedIcon: Icons.forum_rounded,
      label: 'Community',
    ),
    ModeratorDestinationSpec(
      destination: ModeratorDestination.profile,
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
      label: 'Profile',
    ),
  ];
}

class ModeratorShell extends StatefulWidget {
  const ModeratorShell({super.key, this.initialDestination = ModeratorDestination.home});

  final ModeratorDestination initialDestination;

  @override
  State<ModeratorShell> createState() => _ModeratorShellState();
}

class _ModeratorShellState extends State<ModeratorShell> {
  late ModeratorDestination _current;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _current = widget.initialDestination;
    _pageController = PageController(initialPage: _current.index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _select(ModeratorDestination destination) {
    if (destination == _current) return;
    setState(() => _current = destination);
    _pageController.animateToPage(
      destination.index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ModeratorTheme.data(context),
      child: Scaffold(
        backgroundColor: ModeratorPalette.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool isWide = constraints.maxWidth >= kModeratorBreakpoint;
              if (isWide) {
                return _WideLayout(
                  current: _current,
                  onSelect: _select,
                  pageController: _pageController,
                );
              }
              return _NarrowLayout(
                current: _current,
                onSelect: _select,
                pageController: _pageController,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WideLayout extends StatelessWidget {
  const _WideLayout({
    required this.current,
    required this.onSelect,
    required this.pageController,
  });

  final ModeratorDestination current;
  final ValueChanged<ModeratorDestination> onSelect;
  final PageController pageController;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        _Sidebar(current: current, onSelect: onSelect),
        Expanded(
          child: Container(
            color: ModeratorPalette.background,
            child: _DestinationHost(pageController: pageController),
          ),
        ),
      ],
    );
  }
}

class _NarrowLayout extends StatelessWidget {
  const _NarrowLayout({
    required this.current,
    required this.onSelect,
    required this.pageController,
  });

  final ModeratorDestination current;
  final ValueChanged<ModeratorDestination> onSelect;
  final PageController pageController;

  @override
  Widget build(BuildContext context) {
    const List<ModeratorDestinationSpec> specs = ModeratorDestinationSpec.all;
    return Column(
      children: <Widget>[
        Expanded(
          child: Container(
            color: ModeratorPalette.background,
            child: _DestinationHost(pageController: pageController),
          ),
        ),
        NavigationBar(
          backgroundColor: ModeratorPalette.surface,
          indicatorColor: ModeratorPalette.primary.withValues(alpha: 0.12),
          surfaceTintColor: Colors.transparent,
          selectedIndex: current.index,
          onDestinationSelected: (int i) => onSelect(specs[i].destination),
          destinations: specs
              .map(
                (ModeratorDestinationSpec s) => NavigationDestination(
                  icon: Icon(s.icon, color: ModeratorPalette.body),
                  selectedIcon: Icon(s.selectedIcon, color: ModeratorPalette.primary),
                  label: s.label,
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _DestinationHost extends StatelessWidget {
  const _DestinationHost({required this.pageController});

  final PageController pageController;

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: const <Widget>[
        ModeratorHomePage(),
        ModeratorScholarshipsPage(),
        ModeratorApplicationsPage(),
        ModeratorCommunityPage(),
        ModeratorProfilePage(),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.onSelect});

  final ModeratorDestination current;
  final ValueChanged<ModeratorDestination> onSelect;

  @override
  Widget build(BuildContext context) {
    const List<ModeratorDestinationSpec> specs = ModeratorDestinationSpec.all;
    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: ModeratorPalette.surface,
        border: Border(right: BorderSide(color: ModeratorPalette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _SidebarHeader(),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: specs.length,
              itemBuilder: (BuildContext context, int i) {
                final ModeratorDestinationSpec s = specs[i];
                final bool selected = s.destination == current;
                return _SidebarTile(
                  spec: s,
                  selected: selected,
                  onTap: () => onSelect(s.destination),
                );
              },
            ),
          ),
          const _SidebarFooter(),
        ],
      ),
    );
  }
}

class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: ModeratorPalette.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.shield_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'ScholarBird',
                  style: TextStyle(
                    color: ModeratorPalette.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                Text(
                  'Moderator',
                  style: TextStyle(
                    color: ModeratorPalette.body,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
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

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final ModeratorDestinationSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: ModeratorPalette.primary.withValues(alpha: 0.06),
          highlightColor: ModeratorPalette.primary.withValues(alpha: 0.10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? ModeratorPalette.primary.withValues(alpha: 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  selected ? spec.selectedIcon : spec.icon,
                  color: selected ? ModeratorPalette.primary : ModeratorPalette.body,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    spec.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? ModeratorPalette.primary
                          : ModeratorPalette.heading,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarFooter extends StatelessWidget {
  const _SidebarFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ModeratorPalette.border)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: ModeratorPalette.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.shield_rounded, size: 18, color: ModeratorPalette.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Moderator',
              style: TextStyle(
                color: ModeratorPalette.heading,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
