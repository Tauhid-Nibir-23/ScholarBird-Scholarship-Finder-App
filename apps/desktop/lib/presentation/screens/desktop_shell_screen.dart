import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

class DesktopShellScreen extends StatefulWidget {
  const DesktopShellScreen({super.key});

  @override
  State<DesktopShellScreen> createState() => _DesktopShellScreenState();
}

class _DesktopShellScreenState extends State<DesktopShellScreen> {
  int _index = 0;
  bool _sidebarCollapsed = false;

  void _navigateSection(String id) {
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
    final isPremium = SubscriptionScope.of(context).isPremium;
    const destinations = [
      ScholarBirdNavDestination(
        id: 'home',
        label: 'Dashboard',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        shortcutHint: 'Ctrl+1',
      ),
      ScholarBirdNavDestination(
        id: 'scholarships',
        label: 'Scholarships',
        icon: Icons.school_outlined,
        selectedIcon: Icons.school_rounded,
        shortcutHint: 'Ctrl+2',
      ),
      ScholarBirdNavDestination(
        id: 'applications',
        label: 'Applications',
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment_rounded,
        shortcutHint: 'Ctrl+3',
      ),
      ScholarBirdNavDestination(
        id: 'community',
        label: 'Community',
        icon: Icons.forum_outlined,
        selectedIcon: Icons.forum_rounded,
        shortcutHint: 'Ctrl+4',
      ),
      ScholarBirdNavDestination(
        id: 'ai',
        label: 'AI Advisor',
        icon: Icons.auto_awesome_outlined,
        selectedIcon: Icons.auto_awesome_rounded,
        shortcutHint: 'Ctrl+5',
      ),
      ScholarBirdNavDestination(
        id: 'mentors',
        label: 'Mentor Hub',
        icon: Icons.support_agent_outlined,
        selectedIcon: Icons.support_agent_rounded,
        shortcutHint: 'Ctrl+6',
      ),
      ScholarBirdNavDestination(
        id: 'profile',
        label: 'Profile & Settings',
        icon: Icons.person_outline,
        selectedIcon: Icons.person_rounded,
        shortcutHint: 'Ctrl+7',
      ),
    ];

    final builders = <WidgetBuilder>[
      (_) => StudentHomeView(onNavigateSection: _navigateSection),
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

    // Desktop keyboard shortcuts: Ctrl+1..7 for tabs, Ctrl+B to collapse sidebar,
    // and Ctrl+F to jump directly to Scholarship Discovery.
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        for (var i = 0; i < destinations.length; i++)
          SingleActivator(
            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
            control: true,
          ): () => setState(() => _index = i),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            setState(() => _sidebarCollapsed = !_sidebarCollapsed),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _navigateSection('scholarships'),
      },
      child: Focus(
        autofocus: true,
        child: ScholarBirdAdaptiveShell(
          title: 'ScholarBird',
          subtitle: 'Desktop Workspace',
          destinations: destinations,
          selectedIndex: _index,
          sidebarCollapsed: _sidebarCollapsed,
          onToggleSidebar: () =>
              setState(() => _sidebarCollapsed = !_sidebarCollapsed),
          onSelect: (idx) => setState(() => _index = idx),
          trailingActions: [
            ScholarBirdStatusBadge(
              label: isPremium ? 'Pro Active' : 'Free Plan',
              tone:
                  isPremium ? ScholarBirdTone.success : ScholarBirdTone.neutral,
              icon: isPremium
                  ? Icons.workspace_premium_outlined
                  : Icons.person_outline,
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Toggle sidebar (Ctrl+B) · Search (Ctrl+F)',
              child: IconButton(
                icon: const Icon(Icons.keyboard_outlined),
                onPressed: () =>
                    setState(() => _sidebarCollapsed = !_sidebarCollapsed),
              ),
            ),
            IconButton(
              tooltip: 'Scholarships (Ctrl+F)',
              icon: const Icon(Icons.search_rounded),
              onPressed: () => _navigateSection('scholarships'),
            ),
          ],
          drawerFooter: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'Shortcuts: Ctrl+1..7 switch · Ctrl+B sidebar',
              style: AppText.caption.copyWith(fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ),
          body: ScholarBirdLazyIndexedStack(
            index: _index,
            builders: builders,
          ),
        ),
      ),
    );
  }
}
