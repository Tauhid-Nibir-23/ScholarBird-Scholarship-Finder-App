import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';

import '../colors/scholarbird_colors.dart';
import '../typography/scholarbird_typography.dart';

/// Shared section header matching ScholarBird's Blue & White visual language.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: AppText.headline),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(subtitle!, style: AppText.subtitle),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// Brand logo with automatic fallback across workspace asset bundles and tests.
class ScholarBirdLogo extends StatelessWidget {
  const ScholarBirdLogo({
    super.key,
    this.size = 36,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'ScholarBird logo',
      image: true,
      child: Image.asset(
        ScholarBirdAssets.path('assets/images/Logo_ScholarBird.png'),
        width: size,
        height: size,
        cacheWidth: (size * 2).round(),
        cacheHeight: (size * 2).round(),
        filterQuality: FilterQuality.medium,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(
          Icons.school_rounded,
          size: size,
          color: ScholarBirdColors.primary,
        ),
      ),
    );
  }
}

/// Semantic tone used by [ScholarBirdStatusBadge] and [ScholarBirdStatCard].
enum ScholarBirdTone { info, success, warning, danger, neutral }

/// Accessible semantic status badge pill with WCAG-AA text contrast.
class ScholarBirdStatusBadge extends StatelessWidget {
  const ScholarBirdStatusBadge({
    super.key,
    required this.label,
    this.tone = ScholarBirdTone.info,
    this.icon,
  });

  final String label;
  final ScholarBirdTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      ScholarBirdTone.info => (
          AppColors.primarySoft,
          AppColors.primaryDark,
          AppColors.primary.withValues(alpha: 0.25),
        ),
      ScholarBirdTone.success => (
          AppColors.successSoft,
          AppColors.success,
          AppColors.success.withValues(alpha: 0.28),
        ),
      ScholarBirdTone.warning => (
          AppColors.warningSoft,
          AppColors.warning,
          AppColors.warning.withValues(alpha: 0.28),
        ),
      ScholarBirdTone.danger => (
          AppColors.dangerSoft,
          AppColors.danger,
          AppColors.danger.withValues(alpha: 0.28),
        ),
      ScholarBirdTone.neutral => (
          AppColors.neutralSoft,
          AppColors.textSecondary,
          AppColors.cardBorder,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Consistent KPI / summary stat card shared by Student, Admin, and Moderator dashboards.
class ScholarBirdStatCard extends StatelessWidget {
  const ScholarBirdStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.subtitle,
    this.tone = ScholarBirdTone.info,
    this.width = 220,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? subtitle;
  final ScholarBirdTone tone;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final accent = switch (tone) {
      ScholarBirdTone.info => AppColors.primary,
      ScholarBirdTone.success => AppColors.success,
      ScholarBirdTone.warning => AppColors.warning,
      ScholarBirdTone.danger => AppColors.danger,
      ScholarBirdTone.neutral => AppColors.textSecondary,
    };
    final softBg = switch (tone) {
      ScholarBirdTone.info => AppColors.primarySoft,
      ScholarBirdTone.success => AppColors.successSoft,
      ScholarBirdTone.warning => AppColors.warningSoft,
      ScholarBirdTone.danger => AppColors.dangerSoft,
      ScholarBirdTone.neutral => AppColors.neutralSoft,
    };

    final card = Semantics(
      label: '$label: $value${subtitle == null ? '' : ', $subtitle'}',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: softBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 20, color: accent),
                  ),
                  const Spacer(),
                  if (subtitle != null)
                    Flexible(
                      child: Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(value, style: AppText.metric),
              const SizedBox(height: 2),
              Text(label, style: AppText.subtitle),
            ],
          ),
        ),
      ),
    );

    if (width == null) return card;
    return SizedBox(width: width, child: card);
  }
}

