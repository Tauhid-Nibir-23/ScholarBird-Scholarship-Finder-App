/// Admin Moderator Management page.
///
/// Lists every user whose `role` is `moderator` (mirrored via
/// `isModerator: true`) and lets the admin:
///
///   - search by name / email
///   - filter by status (active / suspended)
///   - sort by newest, name, or last login
///   - promote a new moderator by email
///   - suspend / reinstate an existing moderator
///   - demote a moderator back to a regular user
///   - promote a moderator to admin
///
/// All writes go through [ModeratorManagementService]. Firestore
/// rules are expected to gate these writes to admin callers.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/scholarbird_theme.dart';
import 'admin_ui.dart';
import 'services/moderator_management_service.dart';
import 'widgets/admin_badge.dart';
import 'widgets/admin_data_table.dart';
import 'widgets/admin_dialogs.dart';
import 'widgets/admin_empty_state.dart';
import 'widgets/admin_section.dart';
import 'widgets/admin_search_bar.dart';
import 'widgets/admin_stat_card.dart';

class ModeratorManagementPage extends StatefulWidget {
  const ModeratorManagementPage({super.key});

  @override
  State<ModeratorManagementPage> createState() =>
      _ModeratorManagementPageState();
}

class _ModeratorManagementPageState extends State<ModeratorManagementPage> {
  final ModeratorManagementService _service =
      ModeratorManagementService.instance;

  String _query = '';
  ModeratorStatusFilter _statusFilter = ModeratorStatusFilter.all;
  ModeratorSort _sort = ModeratorSort.newest;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? Theme.of(context).colorScheme.surface : Colors.white;

