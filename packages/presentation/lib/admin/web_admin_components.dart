import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

bool isUserProAccount(UserProfile u) {
  if (u.subscriptionStatus.trim().toLowerCase() != 'premium') {
    return false;
  }
  final exp = u.subscriptionExpiry;
  return exp == null || exp.isAfter(DateTime.now());
}

String formatAdminDate(DateTime? dt, {String fallback = 'Date unavailable'}) {
  if (dt == null) return fallback;
  return DateFormat('dd MMM yyyy').format(dt.toLocal());
}

String initialsForName(String name, {String fallback = 'U'}) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return fallback;
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

/// Shared left-side portrait widget for Web Admin User & Applicant cards.
class WebAdminPersonAvatar extends StatelessWidget {
  const WebAdminPersonAvatar({
    super.key,
    required this.name,
    this.photoUrl = '',
    this.size = 104,
    this.isPro = false,
    this.isSuspended = false,
  });

  final String name;
  final String photoUrl;
  final double size;
  final bool isPro;
  final bool isSuspended;

  @override
  Widget build(BuildContext context) {
    final trimmedUrl = photoUrl.trim();
    final initials = initialsForName(name);
    final ringColor = isSuspended
        ? AppColors.danger
        : isPro
            ? AppColors.success
            : ScholarBirdColors.primary;

    Widget fallbackBox() {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isSuspended
                ? <Color>[const Color(0xFFFEE2E2), const Color(0xFFFECACA)]
                : const <Color>[
                    ScholarBirdColors.primarySoft,
                    Color(0xFFDBEAFE),
                  ],
          ),
        ),
        child: Center(
          child: Text(
            initials,
            style: TextStyle(
              fontSize: size * 0.32,
              fontWeight: FontWeight.w800,
              color: isSuspended
                  ? AppColors.danger
                  : ScholarBirdColors.primaryDark,
            ),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: ringColor.withValues(alpha: 0.45),
              width: 1.6,
            ),
            color: ScholarBirdColors.surface,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: trimmedUrl.isNotEmpty
                ? Image.network(
                    trimmedUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallbackBox(),
                    loadingBuilder: (_, child, progress) =>
                        progress == null ? child : fallbackBox(),
                  )
                : fallbackBox(),
          ),
        ),
        if (isPro || isSuspended)
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: isSuspended ? AppColors.danger : AppColors.success,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: AppShadows.soft,
              ),
              child: Icon(
                isSuspended
                    ? Icons.block_rounded
                    : Icons.workspace_premium_rounded,
                size: 13,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}

class WebAdminInfoPill extends StatelessWidget {
  const WebAdminInfoPill({
    super.key,
    required this.icon,
    required this.label,
    this.color = ScholarBirdColors.ink,
    this.background = ScholarBirdColors.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ScholarBirdColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class WebAdminFilterChip extends StatelessWidget {
  const WebAdminFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(count == null ? label : '$label ($count)'),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: ScholarBirdColors.primarySoft,
      checkmarkColor: ScholarBirdColors.primaryDark,
      backgroundColor: ScholarBirdColors.background,
      side: BorderSide(
        color: selected ? ScholarBirdColors.primary : ScholarBirdColors.border,
      ),
      labelStyle: AppText.caption.copyWith(
        color: selected
            ? ScholarBirdColors.primaryDark
            : ScholarBirdColors.body,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      ),
    );
  }
}

class WebAdminDetailField extends StatelessWidget {
  const WebAdminDetailField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: ScholarBirdColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ScholarBirdColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: ScholarBirdColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(fontSize: 11),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
