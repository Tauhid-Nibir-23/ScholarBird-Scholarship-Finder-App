import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

class MobileShellScreen extends StatefulWidget {
  const MobileShellScreen({super.key});

  @override
  State<MobileShellScreen> createState() => _MobileShellScreenState();
}

class _MobileShellScreenState extends State<MobileShellScreen> {
  int _index = 0;

  static const _titles = <String>[
    'ScholarBird',
    'Scholarships',
    'Applications',
    'Community',
    'AI Advisor',
    'Mentors',
    'Profile & Resources',
  ];

  void _navigateToSection(String id) {
    final target = switch (id) {
      'home' => 0,
      'scholarships' => 1,
      'applications' => 2,
      'community' => 3,
      'ai' => 4,
      'mentors' => 5,
      'profile' => 6,
      _ => 0,
    };
    setState(() => _index = target);
  }

  @override
  Widget build(BuildContext context) {
    final builders = <WidgetBuilder>[
      (_) => StudentHomeView(onNavigateSection: _navigateToSection),
      (_) => const ScholarshipDiscoveryView(),
      (_) => const ApplicationsListView(),
      (_) => const CommunityFeedView(),
      (_) => const AiAdvisorView(),
      (_) => const MentorMarketplaceView(),
      (_) => StudentProfileView(
            onSignedOut: () => Navigator.of(context).pushNamedAndRemoveUntil(
              ScholarBirdRoutes.login,
              (_) => false,
            ),
          ),
    ];

    final isBottomTab = _index <= 4;
    final navBarIndex = isBottomTab ? _index : 0;

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(
        title: Row(
          children: [
            const ScholarBirdLogo(size: 28),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _titles[_index],
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Mentors',
            icon: Icon(
              _index == 5 ? Icons.support_agent : Icons.support_agent_outlined,
              color: _index == 5
                  ? ScholarBirdColors.primaryDark
                  : ScholarBirdColors.ink,
            ),
            onPressed: () => _navigateToSection('mentors'),
          ),
          IconButton(
            tooltip: 'Profile & Resources',
            icon: Icon(
              _index == 6 ? Icons.person : Icons.person_outline,
              color: _index == 6
                  ? ScholarBirdColors.primaryDark
                  : ScholarBirdColors.ink,
            ),
            onPressed: () => _navigateToSection('profile'),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: Colors.white,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const ListTile(
                leading: ScholarBirdLogo(size: 32),
                title: Text('ScholarBird', style: AppText.title),
                subtitle: Text('Fly Towards Your Future'),
              ),
              const Divider(),
              _drawerTile(0, 'home', Icons.home_outlined, 'Home'),
              _drawerTile(
                  1, 'scholarships', Icons.school_outlined, 'Scholarships'),
              _drawerTile(
                  2, 'applications', Icons.assignment_outlined, 'Applications'),
              _drawerTile(3, 'community', Icons.forum_outlined, 'Community'),
              _drawerTile(4, 'ai', Icons.auto_awesome_outlined, 'AI Advisor'),
              _drawerTile(
                  5, 'mentors', Icons.support_agent_outlined, 'Mentors'),
              _drawerTile(
                  6, 'profile', Icons.person_outline, 'Profile & Resources'),
            ],
          ),
        ),
      ),
      body: ScholarBirdLazyIndexedStack(
        index: _index,
        builders: builders,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: ScholarBirdColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: navBarIndex,
          indicatorColor:
              isBottomTab ? ScholarBirdColors.primarySoft : Colors.transparent,
          onDestinationSelected: (idx) => setState(() => _index = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.school_outlined),
              selectedIcon: Icon(Icons.school_rounded),
              label: 'Discover',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(Icons.assignment_rounded),
              label: 'Applied',
            ),
            NavigationDestination(
              icon: Icon(Icons.forum_outlined),
              selectedIcon: Icon(Icons.forum_rounded),
              label: 'Community',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_awesome_outlined),
              selectedIcon: Icon(Icons.auto_awesome_rounded),
              label: 'AI',
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerTile(int idx, String sectionId, IconData icon, String label) {
    final selected = _index == idx;
    return ListTile(
      selected: selected,
      selectedColor: ScholarBirdColors.primaryDark,
      selectedTileColor: ScholarBirdColors.primarySoft,
      leading: Icon(icon),
      title: Text(label),
      onTap: () {
        Navigator.pop(context);
        _navigateToSection(sectionId);
      },
    );
  }
}
