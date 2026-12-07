import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:url_launcher/url_launcher.dart';

import '../subscription/payment_checkout_dialog.dart';
import '../subscription/subscription_views.dart';

Future<void> _launchMentorWhatsApp(
  BuildContext context,
  String rawPhone,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final digits = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('WhatsApp contact is not listed.')),
    );
    return;
  }
  final ok = await launchUrl(
    Uri.parse('https://wa.me/$digits'),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open WhatsApp.')),
    );
  }
}

Future<void> _launchMentorEmail(
  BuildContext context,
  String email, {
  String subject = 'Mentorship inquiry from ScholarBird',
  bool copyOnFailure = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final clean = email.trim();
  if (clean.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Email address is not listed.')),
    );
    return;
  }
  try {
    final ok = await launchUrl(
      Uri(
        scheme: 'mailto',
        path: clean,
        query: 'subject=$subject',
      ),
    );
    if (!ok && context.mounted) {
      if (copyOnFailure) {
        await Clipboard.setData(ClipboardData(text: clean));
        if (!context.mounted) {
          return;
        }
        messenger.showSnackBar(
          const SnackBar(
            content: Text('No email app — email copied to clipboard.'),
          ),
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open email client.')),
        );
      }
    }
  } on Exception catch (_) {
    if (copyOnFailure) {
      await Clipboard.setData(ClipboardData(text: clean));
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('$clean copied to clipboard')),
        );
      }
    } else if (context.mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open email client.')),
      );
    }
  }
}

Future<void> _launchMentorCall(BuildContext context, String rawPhone) async {
  final messenger = ScaffoldMessenger.of(context);
  final clean = rawPhone.replaceAll(RegExp(r'\s+'), '');
  if (clean.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Phone number is not listed.')),
    );
    return;
  }
  final ok = await launchUrl(Uri(scheme: 'tel', path: clean));
  if (!ok && context.mounted) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No dialer available on this device.')),
    );
  }
}

class _MentorHubFilters {
  const _MentorHubFilters({
    this.country,
    this.expertise,
    this.language,
    this.maxHourlyPrice,
  });

  final String? country;
  final String? expertise;
  final String? language;
  final double? maxHourlyPrice;

  int get activeCount => <Object?>[
        country,
        expertise,
        language,
        maxHourlyPrice,
      ].where((v) => v != null).length;

  bool get isEmpty => activeCount == 0;
}

class MentorMarketplaceView extends StatefulWidget {
  const MentorMarketplaceView({super.key});

  @override
  State<MentorMarketplaceView> createState() => _MentorMarketplaceViewState();
}