    return Scaffold(
      backgroundColor: bg,
      body: StreamBuilder<List<ModeratorRow>>(
        stream: _service.watchModerators(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(ScholarBirdSpacing.large),
                child: Text(
                  'Could not load moderators: ${snapshot.error}',
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: AdminLoadingSkeleton(itemCount: 6, itemHeight: 72),
            );
          }

          final rows = snapshot.data ?? const <ModeratorRow>[];
          final filtered = _applyFilters(rows);
          final activeCount = rows.where((r) => !r.suspended).length;
          final suspendedCount = rows.length - activeCount;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(ScholarBirdSpacing.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdminPageHeader(
                  title: 'Moderator management',
                  subtitle:
                      '${rows.length} moderator${rows.length == 1 ? '' : 's'} • $activeCount active • $suspendedCount suspended',
                  actions: [
                    FilledButton.icon(
                      onPressed: _showAddModeratorDialog,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Add moderator'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AdminPalette.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                AdminStatGrid(
                  children: [
                    AdminStatCard(
                      label: 'Total moderators',
                      value: rows.length.toString(),
                      icon: Icons.shield_outlined,
                      iconColor: AdminPalette.primary,
                    ),
                    AdminStatCard(
                      label: 'Active',
                      value: activeCount.toString(),
                      icon: Icons.check_circle_outline,
                      iconColor: const Color(0xFF16A34A),
                    ),
                    AdminStatCard(
                      label: 'Suspended',
                      value: suspendedCount.toString(),
                      icon: Icons.pause_circle_outline,
                      iconColor: const Color(0xFFDC2626),
                    ),
                    AdminStatCard(
                      label: 'Newest (last 30 days)',
                      value: _recentCount(rows).toString(),
                      icon: Icons.fiber_new_outlined,
                      iconColor: const Color(0xFF2563EB),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                AdminSection(
                  title: 'All moderators',
                  subtitle: 'Manage role assignments and suspensions.',
                  icon: Icons.shield_outlined,
                  action: PopupMenuButton<ModeratorSort>(
                    tooltip: 'Sort',
                    icon: const Icon(Icons.sort, color: AdminPalette.body),
                    onSelected: (v) => setState(() => _sort = v),
                    itemBuilder: (_) => [
                      for (final s in ModeratorSort.values)
                        PopupMenuItem(
                          value: s,
                          child: Row(
                            children: [
                              Icon(
                                _sort == s
                                    ? Icons.check
                                    : Icons.radio_button_unchecked,
                                size: 16,
                                color: AdminPalette.body,
                              ),
                              const SizedBox(width: 8),
                              Text(_sortLabel(s)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AdminSearchBar(
                        onChanged: (v) => setState(() => _query = v.trim()),
                        hasActiveFilters: _statusFilter !=
                            ModeratorStatusFilter.all,
                        onFilterTap: _showFiltersSheet,
                        hintText: 'Search moderators by name or email',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final f in ModeratorStatusFilter.values)
                            ChoiceChip(
                              label: Text(_statusFilterLabel(f)),
                              selected: _statusFilter == f,
                              onSelected: (_) =>
                                  setState(() => _statusFilter = f),
                              selectedColor: AdminPalette.primary
                                  .withValues(alpha: 0.15),
                              labelStyle: TextStyle(
                                color: _statusFilter == f
                                    ? AdminPalette.primary
                                    : AdminPalette.body,
                                fontWeight: FontWeight.w600,
                              ),
                              side: BorderSide(
                                color: _statusFilter == f
                                    ? AdminPalette.primary
                                    : const Color(0xFFE5E7EB),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      AdminDataTable<ModeratorRow>(
                        columns: const [
                          AdminTableColumn(label: 'Name'),
                          AdminTableColumn(label: 'Email'),
                          AdminTableColumn(label: 'Status'),
                          AdminTableColumn(label: 'Moderator since'),
                          AdminTableColumn(label: 'Last login'),
                          AdminTableColumn(label: 'Actions'),
                        ],
                        rows: filtered,
                        emptyMessage: _emptyMessage(),
                        rowBuilder: (m) => [
                          DataCell(_NameCell(row: m)),
                          DataCell(
                            Text(
                              m.email.isEmpty ? '—' : m.email,
                              style: const TextStyle(
                                color: AdminPalette.body,
                              ),
                            ),
                          ),
                          DataCell(_StatusCell(row: m)),
                          DataCell(
                            Text(
                              adminFormatDate(m.moderatorSince),
                              style: const TextStyle(
                                color: AdminPalette.body,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              adminFormatDate(m.lastLogin),
                              style: const TextStyle(
                                color: AdminPalette.body,
                              ),
                            ),
                          ),
                          DataCell(_RowActions(row: m, onAction: _runAction)),
                        ],
                        cardBuilder: (m) => _ModeratorCard(
                          row: m,
                          onAction: _runAction,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------------
  // Filtering / sorting
  // ------------------------------------------------------------------

  List<ModeratorRow> _applyFilters(List<ModeratorRow> rows) {
    final filtered = rows.where((m) {
      if (_statusFilter == ModeratorStatusFilter.active && m.suspended) {
        return false;
      }
      if (_statusFilter == ModeratorStatusFilter.suspended && !m.suspended) {
        return false;
      }
      if (_query.isEmpty) return true;
      final haystack =
          '${m.displayName} ${m.email}'.toLowerCase();
      return haystack.contains(_query.toLowerCase());
    }).toList();

    DateTime? dateOf(ModeratorRow r) {
      switch (_sort) {
        case ModeratorSort.newest:
          return r.moderatorSince;
        case ModeratorSort.lastLogin:
          return r.lastLogin;
        case ModeratorSort.name:
          return null;
      }
    }

    filtered.sort((a, b) {
      switch (_sort) {
        case ModeratorSort.name:
          return a.displayName.toLowerCase().compareTo(
                b.displayName.toLowerCase(),
              );
        case ModeratorSort.newest:
        case ModeratorSort.lastLogin:
          final ad = dateOf(a);
          final bd = dateOf(b);
          if (ad == null && bd == null) return 0;
          if (ad == null) return 1;
          if (bd == null) return -1;
          return bd.compareTo(ad);
      }
    });

    return filtered;
  }

  String _sortLabel(ModeratorSort s) {
    switch (s) {
      case ModeratorSort.newest:
        return 'Newest first';
      case ModeratorSort.name:
        return 'Name (A–Z)';
      case ModeratorSort.lastLogin:
        return 'Last login';
    }
  }

  String _statusFilterLabel(ModeratorStatusFilter f) {
    switch (f) {
      case ModeratorStatusFilter.all:
        return 'All';
      case ModeratorStatusFilter.active:
        return 'Active';
      case ModeratorStatusFilter.suspended:
        return 'Suspended';
    }
  }

  int _recentCount(List<ModeratorRow> rows) {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    return rows.where((r) {
      final since = r.moderatorSince;
      return since != null && since.isAfter(cutoff);
    }).length;
  }

  String _emptyMessage() {
    if (_query.isNotEmpty) {
      return 'No moderators match "$_query".';
    }
    switch (_statusFilter) {
      case ModeratorStatusFilter.all:
        return 'No moderators yet. Use "Add moderator" to promote one.';
      case ModeratorStatusFilter.active:
        return 'No active moderators.';
      case ModeratorStatusFilter.suspended:
        return 'No suspended moderators.';
    }
  }

  // ------------------------------------------------------------------
  // Filters sheet
  // ------------------------------------------------------------------

  void _showFiltersSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Filter moderators',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AdminPalette.heading,
              ),
            ),
            const SizedBox(height: 12),
            for (final f in ModeratorStatusFilter.values)
              RadioListTile<ModeratorStatusFilter>(
                value: f,
                groupValue: _statusFilter,
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _statusFilter = v);
                  Navigator.of(ctx).pop();
                },
                title: Text(_statusFilterLabel(f)),
                activeColor: AdminPalette.primary,
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Add moderator dialog
  // ------------------------------------------------------------------

  Future<void> _showAddModeratorDialog() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Text('Add moderator'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the email of the user you want to promote. '
              'They must already have a ScholarBird account.',
              style: TextStyle(fontSize: 13, color: AdminPalette.body),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Promote'),
          ),
        ],
      ),
    );

    controller.dispose();
    if (result == null || result.isEmpty || !mounted) return;
    await _runAdd(result);
  }

  Future<void> _runAdd(String email) async {
    try {
      final uid = await _service.addModeratorByEmail(email);
      if (!mounted) return;
      if (uid == null) {
        AdminDialogs.error(
          context,
          'No ScholarBird account found for "$email".',
        );
        return;
      }
      AdminDialogs.success(context, 'Moderator promoted successfully.');
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Could not promote: $e');
    }
  }

  // ------------------------------------------------------------------
  // Row actions
  // ------------------------------------------------------------------

  Future<void> _runAction(_RowAction action, ModeratorRow row) async {
    switch (action) {
      case _RowAction.suspend:
        await _confirmSuspend(row);
        break;
      case _RowAction.reinstate:
        await _confirmReinstate(row);
        break;
      case _RowAction.demote:
        await _confirmDemote(row);
        break;
      case _RowAction.promoteAdmin:
        await _confirmPromoteAdmin(row);
        break;
      case _RowAction.copyEmail:
        await _copyEmail(row);
        break;
    }
  }

  Future<void> _confirmSuspend(ModeratorRow row) async {
    final ok = await AdminDialogs.confirm(
      context: context,
      title: 'Suspend ${row.displayName}?',
      message:
          'Suspended moderators cannot take any new moderation actions. '
          'Their existing data is preserved.',
      confirmLabel: 'Suspend',
    );
    if (!ok) return;
    try {
      await _service.suspend(row.id);
      if (!mounted) return;
      AdminDialogs.success(context, 'Moderator suspended.');
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Could not suspend: $e');
    }
  }

  Future<void> _confirmReinstate(ModeratorRow row) async {
    final ok = await AdminDialogs.confirm(
      context: context,
      title: 'Reinstate ${row.displayName}?',
      message: 'The moderator will regain access to all moderation tools.',
      confirmLabel: 'Reinstate',
      destructive: false,
    );
    if (!ok) return;
    try {
      await _service.reinstate(row.id);
      if (!mounted) return;
      AdminDialogs.success(context, 'Moderator reinstated.');
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Could not reinstate: $e');
    }
  }

  Future<void> _confirmDemote(ModeratorRow row) async {
    final ok = await AdminDialogs.confirm(
      context: context,
      title: 'Demote ${row.displayName}?',
      message:
          'They will be reverted to a regular user. '
          'You can promote them again later.',
      confirmLabel: 'Demote to user',
    );
    if (!ok) return;
    try {
      await _service.demoteToUser(row.id);
      if (!mounted) return;
      AdminDialogs.success(context, 'Demoted to regular user.');
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Could not demote: $e');
    }
  }

  Future<void> _confirmPromoteAdmin(ModeratorRow row) async {
    final ok = await AdminDialogs.confirm(
      context: context,
      title: 'Promote ${row.displayName} to admin?',
      message:
          'Admins have full access to the admin dashboard. '
          'This is reversible from the Users page.',
      confirmLabel: 'Promote to admin',
      destructive: false,
    );
    if (!ok) return;
    try {
      await _service.promoteToAdmin(row.id);
      if (!mounted) return;
      AdminDialogs.success(context, 'Promoted to admin.');
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Could not promote: $e');
    }
  }

  Future<void> _copyEmail(ModeratorRow row) async {
    if (row.email.isEmpty) {
      AdminDialogs.error(context, 'No email to copy.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: row.email));
    if (!mounted) return;
    AdminDialogs.success(context, 'Email copied to clipboard');
  }
}

// ----------------------------------------------------------------------
// Supporting widgets
// ----------------------------------------------------------------------

enum _RowAction { suspend, reinstate, demote, promoteAdmin, copyEmail }

class _NameCell extends StatelessWidget {
  const _NameCell({required this.row});
  final ModeratorRow row;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = row.data['photoUrl']?.toString().isNotEmpty ?? false;
    final photo = hasPhoto ? row.data['photoUrl'].toString() : null;
    return Row(
      children: [
        _Avatar(name: row.displayName, photoUrl: photo),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.displayName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AdminPalette.heading,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              if (row.data['country']?.toString().isNotEmpty ?? false)
                Text(
                  row.data['country'].toString(),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AdminPalette.body,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusCell extends StatelessWidget {
  const _StatusCell({required this.row});
  final ModeratorRow row;

  @override
  Widget build(BuildContext context) {
    if (row.suspended) {
      return const AdminBadge(
        label: 'Suspended',
        color: Color(0xFFDC2626),
        icon: Icons.pause_circle_outline,
      );
    }
    return const AdminBadge(
      label: 'Active',
      color: Color(0xFF16A34A),
      icon: Icons.check_circle_outline,
    );
  }
}

class _RowActions extends StatelessWidget {
  const _RowActions({required this.row, required this.onAction});
  final ModeratorRow row;
  final Future<void> Function(_RowAction, ModeratorRow) onAction;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_RowAction>(
      tooltip: 'Actions',
      onSelected: (a) => onAction(a, row),
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: _RowAction.copyEmail,
          child: ListTile(
            leading: Icon(Icons.copy_all_outlined),
            title: Text('Copy email'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const PopupMenuDivider(),
        if (row.suspended)
          const PopupMenuItem(
            value: _RowAction.reinstate,
            child: ListTile(
              leading: Icon(Icons.play_circle_outline,
                  color: Color(0xFF16A34A)),
              title: Text('Reinstate'),
              dense: true,
              contentPadding: EdgeInsets.zero,
            ),
          )
        else
          const PopupMenuItem(
            value: _RowAction.suspend,
            child: ListTile(
              leading: Icon(Icons.pause_circle_outline,
                  color: Color(0xFFDC2626)),
              title: Text('Suspend'),
              dense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        const PopupMenuItem(
          value: _RowAction.promoteAdmin,
          child: ListTile(
            leading: Icon(Icons.workspace_premium,
                color: Color(0xFF2563EB)),
            title: Text('Promote to admin'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _RowAction.demote,
          child: ListTile(
            leading: Icon(Icons.person_off_outlined,
                color: Color(0xFFDC2626)),
            title: Text('Demote to user'),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

class _ModeratorCard extends StatelessWidget {
  const _ModeratorCard({required this.row, required this.onAction});
  final ModeratorRow row;
  final Future<void> Function(_RowAction, ModeratorRow) onAction;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = row.data['photoUrl']?.toString().isNotEmpty ?? false;
    final photo = hasPhoto ? row.data['photoUrl'].toString() : null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Avatar(name: row.displayName, photoUrl: photo, radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.displayName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AdminPalette.heading,
                      ),
                    ),
                    if (row.email.isNotEmpty)
                      Text(
                        row.email,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AdminPalette.body,
                        ),
                      ),
                  ],
                ),
              ),
              _StatusCell(row: row),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _meta(Icons.event_available_outlined,
                  'Moderator since', adminFormatDate(row.moderatorSince)),
              _meta(Icons.login, 'Last login',
                  adminFormatDate(row.lastLogin)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (row.suspended)
                FilledButton.tonalIcon(
                  onPressed: () => onAction(_RowAction.reinstate, row),
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('Reinstate'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        const Color(0xFF16A34A).withValues(alpha: 0.12),
                    foregroundColor: const Color(0xFF16A34A),
                  ),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: () => onAction(_RowAction.suspend, row),
                  icon: const Icon(Icons.pause_circle_outline),
                  label: const Text('Suspend'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        const Color(0xFFDC2626).withValues(alpha: 0.12),
                    foregroundColor: const Color(0xFFDC2626),
                  ),
                ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => onAction(_RowAction.demote, row),
                icon: const Icon(Icons.person_off_outlined),
                label: const Text('Demote'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AdminPalette.body),
        const SizedBox(width: 4),
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 12,
            color: AdminPalette.body,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AdminPalette.heading,
          ),
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.photoUrl, this.radius = 20});
  final String name;
  final String? photoUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final hasPhoto = photoUrl != null && photoUrl!.isNotEmpty;
    final initial =
        name.trim().isEmpty ? 'M' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: hasPhoto
            ? null
            : const LinearGradient(
                colors: [AdminPalette.primary, AdminPalette.primaryDark],
              ),
        color: hasPhoto ? AdminPalette.primary.withValues(alpha: 0.12) : null,
      ),
      child: hasPhoto
          ? Image.network(
              photoUrl!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Text(
                initial,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: radius * .8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : Text(
              initial,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * .8,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
  }
}
