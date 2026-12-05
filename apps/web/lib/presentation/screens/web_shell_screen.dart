import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import 'web_documents_view.dart';
import 'web_edit_profile_view.dart';
import 'web_home_view.dart';
import 'web_notifications_view.dart';

class WebShellScreen extends StatefulWidget {
  const WebShellScreen({
    super.key,
    this.initialTab = 0,
  });

  final int initialTab;

  @override
  State<WebShellScreen> createState() => _WebShellScreenState();
}

class _WebShellScreenState extends State<WebShellScreen> {
  late int _index;
  final ScrollController _homeScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _index = widget.initialTab;
  }

  @override
  void dispose() {
    _homeScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant WebShellScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab;
    }
  }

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

  static const _titles = <String>[
    'ScholarBird',
    'Scholarships',
    'Applications',
    'Community',
    'AI Advisor',
    'Mentors',
    'Profile & Resources',
  ];

  void _selectIndex(int index) {
    if (_index != index) {
      setState(() => _index = index);
    }
  }

  void _goHome() {
    final wasHome = _index == 0;
    if (!wasHome) {
      setState(() => _index = 0);
    }
    if (_homeScrollController.hasClients && _homeScrollController.offset > 0) {
      _homeScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openAiChatPopup({required bool compact}) {
    if (compact) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AiAssistantChatView(),
        ),
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (_) => Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 24, bottom: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 440,
              maxHeight: 580,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Material(
                elevation: 12,
                color: ScholarBirdColors.background,
                child: const AiAssistantChatView(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _withFloatingBirdAssistant(
    Widget content, {
    required bool compact,
  }) {
    if (_index == 4) return content;
    return Stack(
      children: [
        content,
        Positioned(
          right: compact ? 16 : 24,
          bottom: _index == 3 ? 88 : (compact ? 16 : 24),
          child: _FloatingBirdAssistant(
            compact: compact,
            onTap: () => _openAiChatPopup(compact: compact),
          ),
        ),
      ],
    );
  }

  List<Widget> _quickActions({
    required bool isPremium,
    required bool includePlanBadge,
    bool compact = false,
  }) =>
      <Widget>[
        if (includePlanBadge) ...[
          ScholarBirdStatusBadge(
            label: isPremium ? 'Pro Member' : 'Free Plan',
            tone: isPremium ? ScholarBirdTone.success : ScholarBirdTone.neutral,
            icon: isPremium
                ? Icons.workspace_premium_outlined
                : Icons.person_outline,
          ),
          const SizedBox(width: 8),
        ],
        _AskAiPillButton(
          compact: compact,
          onTap: () => _selectIndex(4),
        ),
        SizedBox(width: compact ? 2 : 6),
        WebNotificationBell(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const WebNotificationsView(),
            ),
          ),
        ),
        if (!compact)
          IconButton(
            tooltip: 'Mentors',
            icon: Icon(
              _index == 5 ? Icons.support_agent : Icons.support_agent_outlined,
            ),
            onPressed: () => _selectIndex(5),
          ),
        _HeaderProfileButton(
          selected: _index == 6,
          onPressed: () => _selectIndex(6),
        ),
      ];

  Widget _buildHeaderIdentity() => Tooltip(
        message: 'Go to Home',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _goHome,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: WebAppVisuals.deepNavy,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(4),
                  child: const ScholarBirdLogo(size: 26),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _titles[_index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: WebAppVisuals.textPrimary,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (_index == 0)
                        const Text(
                          'Find scholarships that fit you',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: WebAppVisuals.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _buildDrawer(
    BuildContext context,
    List<ScholarBirdNavDestination> destinations,
  ) =>
      Drawer(
        child: SafeArea(
          child: Column(
            children: [
              InkWell(
                onTap: () {
                  Navigator.of(context).pop();
                  _goHome();
                },
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 16),
                  child: Row(
                    children: [
                      ScholarBirdLogo(size: 40),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ScholarBird', style: AppText.title),
                            Text('Fly Towards Your Future',
                                style: AppText.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (var i = 0; i < destinations.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: _index == i,
                          selectedTileColor: ScholarBirdColors.primarySoft,
                          leading: Icon(
                            _index == i
                                ? (destinations[i].selectedIcon ??
                                    destinations[i].icon)
                                : destinations[i].icon,
                            color: _index == i
                                ? ScholarBirdColors.primary
                                : ScholarBirdColors.body,
                          ),
                          title: Text(
                            destinations[i].label,
                            style: TextStyle(
                              fontWeight: _index == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _index == i
                                  ? ScholarBirdColors.primaryDark
                                  : ScholarBirdColors.ink,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            _selectIndex(i);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildCompactScaffold(
    List<ScholarBirdNavDestination> destinations,
    List<WidgetBuilder> builders,
  ) =>
      Scaffold(
        backgroundColor: WebAppVisuals.background,
        appBar: AppBar(
          titleSpacing: 2,
          title: _buildHeaderIdentity(),
          actions: _quickActions(
            isPremium: false,
            includePlanBadge: false,
            compact: true,
          ),
        ),
        drawer: _buildDrawer(context, destinations),
        body: _withFloatingBirdAssistant(
          ScholarBirdLazyIndexedStack(index: _index, builders: builders),
          compact: true,
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: ScholarBirdColors.border)),
          ),
          child: NavigationBar(
            selectedIndex: _index < 5 ? _index : 0,
            onDestinationSelected: _selectIndex,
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

  Widget _buildMediumScaffold(
    bool isPremium,
    List<ScholarBirdNavDestination> destinations,
    List<WidgetBuilder> builders,
  ) =>
      Scaffold(
        backgroundColor: WebAppVisuals.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 20,
          title: _buildHeaderIdentity(),
          actions: _quickActions(isPremium: isPremium, includePlanBadge: true),
        ),
        body: Row(
          children: [
            LayoutBuilder(
              builder: (_, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: NavigationRail(
                      backgroundColor: ScholarBirdColors.surface,
                      indicatorColor: ScholarBirdColors.primarySoft,
                      selectedIndex: _index,
                      onDestinationSelected: _selectIndex,
                      labelType: NavigationRailLabelType.all,
                      selectedIconTheme: const IconThemeData(
                        color: ScholarBirdColors.primary,
                      ),
                      selectedLabelTextStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ScholarBirdColors.primaryDark,
                      ),
                      unselectedLabelTextStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: ScholarBirdColors.body,
                      ),
                      destinations: destinations
                          .map(
                            (d) => NavigationRailDestination(
                              icon: Icon(d.icon),
                              selectedIcon: Icon(d.selectedIcon ?? d.icon),
                              label:
                                  Text(d.id == 'profile' ? 'Profile' : d.label),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              color: ScholarBirdColors.border,
            ),
            Expanded(
              child: _withFloatingBirdAssistant(
                ScholarBirdLazyIndexedStack(
                  index: _index,
                  builders: builders,
                ),
                compact: false,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isPremium = SubscriptionScope.of(context).isPremium;
    final width = MediaQuery.sizeOf(context).width;
    const destinations = [
      ScholarBirdNavDestination(
        id: 'home',
        label: 'Home',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'scholarships',
        label: 'Scholarships',
        icon: Icons.school_outlined,
        selectedIcon: Icons.school_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'applications',
        label: 'Applications',
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'community',
        label: 'Community',
        icon: Icons.forum_outlined,
        selectedIcon: Icons.forum_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'ai',
        label: 'AI Advisor',
        icon: Icons.auto_awesome_outlined,
        selectedIcon: Icons.auto_awesome_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'mentors',
        label: 'Mentors',
        icon: Icons.support_agent_outlined,
        selectedIcon: Icons.support_agent_rounded,
      ),
      ScholarBirdNavDestination(
        id: 'profile',
        label: 'Profile & Resources',
        icon: Icons.person_outline,
        selectedIcon: Icons.person_rounded,
      ),
    ];

    final authUser = ScholarBirdScope.of(context).authRepository.currentUser;
    final verificationBanner = (authUser != null && !authUser.emailVerified)
        ? EmailVerificationBanner(
            email: authUser.email,
            onRefreshVerified: () => setState(() {}),
          )
        : null;

    void openSaved() => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              backgroundColor: WebAppVisuals.background,
              appBar: AppBar(title: const Text('Saved Scholarships')),
              body: ScholarshipDiscoveryView(
                initialSavedOnly: true,
                showFundingAndSortControls: true,
                cardBuilder: (_, s, isSaved, selected, onTap, onToggleSave) =>
                    WebAppScholarshipCard(
                  scholarship: s,
                  isSaved: isSaved,
                  selected: selected,
                  onTap: onTap,
                  onToggleSave: onToggleSave,
                ),
              ),
            ),
          ),
        );

    final builders = <WidgetBuilder>[
      (_) => WebHomeView(
            onNavigateSection: _navigateSection,
            onOpenSaved: openSaved,
            scrollController: _homeScrollController,
          ),
      (_) => ScholarshipDiscoveryView(
            showFundingAndSortControls: true,
            cardBuilder: (_, s, isSaved, selected, onTap, onToggleSave) =>
                WebAppScholarshipCard(
              scholarship: s,
              isSaved: isSaved,
              selected: selected,
              onTap: onTap,
              onToggleSave: onToggleSave,
            ),
          ),
      (_) => const ApplicationsListView(),
      (_) => const CommunityFeedView(),
      (_) => const AiAdvisorView(),
      (_) => const MentorMarketplaceView(),
      (_) => StudentProfileView(
            topBanner: verificationBanner,
            extraActions: <Widget>[
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit Profile & Academic Preferences'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WebEditProfileView(),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: const Text('Documents Vault'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WebDocumentsView(),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_none_outlined),
                title: const Text('Notifications'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WebNotificationsView(),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_outline),
                title: const Text('Saved Scholarships'),
                trailing: const Icon(Icons.chevron_right),
                onTap: openSaved,
              ),
            ],
            onSignedOut: () => Navigator.of(context).pushNamedAndRemoveUntil(
              ScholarBirdRoutes.login,
              (_) => false,
            ),
          ),
    ];

    if (width < ScholarBirdBreakpoints.compactMax) {
      return _buildCompactScaffold(destinations, builders);
    }
    if (width < ScholarBirdBreakpoints.desktopNavRailMin) {
      return _buildMediumScaffold(isPremium, destinations, builders);
    }

    return ScholarBirdAdaptiveShell(
      title: 'ScholarBird',
      subtitle: 'Fly Towards Your Future',
      headerTitle: _titles[_index],
      destinations: destinations,
      selectedIndex: _index,
      onSelect: _selectIndex,
      onLogoTap: _goHome,
      trailingActions:
          _quickActions(isPremium: isPremium, includePlanBadge: true),
      body: _withFloatingBirdAssistant(
        ScholarBirdLazyIndexedStack(
          index: _index,
          builders: builders,
        ),
        compact: false,
      ),
    );
  }
}

class _HeaderProfileButton extends StatelessWidget {
  const _HeaderProfileButton({
    required this.selected,
    required this.onPressed,
  });

  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final authUser = deps.authRepository.currentUser;
    final uid = authUser?.uid;
    if (uid == null) {
      return IconButton(
        tooltip: 'Profile & Resources',
        icon: Icon(selected ? Icons.person : Icons.person_outline),
        onPressed: onPressed,
      );
    }
    return StreamBuilder<UserProfile?>(
      stream: deps.userRepository.watchProfile(uid),
      builder: (_, snap) {
        final profile = snap.data;
        final name = (profile?.name.trim().isNotEmpty == true)
            ? profile!.name
            : (authUser?.displayName ?? '');
        final photoUrl = (profile?.photoUrl.trim().isNotEmpty == true)
            ? profile!.photoUrl
            : (authUser?.photoUrl ?? '');
        return IconButton(
          tooltip: 'Profile & Resources',
          onPressed: onPressed,
          icon: UserProfileAvatar(
            uid: uid,
            name: name,
            photoUrl: photoUrl,
            size: 28,
            borderColor:
                selected ? WebAppVisuals.primary : ScholarBirdColors.border,
          ),
        );
      },
    );
  }
}

class _FloatingBirdAssistant extends StatefulWidget {
  const _FloatingBirdAssistant({
    required this.onTap,
    this.compact = false,
  });

  final VoidCallback onTap;
  final bool compact;

  @override
  State<_FloatingBirdAssistant> createState() => _FloatingBirdAssistantState();
}

class _FloatingBirdAssistantState extends State<_FloatingBirdAssistant> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final birdSize = widget.compact ? 64.0 : 76.0;
    final mascotAsset = reduceMotion
        ? 'assets/images/bird_ai.png'
        : 'assets/images/bird_ai.webp';
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      label: 'ScholarBird Bird Assistant',
      hint: 'Opens ScholarBird AI chat',
      child: Tooltip(
        message: 'Ask ScholarBird AI',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedScale(
              duration: duration,
              scale: !reduceMotion && _hovered ? 1.1 : 1.0,
              child: Image.asset(
                ScholarBirdAssets.path(mascotAsset),
                width: birdSize,
                height: birdSize,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const ScholarBirdLogo(size: 44),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AskAiPillButton extends StatelessWidget {
  const _AskAiPillButton({
    required this.onTap,
    this.compact = false,
  });

  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 14,
              vertical: compact ? 6 : 8,
            ),
            decoration: BoxDecoration(
              gradient: WebAppVisuals.primaryGradient,
              borderRadius: BorderRadius.circular(999),
              boxShadow: WebAppVisuals.innerSoft,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_awesome, size: 14, color: Colors.white),
                const SizedBox(width: 5),
                Text(
                  'Ask AI',
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