class _MentorMarketplaceViewState extends State<MentorMarketplaceView> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _MentorHubFilters _filters = const _MentorHubFilters();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MentorProfile> _applyFilters(List<MentorProfile> source) {
    final q = _query.trim().toLowerCase();
    return source.where((m) {
      if (m.disabled) {
        return false;
      }
      if (_filters.country != null && m.country != _filters.country) {
        return false;
      }
      if (_filters.expertise != null &&
          !m.expertise.contains(_filters.expertise)) {
        return false;
      }
      if (_filters.language != null &&
          !m.languages.contains(_filters.language)) {
        return false;
      }
      if (_filters.maxHourlyPrice != null &&
          m.hourlyPrice > _filters.maxHourlyPrice!) {
        return false;
      }
      if (q.isEmpty) {
        return true;
      }
      return m.name.toLowerCase().contains(q) ||
          m.designation.toLowerCase().contains(q) ||
          m.university.toLowerCase().contains(q) ||
          m.country.toLowerCase().contains(q) ||
          m.bio.toLowerCase().contains(q) ||
          m.expertise.any((e) => e.toLowerCase().contains(q)) ||
          m.languages.any((l) => l.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> _openFilterDialog(List<MentorProfile> allMentors) async {
    final countries = <String>{
      for (final m in allMentors)
        if (m.country.trim().isNotEmpty) m.country.trim(),
    }.toList()
      ..sort();
    final expertise = <String>{
      for (final m in allMentors) ...m.expertise,
    }.toList()
      ..sort();
    final languages = <String>{
      for (final m in allMentors) ...m.languages,
    }.toList()
      ..sort();

    var ceiling = 100.0;
    for (final m in allMentors) {
      if (m.hourlyPrice > ceiling) {
        ceiling = m.hourlyPrice.ceilToDouble();
      }
    }

    var draftCountry = _filters.country;
    var draftExpertise = _filters.expertise;
    var draftLanguage = _filters.language;
    var draftMaxPrice = _filters.maxHourlyPrice;

    final applied = await showDialog<_MentorHubFilters>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (_, setModalState) => AlertDialog(
          title: const Text('Filter Mentors'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (countries.isNotEmpty) ...[
                    const Text('Country', style: AppText.label),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: countries
                          .map(
                            (c) => ChoiceChip(
                              label: Text(c),
                              selected: draftCountry == c,
                              onSelected: (selected) => setModalState(
                                () => draftCountry = selected ? c : null,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (expertise.isNotEmpty) ...[
                    const Text('Expertise', style: AppText.label),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: expertise
                          .map(
                            (e) => ChoiceChip(
                              label: Text(e),
                              selected: draftExpertise == e,
                              onSelected: (selected) => setModalState(
                                () => draftExpertise = selected ? e : null,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (languages.isNotEmpty) ...[
                    const Text('Languages', style: AppText.label),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: languages
                          .map(
                            (l) => ChoiceChip(
                              label: Text(l),
                              selected: draftLanguage == l,
                              onSelected: (selected) => setModalState(
                                () => draftLanguage = selected ? l : null,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Max Hourly Price', style: AppText.label),
                      Text(
                        draftMaxPrice == null
                            ? 'Any'
                            : 'Up to ${draftMaxPrice!.toStringAsFixed(0)}/hr',
                        style: AppText.caption.copyWith(
                          color: ScholarBirdColors.primaryDark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: (draftMaxPrice ?? ceiling).clamp(0, ceiling),
                    max: ceiling,
                    divisions: 10,
                    onChanged: (v) => setModalState(
                      () => draftMaxPrice = v >= ceiling ? null : v,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(
                const _MentorHubFilters(),
              ),
              child: const Text('Reset'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogCtx).pop(
                _MentorHubFilters(
                  country: draftCountry,
                  expertise: draftExpertise,
                  language: draftLanguage,
                  maxHourlyPrice: draftMaxPrice,
                ),
              ),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (applied != null && mounted) {
      setState(() => _filters = applied);
    }
  }

  void _openDetails(MentorProfile mentor) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MentorDetailView(mentor: mentor),
      ),
    );
  }

  void _openReferencePoint() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const FacultyReferencePointView(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;
    final textScale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _MentorHubBanner(onOpenReferencePoint: _openReferencePoint),
            const SizedBox(height: 14),
            if (uid != null)
              StreamBuilder<List<MentorBooking>>(
                stream: deps.mentorRepository.watchUserBookings(uid),
                builder: (_, bookingSnap) {
                  final bookings = bookingSnap.data ?? const <MentorBooking>[];
                  if (bookings.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('My Bookings', style: AppText.title),
                      const SizedBox(height: 8),
                      ...bookings.map(
                        (b) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text('${b.mentorName} · ${b.packageName}'),
                            subtitle: Text(
                              '${b.status.label} · ${b.currency} ${b.price.toStringAsFixed(0)} (Fee: ${b.platformFee.toStringAsFixed(2)})',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (b.status ==
                                        MentorBookingStatus.pendingPayment &&
                                    deps.paymentGateway?.isConfigured == true)
                                  TextButton(
                                    onPressed: () => runSslCommerzCheckoutFlow(
                                      context,
                                      category:
                                          PaidServiceCategory.mentorMarketplace,
                                      referenceId: b.id,
                                      expectedAmountBdt: b.price,
                                      itemTitle:
                                          '${b.mentorName} · ${b.packageName}',
                                    ),
                                    child: const Text('Pay'),
                                  ),
                                if (b.status ==
                                        MentorBookingStatus.pendingPayment ||
                                    b.status == MentorBookingStatus.confirmed)
                                  TextButton(
                                    onPressed: () => deps.mentorRepository
                                        .updateBookingStatus(
                                      b.id,
                                      MentorBookingStatus.cancelled,
                                    ),
                                    child: const Text('Cancel'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  );
                },
              ),
            StreamBuilder<List<MentorProfile>>(
              stream: deps.mentorRepository.watchMentors(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Unable to load mentors right now.'),
                    ),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                final mentors = snap.data ?? const <MentorProfile>[];
                if (mentors.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        'No mentors are currently published in Mentor Hub.',
                      ),
                    ),
                  );
                }

                final filtered = _applyFilters(mentors);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (v) => setState(() => _query = v),
                            decoration: InputDecoration(
                              hintText: 'Search by name, university…',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: ScholarBirdColors.primary,
                              ),
                              suffixIcon: _query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _query = '');
                                      },
                                    ),
                              filled: true,
                              fillColor: ScholarBirdColors.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: ScholarBirdColors.border,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: ScholarBirdColors.border,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: ScholarBirdColors.primary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _HubFilterButton(
                          activeCount: _filters.activeCount,
                          onTap: () => _openFilterDialog(mentors),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Text('Mentors', style: AppText.title),
                        const SizedBox(width: 8),
                        Text(
                          '(${filtered.length})',
                          style: AppText.caption,
                        ),
                        const Spacer(),
                        if (!_filters.isEmpty || _query.isNotEmpty)
                          TextButton.icon(
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _query = '';
                                _filters = const _MentorHubFilters();
                              });
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Reset'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.person_search_rounded,
                                size: 44,
                                color: ScholarBirdColors.primary,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'No mentors match your search or filters.',
                                style: AppText.label,
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _query = '';
                                    _filters = const _MentorHubFilters();
                                  });
                                },
                                child: const Text('Clear Filters'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (_, constraints) {
                          final maxCols = filtered.length == 1 &&
                                  constraints.maxWidth >= 680
                              ? 2
                              : 3;
                          final cols = ScholarBirdBreakpoints.gridColumns(
                            constraints.maxWidth,
                            maxColumns: maxCols,
                          );
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 16,
                              mainAxisExtent: 316 * textScale,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) => _MentorHubCard(
                              mentor: filtered[idx],
                              onViewDetails: () => _openDetails(filtered[idx]),
                            ),
                          );
                        },
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MentorHubBanner extends StatelessWidget {
  const _MentorHubBanner({required this.onOpenReferencePoint});

  final VoidCallback onOpenReferencePoint;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [ScholarBirdColors.primary, ScholarBirdColors.primaryDark],
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: LayoutBuilder(
          builder: (_, constraints) {
            final isWide = constraints.maxWidth >= 520;
            final titleRow = Row(
              children: [
                const CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.school_rounded,
                    color: ScholarBirdColors.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Find your mentor',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Verified scholarship mentors from top universities.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            final refButton = OutlinedButton.icon(
              onPressed: onOpenReferencePoint,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.account_balance_outlined, size: 17),
              label: const Text('Reference Point'),
            );

            if (isWide) {
              return Row(
                children: [
                  Expanded(child: titleRow),
                  const SizedBox(width: 12),
                  refButton,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleRow,
                const SizedBox(height: 12),
                refButton,
              ],
            );
          },
        ),
      );
}

class _HubFilterButton extends StatelessWidget {
  const _HubFilterButton({
    required this.activeCount,
    required this.onTap,
  });

  final int activeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = activeCount > 0;
    return Material(
      color: ScholarBirdColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: active ? ScholarBirdColors.primary : ScholarBirdColors.border,
          width: active ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 18,
                color: active
                    ? ScholarBirdColors.primary
                    : ScholarBirdColors.ink,
              ),
              const SizedBox(width: 6),
              Text(
                active ? 'Filter ($activeCount)' : 'Filter',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: active
                      ? ScholarBirdColors.primary
                      : ScholarBirdColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MentorHubCard extends StatelessWidget {
  const _MentorHubCard({
    required this.mentor,
    required this.onViewDetails,
  });

  final MentorProfile mentor;
  final VoidCallback onViewDetails;

  @override
  Widget build(BuildContext context) {
    final locationParts = <String>[
      if (mentor.university.trim().isNotEmpty) mentor.university.trim(),
      if (mentor.country.trim().isNotEmpty) mentor.country.trim(),
    ];
    final rateText = mentor.hourlyPrice > 0
        ? '${mentor.currency} ${mentor.hourlyPrice.toStringAsFixed(0)}/hr'
        : 'Custom';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onViewDetails,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MentorPortrait(
                    mentorId: mentor.id,
                    name: mentor.name,
                    photoUrl: mentor.profilePhoto ?? '',
                    size: 62,
                    borderRadius: 16,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                mentor.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.title,
                              ),
                            ),
                            if (mentor.verified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                size: 16,
                                color: ScholarBirdColors.primary,
                              ),
                            ],
                          ],
                        ),
                        if (mentor.designation.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            mentor.designation.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption,
                          ),
                        ],
                        if (locationParts.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 13,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  locationParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.caption,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (mentor.premiumOnly) ...[
                    const SizedBox(width: 6),
                    const ScholarBirdStatusBadge(
                      label: 'Pro',
                      tone: ScholarBirdTone.info,
                    ),
                  ],
                ],
              ),
              if (mentor.expertise.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: mentor.expertise
                      .take(3)
                      .map(
                        (tag) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: ScholarBirdColors.primarySoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tag,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: ScholarBirdColors.primaryDark,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                mentor.bio.trim().isEmpty
                    ? 'Available for 1:1 scholarship guidance and application mentoring.'
                    : mentor.bio.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.body,
              ),
              const Spacer(),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _MiniStatPill(
                    icon: Icons.star_rounded,
                    color: const Color(0xFFF59E0B),
                    label: mentor.rating > 0
                        ? '${mentor.rating.toStringAsFixed(1)} (${mentor.totalReviews})'
                        : 'New',
                  ),
                  _MiniStatPill(
                    icon: Icons.emoji_events_outlined,
                    color: ScholarBirdColors.primary,
                    label: mentor.successRate > 0
                        ? '${mentor.successRate}% success'
                        : '—',
                  ),
                  _MiniStatPill(
                    icon: Icons.bolt_outlined,
                    color: ScholarBirdColors.primaryDark,
                    label: mentor.responseTime.trim().isEmpty
                        ? '—'
                        : mentor.responseTime.trim(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _CircleActionIcon(
                    icon: Icons.chat_bubble_outline_rounded,
                    tooltip: 'WhatsApp',
                    onTap: () => _launchMentorWhatsApp(context, mentor.whatsapp),
                  ),
                  const SizedBox(width: 8),
                  _CircleActionIcon(
                    icon: Icons.mail_outline_rounded,
                    tooltip: 'Email',
                    onTap: () => _launchMentorEmail(context, mentor.email),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onViewDetails,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ScholarBirdColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: Text('View Details · $rateText'),
                    ),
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

class _MiniStatPill extends StatelessWidget {
  const _MiniStatPill({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: ScholarBirdColors.background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ScholarBirdColors.ink,
              ),
            ),
          ],
        ),
      );
}

class _CircleActionIcon extends StatelessWidget {
  const _CircleActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ScholarBirdColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(
                color: ScholarBirdColors.primary.withValues(alpha: 0.25),
              ),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: ScholarBirdColors.primary, size: 18),
          ),
        ),
      );
}

class MentorDetailView extends StatefulWidget {
  const MentorDetailView({required this.mentor, super.key});
  final MentorProfile mentor;

  @override
  State<MentorDetailView> createState() => _MentorDetailViewState();
}

class _MentorDetailViewState extends State<MentorDetailView> {
  late final Future<List<MentorPackage>> _packagesFuture;
  bool _initialized = false;
  String? _bookingPackageId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _packagesFuture = ScholarBirdScope.of(context)
          .mentorRepository
          .fetchPackages(widget.mentor.id);
    }
  }

  Future<void> _bookPackage(
    BuildContext context,
    MentorPackage p,
    bool isPremium,
  ) async {
    final deps = ScholarBirdScope.of(context);
    final mentor = widget.mentor;
    if (mentor.premiumOnly && !isPremium) {
      await PremiumGuard.promptUpgrade(
        context,
        feature: const PremiumFeatureUi(
          key: PremiumFeatureKey.premiumBadge,
          title: 'Pro Mentor Access',
          description:
              'Upgrade to ScholarBird Pro to book featured Pro mentors.',
          icon: Icons.workspace_premium,
        ),
      );
      return;
    }
    final uid = deps.authRepository.currentUser?.uid;
    if (uid == null) {
      return;
    }
    final commission = MentorCommissionCalculator.calculate(
      grossAmount: p.price,
    );
    setState(() => _bookingPackageId = p.id);
    try {
      final bookingId = await deps.mentorRepository.createBooking(
        MentorBooking(
          id: '',
          mentorId: mentor.id,
          userId: uid,
          packageId: p.id,
          packageName: p.name,
          price: p.price,
          currency: p.currency,
          status: MentorBookingStatus.pendingPayment,
          createdAt: DateTime.now(),
          mentorName: mentor.name,
          durationMinutes: p.durationMinutes,
          commissionRate: commission.commissionRate,
          platformFee: commission.platformFee,
          mentorPayout: commission.mentorPayout,
        ),
      );
      if (!context.mounted) {
        return;
      }
      if (deps.paymentGateway?.isConfigured == true && bookingId.isNotEmpty) {
        await runSslCommerzCheckoutFlow(
          context,
          category: PaidServiceCategory.mentorMarketplace,
          referenceId: bookingId,
          expectedAmountBdt: p.price,
          itemTitle: '${mentor.name} · ${p.name}',
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Booking request created.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _bookingPackageId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final isPremium = SubscriptionScope.of(context).isPremium;
    final mentor = widget.mentor;
    final subtitleLine = <String>[
      if (mentor.designation.trim().isNotEmpty) mentor.designation.trim(),
      if (mentor.university.trim().isNotEmpty) mentor.university.trim(),
      if (mentor.country.trim().isNotEmpty) mentor.country.trim(),
    ].join(' · ');

    final hasContactActions =
        mentor.whatsapp.trim().isNotEmpty || mentor.email.trim().isNotEmpty;
    final heroIdentity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                mentor.name,
                style: AppText.display.copyWith(
                  color: Colors.white,
                  fontSize: 21,
                ),
              ),
            ),
            if (mentor.verified) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.verified_rounded,
                color: Colors.white,
                size: 19,
              ),
            ],
            if (mentor.premiumOnly) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Pro Mentor',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (subtitleLine.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitleLine,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
    final heroActions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (mentor.whatsapp.trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _launchMentorWhatsApp(context, mentor.whatsapp),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(
                color: Colors.white.withValues(alpha: 0.45),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
            label: const Text('WhatsApp'),
          ),
        if (mentor.email.trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _launchMentorEmail(context, mentor.email),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(
                color: Colors.white.withValues(alpha: 0.45),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            icon: const Icon(Icons.mail_outline_rounded, size: 15),
            label: const Text('Email'),
          ),
      ],
    );

    final heroHeader = Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.deepNavy, ScholarBirdColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: ScholarBirdColors.primary.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (_, heroConstraints) {
          if (heroConstraints.maxWidth >= 420 && hasContactActions) {
            return Row(
              children: [
                Expanded(child: heroIdentity),
                const SizedBox(width: 10),
                heroActions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heroIdentity,
              if (hasContactActions) ...[
                const SizedBox(height: 10),
                heroActions,
              ],
            ],
          );
        },
      ),
    );

    final statsCards = <Widget>[
      _MentorStatChip(
        icon: Icons.star_rounded,
        iconColor: const Color(0xFFF59E0B),
        value: mentor.rating > 0 ? mentor.rating.toStringAsFixed(1) : 'New',
        label: '${mentor.totalReviews} reviews',
      ),
      _MentorStatChip(
        icon: Icons.payments_outlined,
        iconColor: ScholarBirdColors.primary,
        value: mentor.hourlyPrice > 0
            ? '${mentor.currency} ${mentor.hourlyPrice.toStringAsFixed(0)}/hr'
            : 'Custom',
        label: 'Hourly rate',
      ),
      _MentorStatChip(
        icon: Icons.emoji_events_outlined,
        iconColor: AppColors.success,
        value: mentor.successRate > 0
            ? '${mentor.successRate}%'
            : '${mentor.yearsExperience}+ yrs',
        label: mentor.successRate > 0 ? 'Success rate' : 'Experience',
      ),
      _MentorStatChip(
        icon: Icons.groups_2_outlined,
        iconColor: ScholarBirdColors.primaryDark,
        value: mentor.studentsHelped > 0
            ? '${mentor.studentsHelped}+'
            : (mentor.responseTime.trim().isNotEmpty
                ? mentor.responseTime.trim()
                : 'Active'),
        label: mentor.studentsHelped > 0
            ? 'Students helped'
            : 'Mentor availability',
      ),
    ];

    final packagesSection = Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 20,
                  color: ScholarBirdColors.primary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Available Packages', style: AppText.title),
                ),
                if (mentor.hourlyPrice > 0)
                  ScholarBirdStatusBadge(
                    label:
                        '${mentor.currency} ${mentor.hourlyPrice.toStringAsFixed(0)}/hr',
                    tone: ScholarBirdTone.info,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            FutureBuilder<List<MentorPackage>>(
              future: _packagesFuture,
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator();
                }
                final pkgs = snap.data ?? const <MentorPackage>[];
                if (pkgs.isEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'No fixed packages listed yet. Reach out directly to schedule a personalized session.',
                        style: AppText.body,
                      ),
                      if (mentor.packagePrice > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Full mentorship package: ${mentor.currency} ${mentor.packagePrice.toStringAsFixed(0)}',
                          style: AppText.label,
                        ),
                      ],
                    ],
                  );
                }
                return Column(
                  children: pkgs.map((p) {
                    final commission = MentorCommissionCalculator.calculate(
                      grossAmount: p.price,
                    );
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ScholarBirdColors.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: ScholarBirdColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(p.name, style: AppText.title),
                              ),
                              const SizedBox(width: 8),
                              ScholarBirdStatusBadge(
                                label: p.durationLabel,
                                tone: ScholarBirdTone.neutral,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(p.description, style: AppText.body),
                          const SizedBox(height: 4),
                          Text(
                            'Platform fee (15%): ${p.currency} ${commission.platformFee.toStringAsFixed(2)} · Mentor payout: ${p.currency} ${commission.mentorPayout.toStringAsFixed(2)}',
                            style: AppText.caption,
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _bookingPackageId == p.id
                                  ? null
                                  : () => _bookPackage(ctx, p, isPremium),
                              child: Text(
                                _bookingPackageId == p.id
                                    ? 'Booking…'
                                    : 'Book (${p.currency} ${p.price.toStringAsFixed(0)})',
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );

    final fullDetailsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heroHeader,
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: statsCards,
        ),
        const SizedBox(height: 10),
        packagesSection,
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('About Mentor', style: AppText.title),
                const SizedBox(height: 8),
                Text(
                  mentor.bio.trim().isEmpty
                      ? 'Experienced scholarship mentor supporting international applicants with SOP reviews, university selection, and interview prep.'
                      : mentor.bio.trim(),
                  style: AppText.body,
                ),
              ],
            ),
          ),
        ),
        if (mentor.education.isNotEmpty ||
            mentor.university.trim().isNotEmpty ||
            mentor.availability.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Academic Background', style: AppText.title),
                  const SizedBox(height: 10),
                  if (mentor.university.trim().isNotEmpty)
                    _MentorInfoRow(
                      icon: Icons.account_balance_outlined,
                      text: mentor.country.trim().isNotEmpty
                          ? '${mentor.university.trim()} · ${mentor.country.trim()}'
                          : mentor.university.trim(),
                    ),
                  for (final edu in mentor.education)
                    _MentorInfoRow(
                      icon: Icons.school_outlined,
                      text: edu,
                    ),
                  if (mentor.availability.trim().isNotEmpty)
                    _MentorInfoRow(
                      icon: Icons.schedule_outlined,
                      text: 'Availability: ${mentor.availability.trim()}',
                    ),
                ],
              ),
            ),
          ),
        ],
        if (mentor.expertise.isNotEmpty || mentor.languages.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (mentor.expertise.isNotEmpty) ...[
                    const Text('Areas of Expertise', style: AppText.title),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: mentor.expertise
                          .map(
                            (e) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: ScholarBirdColors.primarySoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                e,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: ScholarBirdColors.primaryDark,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (mentor.expertise.isNotEmpty &&
                      mentor.languages.isNotEmpty)
                    const SizedBox(height: 16),
                  if (mentor.languages.isNotEmpty) ...[
                    const Text('Languages', style: AppText.title),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: mentor.languages
                          .map(
                            (lang) => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.translate_rounded,
                                  size: 15,
                                  color: ScholarBirdColors.primary,
                                ),
                                const SizedBox(width: 5),
                                Text(lang, style: AppText.label),
                              ],
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Student Reviews', style: AppText.title),
                const SizedBox(height: 10),
                StreamBuilder<List<MentorReview>>(
                  stream: deps.mentorRepository.watchReviews(mentor.id),
                  builder: (_, snap) {
                    final reviews = snap.data ?? const <MentorReview>[];
                    if (reviews.isEmpty && mentor.testimonials.isEmpty) {
                      return const Text('No reviews yet.', style: AppText.body);
                    }
                    return Column(
                      children: [
                        ...reviews.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(r.userName, style: AppText.label),
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 15,
                                      color: Color(0xFFF59E0B),
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      r.rating.toStringAsFixed(1),
                                      style: AppText.caption,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(r.review, style: AppText.body),
                              ],
                            ),
                          ),
                        ),
                        if (reviews.isEmpty)
                          ...mentor.testimonials.map(
                            (t) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(t.authorName, style: AppText.label),
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 15,
                                        color: Color(0xFFF59E0B),
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        t.rating.toStringAsFixed(1),
                                        style: AppText.caption,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(t.comment, style: AppText.body),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(title: Text(mentor.name)),
      body: LayoutBuilder(
        builder: (_, constraints) {
          final maxWidth = constraints.maxWidth;
          final horizontalPad = maxWidth >= 1200 ? 28.0 : 16.0;
          final showSideBySide = maxWidth >= 700;
          final rightPanelWidth = maxWidth >= 1440
              ? 480.0
              : maxWidth >= 1120
                  ? 420.0
                  : maxWidth >= 900
                      ? 350.0
                      : 268.0;
          final portraitHeight = maxWidth >= 1440
              ? 500.0
              : maxWidth >= 1120
                  ? 440.0
                  : maxWidth >= 900
                      ? 370.0
                      : 280.0;

          final rightShowcase = _MentorBigPhotoShowcase(
            mentor: mentor,
            subtitleLine: subtitleLine,
            photoHeight: showSideBySide ? portraitHeight : 280,
          );

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPad,
              14,
              horizontalPad,
              24,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1680),
                child: showSideBySide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: fullDetailsColumn),
                          SizedBox(width: maxWidth >= 1120 ? 24 : 16),
                          SizedBox(
                            width: rightPanelWidth,
                            child: rightShowcase,
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          rightShowcase,
                          const SizedBox(height: 14),
                          fullDetailsColumn,
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MentorBigPhotoShowcase extends StatelessWidget {
  const _MentorBigPhotoShowcase({
    required this.mentor,
    required this.subtitleLine,
    required this.photoHeight,
  });

  final MentorProfile mentor;
  final String subtitleLine;
  final double photoHeight;

  @override
  Widget build(BuildContext context) {
    final responseText = mentor.responseTime.trim().isEmpty
        ? 'Usually responds within 2 hrs'
        : 'Response: ${mentor.responseTime.trim()}';
    return Container(
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ScholarBirdColors.border),
        boxShadow: [
          BoxShadow(
            color: ScholarBirdColors.primary.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Stack(
              children: [
                _MentorPortrait(
                  mentorId: mentor.id,
                  name: mentor.name,
                  photoUrl: mentor.profilePhoto ?? '',
                  width: double.infinity,
                  height: photoHeight,
                  borderRadius: 18,
                  borderWidth: 0,
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(18),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.72),
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                mentor.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (mentor.verified) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.verified_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                            ],
                          ],
                        ),
                        if (subtitleLine.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitleLine,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (mentor.verified || mentor.premiumOnly)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.deepNavy.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            mentor.premiumOnly
                                ? Icons.workspace_premium_rounded
                                : Icons.verified_user_outlined,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            mentor.premiumOnly
                                ? 'Pro Mentor'
                                : 'Verified Mentor',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MentorInfoRow(
                  icon: Icons.bolt_outlined,
                  text: responseText,
                ),
                if (mentor.availability.trim().isNotEmpty)
                  _MentorInfoRow(
                    icon: Icons.schedule_outlined,
                    text: mentor.availability.trim(),
                  ),
                if (mentor.packagePrice > 0)
                  _MentorInfoRow(
                    icon: Icons.workspace_premium_outlined,
                    text:
                        'Full mentorship package: ${mentor.currency} ${mentor.packagePrice.toStringAsFixed(0)}',
                  ),
                if (mentor.whatsapp.trim().isNotEmpty ||
                    mentor.email.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (mentor.whatsapp.trim().isNotEmpty)
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () =>
                                _launchMentorWhatsApp(context, mentor.whatsapp),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ScholarBirdColors.primary,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 16,
                            ),
                            label: const Text('Chat on WhatsApp'),
                          ),
                        ),
                      if (mentor.whatsapp.trim().isNotEmpty &&
                          mentor.email.trim().isNotEmpty)
                        const SizedBox(width: 8),
                      if (mentor.email.trim().isNotEmpty)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _launchMentorEmail(context, mentor.email),
                            icon: const Icon(
                              Icons.mail_outline_rounded,
                              size: 16,
                            ),
                            label: const Text('Send Email'),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MentorPortrait extends StatelessWidget {
  const _MentorPortrait({
    required this.name,
    required this.photoUrl,
    this.mentorId = '',
    this.size = 60,
    this.width,
    this.height,
    this.borderRadius = 16,
    this.borderWidth = 2,
    this.fallbackByMentorId = true,
  });

  final String name;
  final String photoUrl;
  final String mentorId;
  final double size;
  final double? width;
  final double? height;
  final double borderRadius;
  final double borderWidth;
  final bool fallbackByMentorId;

  String get _initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'M';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  String get _effectiveUrl {
    final raw = photoUrl.trim();
    if (raw.isNotEmpty) {
      if (raw.startsWith('http://') ||
          raw.startsWith('https://') ||
          raw.startsWith('data:')) {
        return raw;
      }
      var path = raw.replaceFirst(RegExp(r'^/+'), '');
      const bucketPrefix = '${SupabaseConfig.mentorImagesBucket}/';
      if (path.startsWith(bucketPrefix)) {
        path = path.substring(bucketPrefix.length);
      }
      if (path.isNotEmpty) {
        return '${SupabaseConfig.url}/storage/v1/object/public/${SupabaseConfig.mentorImagesBucket}/$path';
      }
    }
    final id = mentorId.trim();
    if (fallbackByMentorId && id.isNotEmpty) {
      return '${SupabaseConfig.url}/storage/v1/object/public/${SupabaseConfig.mentorImagesBucket}/mentors-marketplace/${Uri.encodeComponent(id)}.jpg';
    }
    return '';
  }

  Widget _fallback(double effectiveSize) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [ScholarBirdColors.primary, ScholarBirdColors.primaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Text(
            _initials,
            style: TextStyle(
              color: Colors.white,
              fontSize: (effectiveSize * 0.34).clamp(16.0, 64.0),
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final w = width ?? size;
    final h = height ?? size;
    final url = _effectiveUrl;
    final effectiveSize = w.isFinite ? w : h;

    final child = ClipRRect(
      borderRadius: BorderRadius.circular(
        borderWidth > 0 ? (borderRadius - 2).clamp(4, 32) : borderRadius,
      ),
      child: url.isEmpty
          ? _fallback(effectiveSize)
          : Image.network(
              url,
              width: w,
              height: h,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _fallback(effectiveSize),
            ),
    );

    if (borderWidth <= 0) {
      return SizedBox(width: w, height: h, child: child);
    }

    return Container(
      width: w,
      height: h,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        color: Colors.white,
        border: Border.all(
          color: ScholarBirdColors.primarySoft,
          width: borderWidth,
        ),
      ),
      child: child,
    );
  }
}

class _MentorStatChip extends StatelessWidget {
  const _MentorStatChip({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 112),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: ScholarBirdColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ScholarBirdColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: iconColor),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _MentorInfoRow extends StatelessWidget {
  const _MentorInfoRow({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: ScholarBirdColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppText.body)),
          ],
        ),
      );
}

class FacultyReferencePointView extends StatefulWidget {
  const FacultyReferencePointView({
    super.key,
    this.showAppBar = true,
  });

  final bool showAppBar;

  @override
  State<FacultyReferencePointView> createState() =>
      _FacultyReferencePointViewState();
}

class _FacultyReferencePointViewState extends State<FacultyReferencePointView> {
  final TextEditingController _searchController = TextEditingController();
  late Future<List<Mentor>> _referencesFuture;
  bool _initialized = false;
  String _query = '';
  MentorDepartment _department = MentorDepartment.all;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _referencesFuture = ScholarBirdScope.of(context)
          .mentorRepository
          .fetchFacultyReferences();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Mentor> _applyFilters(List<Mentor> source) {
    final q = _query.trim().toLowerCase();
    return source.where((m) {
      if (_department != MentorDepartment.all && m.department != _department) {
        return false;
      }
      if (q.isEmpty) {
        return true;
      }
      return m.name.toLowerCase().contains(q) ||
          m.designation.toLowerCase().contains(q) ||
          m.department.label.toLowerCase().contains(q) ||
          m.university.toLowerCase().contains(q) ||
          m.bio.toLowerCase().contains(q) ||
          m.researchInterests.any((r) => r.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final textScale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

    final content = Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: const BoxDecoration(
            color: ScholarBirdColors.surface,
            border: Border(
              bottom: BorderSide(color: ScholarBirdColors.border),
            ),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search by name, department, or research area',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: ScholarBirdColors.body,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                      filled: true,
                      fillColor: ScholarBirdColors.background,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: ScholarBirdColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: ScholarBirdColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: ScholarBirdColors.primary,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: MentorDepartment.values.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final dept = MentorDepartment.values[idx];
                        final selected = dept == _department;
                        return ChoiceChip(
                          label: Text(dept.label),
                          selected: selected,
                          onSelected: (_) => setState(() => _department = dept),
                          backgroundColor: ScholarBirdColors.background,
                          selectedColor: ScholarBirdColors.primary,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? Colors.white
                                : ScholarBirdColors.ink,
                          ),
                          side: BorderSide(
                            color: selected
                                ? ScholarBirdColors.primary
                                : ScholarBirdColors.border,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Mentor>>(
            future: _referencesFuture,
            builder: (_, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final all = snap.data ?? const <Mentor>[];
              if (all.isEmpty) {
                return const Center(
                  child: Text('No faculty contacts found.'),
                );
              }
              final filtered = _applyFilters(all);
              if (filtered.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search_off_rounded,
                        size: 42,
                        color: ScholarBirdColors.primary,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'No faculty contacts match this filter.',
                        style: AppText.label,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _query = '';
                            _department = MentorDepartment.all;
                          });
                        },
                        child: const Text('Reset Filters'),
                      ),
                    ],
                  ),
                );
              }
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1560),
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      final cols = ScholarBirdBreakpoints.gridColumns(
                        constraints.maxWidth,
                        maxColumns: 3,
                      );
                      if (cols == 1) {
                        return ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, idx) =>
                              _FacultyReferenceCard(mentor: filtered[idx]),
                        );
                      }
                      return GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          mainAxisExtent: 386 * textScale,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) => _FacultyReferenceCard(
                          mentor: filtered[idx],
                          stretchToFill: true,
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );

    if (!widget.showAppBar) {
      return ColoredBox(
        color: ScholarBirdColors.background,
        child: content,
      );
    }

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: ScholarBirdColors.surface,
        foregroundColor: ScholarBirdColors.ink,
        title: const Text('Reference Point'),
      ),
      body: content,
    );
  }
}