/// Standardized accessible Loading / Empty / Error feedback view.
class ScholarBirdStateView extends StatelessWidget {
  const ScholarBirdStateView.loading({
    super.key,
    this.message = 'Loading…',
  })  : icon = Icons.hourglass_empty_rounded,
        title = null,
        actionLabel = null,
        onAction = null,
        _isLoading = true,
        _isError = false;

  const ScholarBirdStateView.empty({
    super.key,
    required this.message,
    this.title,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  })  : _isLoading = false,
        _isError = false;

  const ScholarBirdStateView.error({
    super.key,
    this.title = 'Something went wrong',
    required this.message,
    this.icon = Icons.cloud_off_outlined,
    this.actionLabel = 'Retry',
    this.onAction,
  })  : _isLoading = false,
        _isError = true;

  final IconData icon;
  final String? title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool _isLoading;
  final bool _isError;

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Semantics(
        liveRegion: true,
        label: message,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(message,
                    style: AppText.subtitle, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      );
    }

    final tint = _isError ? AppColors.danger : AppColors.primary;
    final softBg = _isError ? AppColors.dangerSoft : AppColors.primarySoft;

    return Semantics(
      liveRegion: true,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: softBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 32, color: tint),
                ),
                if (title != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    title!,
                    style: AppText.title,
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  message,
                  style: AppText.body,
                  textAlign: TextAlign.center,
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Data point rendered by [ScholarBirdBarChart].
class ScholarBirdChartDatum {
  const ScholarBirdChartDatum({
    required this.label,
    required this.value,
    this.color = AppColors.primary,
  });

  final String label;
  final int value;
  final Color color;
}

/// Clean institutional horizontal distribution bar chart without third-party dependencies.
class ScholarBirdBarChart extends StatelessWidget {
  const ScholarBirdBarChart({
    super.key,
    required this.title,
    required this.data,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<ScholarBirdChartDatum> data;

  @override
  Widget build(BuildContext context) {
    final maxValue = data.fold<int>(
      1,
      (prev, item) => item.value > prev ? item.value : prev,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: AppText.title),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: AppText.caption),
            ],
            const SizedBox(height: 14),
            if (data.isEmpty)
              const Text('No data recorded yet.', style: AppText.body)
            else
              ...data.map((item) {
                final fraction = (item.value / maxValue).clamp(0.0, 1.0);
                return Semantics(
                  label: '${item.label}: ${item.value}',
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.label,
                                style: AppText.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${item.value}',
                              style: AppText.label.copyWith(
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: SizedBox(
                            width: double.infinity,
                            height: 8,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(color: AppColors.surfaceSubtle),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: item.value == 0
                                        ? 0.0
                                        : fraction.clamp(0.04, 1.0),
                                    child: Container(color: item.color),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

/// Framed horizontally-scrollable DataTable container for Web and Desktop consoles.
class ScholarBirdDataTableCard extends StatelessWidget {
  const ScholarBirdDataTableCard({
    super.key,
    required this.columns,
    required this.rows,
  });

  final List<DataColumn> columns;
  final List<DataRow> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              columns: columns,
              rows: rows,
              horizontalMargin: 20,
              columnSpacing: 24,
            ),
          ),
        ),
      ),
    );
  }
}

/// Resizable split-pane container for Desktop and wide Web master-detail views.
class ScholarBirdMasterDetail extends StatefulWidget {
  const ScholarBirdMasterDetail({
    super.key,
    required this.master,
    this.detail,
    this.initialDetailFraction = 0.38,
  });

  final Widget master;
  final Widget? detail;
  final double initialDetailFraction;

  @override
  State<ScholarBirdMasterDetail> createState() =>
      _ScholarBirdMasterDetailState();
}

class _ScholarBirdMasterDetailState extends State<ScholarBirdMasterDetail> {
  late double _detailFraction = widget.initialDetailFraction.clamp(0.28, 0.55);

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    if (detail == null) return widget.master;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final detailWidth = (totalWidth * _detailFraction).clamp(320.0, 560.0);
        return Row(
          children: [
            Expanded(child: widget.master),
            Semantics(
              label: 'Resize detail panel',
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (d) {
                    setState(() {
                      final next = _detailFraction - (d.delta.dx / totalWidth);
                      _detailFraction = next.clamp(0.28, 0.55);
                    });
                  },
                  child: Container(
                    width: 8,
                    color: ScholarBirdColors.surfaceSubtle,
                    child: const Center(
                      child: SizedBox(
                        width: 2,
                        height: 36,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: ScholarBirdColors.border,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: detailWidth,
              child: Material(
                color: ScholarBirdColors.surface,
                child: detail,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Destination entry used by [ScholarBirdAdaptiveShell].
class ScholarBirdNavDestination {
  const ScholarBirdNavDestination({
    required this.id,
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.badge,
    this.shortcutHint,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final String? badge;
  final String? shortcutHint;
}

/// Shared 5-tab bottom navigation bar (`Home`, `Discover`, `AI`, `Community`,
/// `Profile`) used consistently across Mobile and compact Web shells.
class ScholarBirdStudentBottomNavBar extends StatelessWidget {
  const ScholarBirdStudentBottomNavBar({
    super.key,
    required this.currentSectionIndex,
    required this.onSelectSection,
  });

  /// Maps bottom bar slots `[0..4]` to shell section indices `[0..6]`.
  static const List<int> sectionIndices = <int>[0, 1, 4, 3, 6];

  final int currentSectionIndex;
  final ValueChanged<int> onSelectSection;

  @override
  Widget build(BuildContext context) {
    final navBarPos = sectionIndices.indexOf(currentSectionIndex);
    final isBottomTab = navBarPos != -1;
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ScholarBirdColors.border)),
      ),
      child: NavigationBar(
        selectedIndex: isBottomTab ? navBarPos : 0,
        indicatorColor:
            isBottomTab ? ScholarBirdColors.primarySoft : Colors.transparent,
        onDestinationSelected: (idx) => onSelectSection(sectionIndices[idx]),
        destinations: const <NavigationDestination>[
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
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum_rounded),
            label: 'Community',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

/// Clean Blue & White responsive navigation shell shared by mobile, web, and
/// desktop entry apps. Supports collapsible sidebar and keyboard focus.
class ScholarBirdAdaptiveShell extends StatefulWidget {
  const ScholarBirdAdaptiveShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.body,
    this.title = 'ScholarBird',
    this.subtitle,
    this.headerTitle,
    this.trailingActions = const <Widget>[],
    this.useSidebarOnWide = true,
    this.drawerHeader,
    this.drawerFooter,
    this.sidebarCollapsed = false,
    this.onToggleSidebar,
    this.onLogoTap,
  });

  final List<ScholarBirdNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget body;
  final String title;
  final String? subtitle;
  final String? headerTitle;
  final List<Widget> trailingActions;
  final bool useSidebarOnWide;
  final Widget? drawerHeader;
  final Widget? drawerFooter;
  final bool sidebarCollapsed;
  final VoidCallback? onToggleSidebar;
  final VoidCallback? onLogoTap;

  @override
  State<ScholarBirdAdaptiveShell> createState() =>
      _ScholarBirdAdaptiveShellState();
}

class _ScholarBirdAdaptiveShellState extends State<ScholarBirdAdaptiveShell> {
  late bool _collapsed = widget.sidebarCollapsed;

  @override
  void didUpdateWidget(covariant ScholarBirdAdaptiveShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sidebarCollapsed != widget.sidebarCollapsed) {
      _collapsed = widget.sidebarCollapsed;
    }
  }

  void _toggleSidebar() {
    if (widget.onToggleSidebar != null) {
      widget.onToggleSidebar!();
    } else {
      setState(() => _collapsed = !_collapsed);
    }
  }

  void _goHome() {
    if (widget.onLogoTap != null) {
      widget.onLogoTap!();
    } else if (widget.destinations.isNotEmpty) {
      widget.onSelect(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide =
        widget.useSidebarOnWide && ScholarBirdBreakpoints.isWide(context);
    if (isWide) {
      return Scaffold(
        backgroundColor: ScholarBirdColors.background,
        body: Row(
          children: [
            _DesktopSidebar(
              title: widget.title,
              subtitle: widget.subtitle,
              destinations: widget.destinations,
              selectedIndex: widget.selectedIndex,
              onSelect: widget.onSelect,
              collapsed: _collapsed,
              onToggleCollapse: _toggleSidebar,
              onLogoTap: _goHome,
              header: widget.drawerHeader,
              footer: widget.drawerFooter,
            ),
            const VerticalDivider(width: 1, color: ScholarBirdColors.border),
            Expanded(
              child: Column(
                children: [
                  _TopHeaderBar(
                    title: widget.headerTitle ??
                        widget.destinations[widget.selectedIndex].label,
                    actions: widget.trailingActions,
                  ),
                  const Divider(height: 1, color: ScholarBirdColors.border),
                  Expanded(child: widget.body),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(
        title: Tooltip(
          message: 'Go to Home',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _goHome,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ScholarBirdLogo(size: 28),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      widget.destinations[widget.selectedIndex].label,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: widget.trailingActions,
      ),
      drawer: Drawer(
        backgroundColor: Colors.white,
        child: SafeArea(
          child: Column(
            children: [
              widget.drawerHeader ??
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      _goHome();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          const ScholarBirdLogo(size: 34),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(widget.title, style: AppText.title),
                                if (widget.subtitle != null)
                                  Text(widget.subtitle!,
                                      style: AppText.caption),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: widget.destinations.length,
                  itemBuilder: (ctx, idx) {
                    final dest = widget.destinations[idx];
                    final selected = idx == widget.selectedIndex;
                    return ListTile(
                      selected: selected,
                      selectedColor: ScholarBirdColors.primaryDark,
                      selectedTileColor: ScholarBirdColors.primarySoft,
                      leading: Icon(
                        selected ? (dest.selectedIcon ?? dest.icon) : dest.icon,
                      ),
                      title: Text(dest.label),
                      trailing: dest.badge == null
                          ? null
                          : _PillBadge(label: dest.badge!),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.onSelect(idx);
                      },
                    );
                  },
                ),
              ),
              if (widget.drawerFooter != null) ...[
                const Divider(height: 1),
                widget.drawerFooter!,
              ],
            ],
          ),
        ),
      ),
      body: widget.body,
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.title,
    required this.subtitle,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onLogoTap,
    this.header,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final List<ScholarBirdNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback onLogoTap;
  final Widget? header;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: collapsed ? 76 : 252,
      color: Colors.white,
      child: SafeArea(
        child: FocusTraversalGroup(
          child: Column(
            children: [
              header ??
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: collapsed
                        ? Center(
                            child: Tooltip(
                              message: 'Go to Home',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: onLogoTap,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: ScholarBirdLogo(size: 34),
                                ),
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Tooltip(
                                    message: 'Go to Home',
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: onLogoTap,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            const ScholarBirdLogo(size: 32),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    title,
                                                    style: AppText.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  if (subtitle != null)
                                                    Text(
                                                      subtitle!,
                                                      style: AppText.caption,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Collapse sidebar',
                                  icon: const Icon(
                                    Icons.menu_open_rounded,
                                    size: 20,
                                  ),
                                  onPressed: onToggleCollapse,
                                ),
                              ],
                            ),
                          ),
                  ),
              const Divider(height: 1, color: ScholarBirdColors.border),
              if (collapsed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                  child: Center(
                    child: IconButton(
                      tooltip: 'Expand sidebar',
                      icon: const Icon(Icons.menu_rounded, size: 20),
                      onPressed: onToggleCollapse,
                    ),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    collapsed ? 6 : 12,
                    10,
                    12,
                  ),
                  itemCount: destinations.length,
                  itemBuilder: (_, idx) {
                    final dest = destinations[idx];
                    final selected = idx == selectedIndex;
                    final tile = Semantics(
                      button: true,
                      selected: selected,
                      label: dest.shortcutHint == null
                          ? dest.label
                          : '${dest.label} (${dest.shortcutHint})',
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => onSelect(idx),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 46),
                            padding: EdgeInsets.symmetric(
                              horizontal: collapsed ? 0 : 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? ScholarBirdColors.primarySoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: selected
                                  ? Border.all(
                                      color: ScholarBirdColors.primary
                                          .withValues(alpha: 0.25),
                                    )
                                  : null,
                            ),
                            child: collapsed
                                ? Center(
                                    child: Icon(
                                      selected
                                          ? (dest.selectedIcon ?? dest.icon)
                                          : dest.icon,
                                      size: 20,
                                      color: selected
                                          ? ScholarBirdColors.primaryDark
                                          : ScholarBirdColors.body,
                                    ),
                                  )
                                : Row(
                                    children: [
                                      Icon(
                                        selected
                                            ? (dest.selectedIcon ?? dest.icon)
                                            : dest.icon,
                                        size: 20,
                                        color: selected
                                            ? ScholarBirdColors.primaryDark
                                            : ScholarBirdColors.body,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          dest.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: selected
                                                ? ScholarBirdColors.primaryDark
                                                : ScholarBirdColors.ink,
                                          ),
                                        ),
                                      ),
                                      if (dest.badge != null)
                                        _PillBadge(label: dest.badge!)
                                      else if (dest.shortcutHint != null)
                                        Text(
                                          dest.shortcutHint!,
                                          style: AppText.caption.copyWith(
                                            fontSize: 11,
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    );
                    if (collapsed || dest.shortcutHint != null) {
                      return Tooltip(
                        message: dest.shortcutHint == null
                            ? dest.label
                            : '${dest.label} (${dest.shortcutHint})',
                        child: tile,
                      );
                    }
                    return tile;
                  },
                ),
              ),
              if (footer != null && !collapsed) ...[
                const Divider(height: 1, color: ScholarBirdColors.border),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopHeaderBar extends StatelessWidget {
  const _TopHeaderBar({
    required this.title,
    required this.actions,
  });

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Container(
        height: 64,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: AppText.headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            ...actions,
          ],
        ),
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
      ),
    );
  }
}

/// Lazily builds tab children on first visit and preserves state across switches
/// so Firestore streams are never torn down and re-subscribed per tab change.
class ScholarBirdLazyIndexedStack extends StatefulWidget {
  const ScholarBirdLazyIndexedStack({
    super.key,
    required this.index,
    required this.builders,
  });

  final int index;
  final List<WidgetBuilder> builders;

  @override
  State<ScholarBirdLazyIndexedStack> createState() =>
      _ScholarBirdLazyIndexedStackState();
}

class _ScholarBirdLazyIndexedStackState
    extends State<ScholarBirdLazyIndexedStack> {
  late List<bool> _activated;

  @override
  void initState() {
    super.initState();
    _activated = List<bool>.generate(
      widget.builders.length,
      (i) => i == widget.index,
    );
  }

  @override
  void didUpdateWidget(covariant ScholarBirdLazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.builders.length != _activated.length) {
      final resized = List<bool>.filled(widget.builders.length, false);
      for (var i = 0; i < resized.length && i < _activated.length; i++) {
        resized[i] = _activated[i];
      }
      _activated = resized;
    }
    if (widget.index >= 0 && widget.index < _activated.length) {
      _activated[widget.index] = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.builders.length; i++)
          _activated[i]
              ? KeyedSubtree(
                  key: ValueKey<int>(i),
                  child: widget.builders[i](context),
                )
              : const SizedBox.shrink(),
      ],
    );
  }
}
