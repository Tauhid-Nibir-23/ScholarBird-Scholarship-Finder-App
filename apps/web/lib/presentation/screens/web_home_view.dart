import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

/// Shared palette and gradients matching the ScholarBird Mobile App design.
class WebAppVisuals {
  const WebAppVisuals._();

  static const Color primary = Color(0xFF1E54FF);
  static const Color primaryDark = Color(0xFF0B3FCC);
  static const Color primarySoft = Color(0xFFE8EFFF);
  static const Color deepNavy = Color(0xFF0B1B3D);
  static const Color background = Color(0xFFF4F6FB);
  static const Color cardBorder = Color(0xFFE6EAF2);
  static const Color divider = Color(0xFFEDF1F7);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF5A6B85);
  static const Color textMuted = Color(0xFF8A95AB);
  static const Color accentViolet = Color(0xFF8B5CF6);
  static const Color accentMint = Color(0xFF10B981);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentRose = Color(0xFFF43F5E);
  static const Color accentSky = Color(0xFF38BDF8);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF1E54FF), Color(0xFF4F7BFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient deepNightGradient = LinearGradient(
    colors: [Color(0xFF0B1B3D), Color(0xFF1E3A8A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sunriseGradient = LinearGradient(
    colors: [Color(0xFF93C5FD), Color(0xFFFDE68A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static List<BoxShadow> get softShadow => <BoxShadow>[
        BoxShadow(
          color: deepNavy.withValues(alpha: 0.05),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];

  static List<BoxShadow> get primaryGlow => <BoxShadow>[
        BoxShadow(
          color: primary.withValues(alpha: 0.25),
          blurRadius: 24,
          offset: const Offset(0, 12),
        ),
      ];

  static List<BoxShadow> get innerSoft => <BoxShadow>[
        BoxShadow(
          color: deepNavy.withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];
}

/// Web Home dashboard aligned directly with the ScholarBird Mobile App
/// dashboard (`HomeContent` + `HomeCommunityFeed`) and scaled cleanly for
/// compact, tablet, and desktop browser viewports.
class WebHomeView extends StatefulWidget {
  const WebHomeView({
    super.key,
    required this.onNavigateSection,
    this.onOpenSaved,
    this.scrollController,
  });

  final ValueChanged<String> onNavigateSection;
  final VoidCallback? onOpenSaved;
  final ScrollController? scrollController;

  @override
  State<WebHomeView> createState() => _WebHomeViewState();
}

class _WebHomeViewState extends State<WebHomeView> {
  late final PageController _bannerController =
      PageController(viewportFraction: 0.92);
  ScrollController? _ownedScrollController;

  ScrollController get _scrollController =>
      widget.scrollController ??
      (_ownedScrollController ??= ScrollController());

  @override
  void dispose() {
    _bannerController.dispose();
    _ownedScrollController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final authUser = deps.authRepository.currentUser;
    final uid = authUser?.uid;
    final sub = SubscriptionScope.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWideContent = screenWidth >= 720;

    return ColoredBox(
      color: WebAppVisuals.background,
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: ScholarBirdBreakpoints.maxContentWidth,
          ),
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.only(bottom: 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: _GreetingBanner(
                    uid: uid,
                    fallbackName: authUser?.displayName ?? '',
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _PromoSection(
                    isWideContent: isWideContent,
                    isPremium: sub.isPremium,
                    bannerController: _bannerController,
                    scrollController: _scrollController,
                    onProTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => sub.isPremium
                            ? const ManageSubscriptionView()
                            : const SubscriptionUpgradeView(),
                      ),
                    ),
                    onGuideTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReferenceResourcesView(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _AiUpdateHeroCard(
                    onReviewTap: () => widget.onNavigateSection('ai'),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: StreamBuilder<List<ScholarshipApplication>>(
                          stream: uid == null
                              ? Stream.value(const <ScholarshipApplication>[])
                              : deps.applicationRepository
                                  .watchUserApplications(uid),
                          builder: (_, snap) => _QuickStatTile(
                            label: 'Applied',
                            count: snap.data?.length ?? 0,
                            accent: WebAppVisuals.primary,
                            icon: Icons.assignment_turned_in_rounded,
                            onTap: () =>
                                widget.onNavigateSection('applications'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StreamBuilder<Set<String>>(
                          stream: uid == null
                              ? Stream.value(const <String>{})
                              : deps.scholarshipRepository.watchSavedIds(uid),
                          builder: (_, snap) => _QuickStatTile(
                            label: 'Saved',
                            count: snap.data?.length ?? 0,
                            accent: WebAppVisuals.accentViolet,
                            icon: Icons.bookmark_rounded,
                            onTap: widget.onOpenSaved ??
                                () => widget.onNavigateSection('scholarships'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _OurServicesGrid(
                  onNavigateSection: widget.onNavigateSection,
                  isPremium: sub.isPremium,
                ),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _DashboardSectionHeading(
                        title: 'Build your application',
                        subtitle:
                            'Templates, samples, and step-by-step scholarship journeys',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _DashboardActionCard(
                              title: 'Reference Resources',
                              subtitle:
                                  'CVs, SOPs, cover letters & study guides',
                              icon: Icons.library_books_rounded,
                              gradient: WebAppVisuals.primaryGradient,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const ReferenceResourcesView(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _DashboardActionCard(
                              title: 'Scholarship Journey',
                              subtitle:
                                  'Step-by-step timelines curated by mentors',
                              icon: Icons.timeline_rounded,
                              gradient: WebAppVisuals.deepNightGradient,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const JourneyListView(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                  child: _DashboardSectionHeading(
                    title: 'Trending Scholarships',
                    subtitle: 'Hand-picked opportunities closing soon',
                    trailing: TextButton(
                      onPressed: () => widget.onNavigateSection('scholarships'),
                      style: TextButton.styleFrom(
                        foregroundColor: WebAppVisuals.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'See all',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(Icons.arrow_forward_rounded, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _TrendingScholarshipsSection(uid: uid),
                const SizedBox(height: 28),
                _WebCommunitySection(
                  onViewAll: () => widget.onNavigateSection('community'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner({
    required this.uid,
    required this.fallbackName,
  });

  final String? uid;
  final String fallbackName;

  String get _timeBasedGreeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return StreamBuilder<UserProfile?>(
      stream: uid == null
          ? Stream.value(null)
          : deps.userRepository.watchProfile(uid!),
      builder: (_, snap) {
        final rawName = snap.data?.name.trim().isNotEmpty == true
            ? snap.data!.name.trim()
            : fallbackName.trim();
        final displayName = rawName.isEmpty ? 'Scholar' : rawName;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
          decoration: BoxDecoration(
            gradient: WebAppVisuals.primaryGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: WebAppVisuals.primaryGlow,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_timeBasedGreeting, $displayName 👋',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Find scholarships that fit you.',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.flight_takeoff_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PromoSection extends StatelessWidget {
  const _PromoSection({
    required this.isWideContent,
    required this.isPremium,
    required this.bannerController,
    required this.scrollController,
    required this.onProTap,
    required this.onGuideTap,
  });

  final bool isWideContent;
  final bool isPremium;
  final PageController bannerController;
  final ScrollController scrollController;
  final VoidCallback onProTap;
  final VoidCallback onGuideTap;

  @override
  Widget build(BuildContext context) {
    final proCard = _PromoBannerCard(
      title: isPremium ? 'ScholarBird Pro Active' : 'Unlock ScholarBird Pro',
      subtitle: isPremium
          ? 'Manage your Pro membership, invoices, and priority access.'
          : 'Unlock scholarship applications and premium benefits.',
      buttonText: isPremium ? 'Manage Plan' : 'Upgrade Now',
      gradient: WebAppVisuals.deepNightGradient,
      icon: Icons.workspace_premium_rounded,
      onTap: onProTap,
    );

    final guideCard = _PromoBannerCard(
      title: 'Free Scholarship Guide!',
      subtitle:
          'Explore curated SOPs, CVs, cover letters & winning strategies for 2026.',
      buttonText: 'Open Guide',
      gradient: WebAppVisuals.sunriseGradient,
      icon: Icons.menu_book_rounded,
      isDarkText: true,
      onTap: onGuideTap,
    );

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    if (isWideContent) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: proCard),
            const SizedBox(width: 14),
            Expanded(child: guideCard),
          ],
        ),
      );
    }

    return SizedBox(
      height: (182 * textScale).clamp(182.0, 248.0),
      child: Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && scrollController.hasClients) {
            final current = scrollController.position.pixels;
            final target = current + event.scrollDelta.dy;
            scrollController.jumpTo(
              target.clamp(
                scrollController.position.minScrollExtent,
                scrollController.position.maxScrollExtent,
              ),
            );
          }
        },
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: const {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
          ),
          child: PageView(
            controller: bannerController,
            physics: const BouncingScrollPhysics(),
            children: [
              Padding(
                  padding: const EdgeInsets.only(right: 12), child: proCard),
              Padding(
                  padding: const EdgeInsets.only(right: 4), child: guideCard),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromoBannerCard extends StatelessWidget {
  const _PromoBannerCard({
    required this.title,
    required this.subtitle,
    required this.buttonText,
    required this.gradient,
    required this.icon,
    required this.onTap,
    this.isDarkText = false,
  });

  final String title;
  final String subtitle;
  final String buttonText;
  final LinearGradient gradient;
  final IconData icon;
  final bool isDarkText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor = isDarkText ? const Color(0xFF0F172A) : Colors.white;
    final subtitleColor =
        isDarkText ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final buttonColor = isDarkText ? const Color(0xFF1E40AF) : Colors.white;
    final buttonTextColor = isDarkText ? Colors.white : const Color(0xFF1E3A8A);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color:
                      Colors.white.withValues(alpha: isDarkText ? 0.7 : 0.18),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  color: isDarkText ? const Color(0xFF1E3A8A) : Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: subtitleColor,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: buttonColor,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        buttonText,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: buttonTextColor,
                          letterSpacing: 0.2,
                        ),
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
  }
}

class _AiUpdateHeroCard extends StatelessWidget {
  const _AiUpdateHeroCard({required this.onReviewTap});

  final VoidCallback onReviewTap;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final subInfo = SubscriptionScope.maybeOf(context)?.info;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: WebAppVisuals.deepNightGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: WebAppVisuals.deepNavy.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -28,
            right: -24,
            child: IgnorePointer(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: WebAppVisuals.primary.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -40,
            left: -32,
            child: IgnorePointer(
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: WebAppVisuals.accentViolet.withValues(alpha: 0.22),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, size: 13, color: Colors.white),
                    SizedBox(width: 5),
                    Text(
                      'AI UPDATE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '5 new matches',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.15,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              StreamBuilder<List<Scholarship>>(
                stream: deps.scholarshipRepository.watchScholarships(),
                builder: (_, snap) {
                  final visible = EntitlementPolicy.visibleScholarships(
                    snap.data ?? const <Scholarship>[],
                    subInfo,
                  );
                  final count = visible.length;
                  final label = count == 1
                      ? '1 curated scholarship match available to review.'
                      : '$count scholarships ready in your discovery catalogue.';
                  return Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.82),
                      height: 1.4,
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: onReviewTap,
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: const Text('Review'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: WebAppVisuals.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    letterSpacing: 0.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickStatTile extends StatelessWidget {
  const _QuickStatTile({
    required this.label,
    required this.count,
    required this.accent,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color accent;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: WebAppVisuals.softShadow,
            border: Border.all(color: WebAppVisuals.divider),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accent.withValues(alpha: 0.18),
                      accent.withValues(alpha: 0.06),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: WebAppVisuals.textSecondary,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: WebAppVisuals.textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: WebAppVisuals.textMuted,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceItem {
  const _ServiceItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
}

class _OurServicesGrid extends StatelessWidget {
  const _OurServicesGrid({
    required this.onNavigateSection,
    required this.isPremium,
  });

  final ValueChanged<String> onNavigateSection;
  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final tileExtent = (128 * textScale).clamp(128.0, 185.0);

    final items = <_ServiceItem>[
      _ServiceItem(
        title: 'Mentoring',
        subtitle: '1:1 with scholars',
        icon: Icons.school_rounded,
        accent: WebAppVisuals.primary,
        onTap: () => onNavigateSection('mentors'),
      ),
      _ServiceItem(
        title: 'SOP',
        subtitle: 'Essay writer',
        icon: Icons.edit_note_rounded,
        accent: WebAppVisuals.accentMint,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AiPromptWorkspaceView(
              title: 'SOP Generator',
              feature: PremiumFeatureUi.sopGenerator,
              systemContext:
                  'Draft a compelling Statement of Purpose structured clearly in 4–5 paragraphs.',
              hintText:
                  'Enter target university, programme, achievements, and career goals…',
            ),
          ),
        ),
      ),
      _ServiceItem(
        title: 'Consultation',
        subtitle: 'Expert advisors',
        icon: Icons.support_agent_rounded,
        accent: WebAppVisuals.accentSky,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AssistanceRequestsView(),
          ),
        ),
      ),
      _ServiceItem(
        title: 'Reference Point',
        subtitle: 'Faculty directory',
        icon: Icons.menu_book_rounded,
        accent: WebAppVisuals.accentAmber,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const FacultyReferencePointView(),
          ),
        ),
      ),
      _ServiceItem(
        title: 'Subscription',
        subtitle: 'Unlimited access',
        icon: Icons.card_membership_rounded,
        accent: WebAppVisuals.accentViolet,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => isPremium
                ? const ManageSubscriptionView()
                : const SubscriptionUpgradeView(),
          ),
        ),
      ),
      _ServiceItem(
        title: 'Course',
        subtitle: 'Guided Learning',
        icon: Icons.menu_book_rounded,
        accent: WebAppVisuals.accentRose,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ReferenceResourcesView(),
          ),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (_, constraints) {
        final cols = constraints.maxWidth >= 820 ? 6 : 3;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _DashboardSectionHeading(
                title: 'Our Services',
                subtitle: 'Everything to win your scholarship',
              ),
              const SizedBox(height: 14),
              GridView.builder(
                itemCount: items.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: tileExtent,
                ),
                itemBuilder: (_, index) => _ServiceGridCard(item: items[index]),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ServiceGridCard extends StatefulWidget {
  const _ServiceGridCard({required this.item});

  final _ServiceItem item;

  @override
  State<_ServiceGridCard> createState() => _ServiceGridCardState();
}

class _ServiceGridCardState extends State<_ServiceGridCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.item.accent;
    final bg = _hover ? WebAppVisuals.primary : Colors.white;
    final fg = _hover ? Colors.white : WebAppVisuals.textPrimary;
    final subFg =
        _hover ? Colors.white.withValues(alpha: 0.85) : WebAppVisuals.textMuted;
    final iconBg = _hover
        ? Colors.white.withValues(alpha: 0.18)
        : accent.withValues(alpha: 0.16);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.item.onTap,
        onHover: (v) => setState(() => _hover = v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _hover ? WebAppVisuals.primary : WebAppVisuals.divider,
            ),
            boxShadow:
                _hover ? WebAppVisuals.primaryGlow : WebAppVisuals.softShadow,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  widget.item.icon,
                  color: _hover ? Colors.white : accent,
                  size: 22,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.item.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.item.subtitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: subFg,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardActionCard extends StatelessWidget {
  const _DashboardActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final LinearGradient gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: WebAppVisuals.primaryGlow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.2,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.86),
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Text(
                    'Open',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrendingScholarshipsSection extends StatelessWidget {
  const _TrendingScholarshipsSection({required this.uid});

  final String? uid;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final subInfo = SubscriptionScope.maybeOf(context)?.info;
    final textScale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

    return StreamBuilder<List<Scholarship>>(
      stream: deps.scholarshipRepository.watchScholarships(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: ScholarBirdStateView.loading(
              message: 'Loading trending scholarships…',
            ),
          );
        }
        final visible = EntitlementPolicy.visibleScholarships(
          snap.data ?? const <Scholarship>[],
          subInfo,
        );
        final top = visible.take(3).toList();
        if (top.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No scholarships available yet.'),
              ),
            ),
          );
        }

        return StreamBuilder<Set<String>>(
          stream: uid == null
              ? Stream.value(const <String>{})
              : deps.scholarshipRepository.watchSavedIds(uid!),
          builder: (_, savedSnap) {
            final savedIds = savedSnap.data ?? const <String>{};
            return LayoutBuilder(
              builder: (_, constraints) {
                if (constraints.maxWidth < 680) {
                  return SizedBox(
                    height: 326 * textScale,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: top.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (_, idx) => SizedBox(
                        width: 244,
                        child: WebAppScholarshipCard(
                          scholarship: top[idx],
                          isSaved: savedIds.contains(top[idx].id),
                          onToggleSave: uid == null
                              ? null
                              : () => deps.scholarshipRepository
                                  .toggleSaved(uid!, top[idx].id),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ScholarshipDetailView(scholarship: top[idx]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < top.length; i++) ...[
                        Expanded(
                          child: WebAppScholarshipCard(
                            scholarship: top[i],
                            isSaved: savedIds.contains(top[i].id),
                            onToggleSave: uid == null
                                ? null
                                : () => deps.scholarshipRepository
                                    .toggleSaved(uid!, top[i].id),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ScholarshipDetailView(scholarship: top[i]),
                              ),
                            ),
                          ),
                        ),
                        if (i < top.length - 1) const SizedBox(width: 14),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Web scholarship card with a top-half banner image, overlay funding pill
/// and bookmark action, larger title, and existing ScholarBird theme details.
class WebAppScholarshipCard extends StatelessWidget {
  const WebAppScholarshipCard({
    super.key,
    required this.scholarship,
    required this.isSaved,
    required this.onTap,
    this.selected = false,
    this.onToggleSave,
  });

  final Scholarship scholarship;
  final bool isSaved;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onToggleSave;

  @override
  Widget build(BuildContext context) {
    final badgeText = scholarship.funding.trim().isNotEmpty
        ? scholarship.funding.trim()
        : (scholarship.amount.trim().isNotEmpty
            ? scholarship.amount.trim()
            : 'Scholarship');
    final imageUrl = scholarship.imageUrl.trim();
    final textScale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

    final titleWidget = Text(
      scholarship.title.isEmpty ? 'Untitled scholarship' : scholarship.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 17.5,
        fontWeight: FontWeight.w800,
        color: WebAppVisuals.textPrimary,
        height: 1.25,
        letterSpacing: -0.25,
      ),
    );

    final countryRow = Row(
      children: [
        const Icon(
          Icons.place_outlined,
          size: 14,
          color: WebAppVisuals.textMuted,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            scholarship.country.isEmpty ? 'Global' : scholarship.country,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: WebAppVisuals.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );

    final deadlineRow = Row(
      children: [
        const Icon(
          Icons.event_outlined,
          size: 14,
          color: WebAppVisuals.textMuted,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            scholarship.deadline.isEmpty
                ? 'Rolling deadline'
                : 'Deadline: ${scholarship.deadline}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: WebAppVisuals.textMuted,
            ),
          ),
        ),
      ],
    );

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: WebAppVisuals.softShadow,
            border: Border.all(
              color: selected ? WebAppVisuals.primary : WebAppVisuals.divider,
              width: selected ? 2 : 1,
            ),
          ),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final hasBoundedHeight = constraints.hasBoundedHeight;
              final bannerHeight = hasBoundedHeight
                  ? (constraints.maxHeight * 0.49).clamp(136.0, 178.0)
                  : 156.0;

              final detailsSection = Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  mainAxisSize:
                      hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasBoundedHeight)
                      titleWidget
                    else
                      ConstrainedBox(
                        constraints: BoxConstraints(minHeight: 44 * textScale),
                        child: titleWidget,
                      ),
                    if (hasBoundedHeight)
                      const Spacer()
                    else
                      const SizedBox(height: 12),
                    countryRow,
                    const SizedBox(height: 5),
                    deadlineRow,
                  ],
                ),
              );

              return Column(
                mainAxisSize:
                    hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(19),
                    ),
                    child: SizedBox(
                      height: bannerHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (imageUrl.isEmpty)
                            const _ScholarshipBannerFallback()
                          else
                            Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const _ScholarshipBannerFallback(),
                            ),
                          if (imageUrl.isNotEmpty)
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: 56,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.black.withValues(alpha: 0.24),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 168),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  gradient: WebAppVisuals.primaryGradient,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: WebAppVisuals.innerSoft,
                                ),
                                child: Text(
                                  badgeText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (onToggleSave != null)
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  shape: BoxShape.circle,
                                  boxShadow: WebAppVisuals.innerSoft,
                                ),
                                child: IconButton(
                                  tooltip: isSaved
                                      ? 'Remove bookmark'
                                      : 'Save scholarship',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    isSaved
                                        ? Icons.bookmark
                                        : Icons.bookmark_border,
                                    size: 18,
                                    color: isSaved
                                        ? WebAppVisuals.accentAmber
                                        : WebAppVisuals.textSecondary,
                                  ),
                                  onPressed: onToggleSave,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (hasBoundedHeight)
                    Expanded(child: detailsSection)
                  else
                    detailsSection,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ScholarshipBannerFallback extends StatelessWidget {
  const _ScholarshipBannerFallback();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              WebAppVisuals.primary.withValues(alpha: 0.16),
              WebAppVisuals.primarySoft,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Center(
          child: Icon(
            Icons.school_rounded,
            color: WebAppVisuals.primary,
            size: 44,
          ),
        ),
      );
}

class _WebCommunitySection extends StatefulWidget {
  const _WebCommunitySection({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  State<_WebCommunitySection> createState() => _WebCommunitySectionState();
}

class _WebCommunitySectionState extends State<_WebCommunitySection> {
  String _selectedTopic = 'all';

  static const _topics = <(String, String)>[
    ('all', 'For you'),
    ('scholarships', 'Scholarships'),
    ('visas', 'Visa journey'),
    ('sop', 'SOP & CV'),
  ];

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DashboardSectionHeading(
            title: 'ScholarBird Community',
            subtitle: 'Learn from scholars, mentors and alumni.',
            trailing: TextButton.icon(
              onPressed: widget.onViewAll,
              icon: const Icon(Icons.arrow_forward_rounded, size: 17),
              label: const Text(
                'View all',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(
                foregroundColor: WebAppVisuals.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: WebAppVisuals.primarySoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: WebAppVisuals.cardBorder),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.forum_rounded,
                  color: WebAppVisuals.primary,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Only ScholarBird admins, mentors, and Pro members publish updates. React and join the conversation below.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: WebAppVisuals.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _topics.map((topic) {
                final (id, label) = topic;
                final selected = _selectedTopic == id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _selectedTopic = id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: selected
                            ? WebAppVisuals.primaryGradient
                            : const LinearGradient(
                                colors: [
                                  Color(0xFFF4F7FC),
                                  Color(0xFFF4F7FC),
                                ],
                              ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: selected
                              ? WebAppVisuals.primary
                              : WebAppVisuals.cardBorder,
                        ),
                        boxShadow: selected ? WebAppVisuals.innerSoft : null,
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: selected
                              ? Colors.white
                              : WebAppVisuals.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          StreamBuilder<List<CommunityPost>>(
            stream: deps.communityRepository.watchApprovedPosts(
              channelId: _selectedTopic,
            ),
            builder: (_, snap) {
              final posts =
                  (snap.data ?? const <CommunityPost>[]).take(2).toList();
              if (posts.isEmpty) {
                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.forum_outlined,
                      color: WebAppVisuals.primary,
                    ),
                    title: const Text('Explore ScholarBird Community'),
                    subtitle: const Text(
                      'Tap View all to browse approved posts and join discussions.',
                    ),
                    trailing: TextButton(
                      onPressed: widget.onViewAll,
                      child: const Text('View all'),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < posts.length; i++) ...[
                    _CommunityPreviewCard(
                      post: posts[i],
                      uid: uid,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CommunityPostDetailView(post: posts[i]),
                        ),
                      ),
                    ),
                    if (i < posts.length - 1) const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CommunityPreviewCard extends StatelessWidget {
  const _CommunityPreviewCard({
    required this.post,
    required this.uid,
    required this.onOpen,
  });

  final CommunityPost post;
  final String? uid;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final isMentor = post.authorName.toLowerCase().contains('mentor') ||
        post.channelName.toLowerCase().contains('mentor');
    final accent = isMentor ? WebAppVisuals.accentMint : WebAppVisuals.primary;
    final subtitleLabel = post.channelName.isNotEmpty
        ? post.channelName
        : (isMentor ? 'Verified Mentor' : 'Official update');
    final liked = uid != null && post.likedBy.contains(uid);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: WebAppVisuals.divider),
            boxShadow: WebAppVisuals.softShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          accent.withValues(alpha: 0.22),
                          accent.withValues(alpha: 0.06),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isMentor ? Icons.school_rounded : Icons.campaign_rounded,
                      color: accent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.authorName.isEmpty
                              ? 'ScholarBird Community'
                              : post.authorName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: WebAppVisuals.textPrimary,
                          ),
                        ),
                        Text(
                          subtitleLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.more_horiz_rounded,
                    color: WebAppVisuals.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (post.title.isNotEmpty) ...[
                Text(
                  post.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: WebAppVisuals.textPrimary,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                post.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: WebAppVisuals.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 18,
                    color: liked
                        ? WebAppVisuals.accentRose
                        : WebAppVisuals.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${post.likesCount}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: WebAppVisuals.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 18),
                  const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 18,
                    color: WebAppVisuals.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${post.commentsCount}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: WebAppVisuals.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.share_outlined,
                    size: 18,
                    color: WebAppVisuals.textMuted,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardSectionHeading extends StatelessWidget {
  const _DashboardSectionHeading({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: WebAppVisuals.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: WebAppVisuals.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