class _FacultyReferenceCard extends StatelessWidget {
  const _FacultyReferenceCard({
    required this.mentor,
    this.stretchToFill = false,
  });

  final Mentor mentor;
  final bool stretchToFill;

  Future<void> _copyEmail(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: mentor.email));
    if (!context.mounted) {
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text('${mentor.email} copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = mentor.phone?.trim() ?? '';
    final office = mentor.officeRoom?.trim() ?? '';
    final availableTime = mentor.availableTime?.trim() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: ScholarBirdColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ScholarBirdColors.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: ScholarBirdColors.primary.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MentorPortrait(
                mentorId: mentor.id,
                name: mentor.name,
                photoUrl: mentor.photoUrl ?? '',
                size: 56,
                borderRadius: 12,
                borderWidth: 0,
                fallbackByMentorId: false,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mentor.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.title,
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: ScholarBirdColors.primarySoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        mentor.designation,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: ScholarBirdColors.primaryDark,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${mentor.department.label} · ${mentor.university}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (mentor.researchInterests.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: mentor.researchInterests
                  .take(4)
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ScholarBirdColors.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: ScholarBirdColors.border),
                      ),
                      child: Text(
                        tag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: ScholarBirdColors.ink,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            mentor.bio,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.body,
          ),
          const SizedBox(height: 10),
          _FacultyContactLine(
            icon: Icons.mail_outline_rounded,
            label: mentor.email,
          ),
          if (phone.isNotEmpty)
            _FacultyContactLine(icon: Icons.call_outlined, label: phone),
          if (office.isNotEmpty)
            _FacultyContactLine(
              icon: Icons.location_on_outlined,
              label: 'Office: $office',
            ),
          if (mentor.availableDays.isNotEmpty)
            _FacultyContactLine(
              icon: Icons.calendar_today_outlined,
              label: mentor.availableDays.join(' · '),
            ),
          if (availableTime.isNotEmpty)
            _FacultyContactLine(
              icon: Icons.schedule_outlined,
              label: availableTime,
            ),
          if (stretchToFill) const Spacer() else const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: ElevatedButton.icon(
                    onPressed: () => _launchMentorEmail(
                      context,
                      mentor.email,
                      subject: 'Inquiry from ScholarBird',
                      copyOnFailure: true,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ScholarBirdColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.mail_outline_rounded, size: 15),
                    label: const Text('Email'),
                  ),
                ),
              ),
              if (phone.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: () => _launchMentorCall(context, phone),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ScholarBirdColors.primary,
                        side: const BorderSide(color: ScholarBirdColors.primary),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.call_outlined, size: 15),
                      label: const Text('Call'),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: OutlinedButton.icon(
                    onPressed: () => _copyEmail(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ScholarBirdColors.primary,
                      side: const BorderSide(color: ScholarBirdColors.primary),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.copy_all_outlined, size: 15),
                    label: const Text('Copy'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FacultyContactLine extends StatelessWidget {
  const _FacultyContactLine({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          children: [
            Icon(icon, size: 14, color: ScholarBirdColors.body),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption,
              ),
            ),
          ],
        ),
      );
}
