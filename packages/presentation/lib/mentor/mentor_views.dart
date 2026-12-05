import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../subscription/payment_checkout_dialog.dart';
import '../subscription/subscription_views.dart';

class MentorMarketplaceView extends StatelessWidget {
  const MentorMarketplaceView({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ScholarBirdBreakpoints.maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (uid != null)
              StreamBuilder<List<MentorBooking>>(
                stream: deps.mentorRepository.watchUserBookings(uid),
                builder: (_, bookingSnap) {
                  final bookings = bookingSnap.data ?? const <MentorBooking>[];
                  if (bookings.isEmpty) return const SizedBox.shrink();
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
                      const SizedBox(height: 20),
                    ],
                  );
                },
              ),
            const Text('Mentors', style: AppText.title),
            const SizedBox(height: 12),
            StreamBuilder<List<MentorProfile>>(
              stream: deps.mentorRepository.watchMentors(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(
                    child: Text('Unable to load mentors right now.'),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final mentors = snap.data ?? const <MentorProfile>[];
                if (mentors.isEmpty) {
                  return const Center(
                    child: Text(
                        'No mentors are currently published in Mentor Hub.'),
                  );
                }
                return LayoutBuilder(
                  builder: (_, constraints) {
                    final cols = ScholarBirdBreakpoints.gridColumns(
                      constraints.maxWidth,
                      maxColumns: 3,
                    );
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        mainAxisExtent: 200,
                      ),
                      itemCount: mentors.length,
                      itemBuilder: (_, idx) {
                        final m = mentors[idx];
                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MentorDetailView(mentor: m),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor: AppColors.primarySoft,
                                        child: Text(
                                          m.name.isEmpty
                                              ? 'M'
                                              : m.name[0].toUpperCase(),
                                          style: const TextStyle(
                                            color: AppColors.primaryDark,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              m.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppText.title,
                                            ),
                                            Text(
                                              m.university.isEmpty
                                                  ? m.country
                                                  : m.university,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppText.caption,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (m.premiumOnly)
                                        const Chip(label: Text('Pro')),
                                    ],
                                  ),
                                  const Spacer(),
                                  Text(
                                    m.bio,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.body,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const Icon(Icons.star,
                                          size: 16, color: AppColors.warning),
                                      const SizedBox(width: 4),
                                      Text(
                                          '${m.rating.toStringAsFixed(1)} (${m.totalReviews})'),
                                      const Spacer(),
                                      Text(
                                        '${m.currency} ${m.hourlyPrice.toStringAsFixed(0)}/hr',
                                        style: AppText.label,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class MentorDetailView extends StatefulWidget {
  const MentorDetailView({super.key, required this.mentor});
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

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final isPremium = SubscriptionScope.of(context).isPremium;
    final mentor = widget.mentor;

    return Scaffold(
      appBar: AppBar(title: Text(mentor.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(mentor.name, style: AppText.display),
              const SizedBox(height: 4),
              Text(
                '${mentor.designation} · ${mentor.university} (${mentor.country})',
                style: AppText.subtitle,
              ),
              const SizedBox(height: 16),
              Text(mentor.bio, style: AppText.body),
              const SizedBox(height: 20),
              const Text('Available Packages', style: AppText.title),
              const SizedBox(height: 8),
              FutureBuilder<List<MentorPackage>>(
                future: _packagesFuture,
                builder: (ctx, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const LinearProgressIndicator();
                  }
                  final pkgs = snap.data ?? const <MentorPackage>[];
                  if (pkgs.isEmpty) {
                    return const Text('No packages listed yet.');
                  }
                  return Column(
                    children: pkgs.map((p) {
                      final commission = MentorCommissionCalculator.calculate(
                        grossAmount: p.price,
                      );
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(p.name, style: AppText.title),
                          subtitle: Text(
                            '${p.durationLabel} · ${p.description}\nPlatform fee (15%): ${p.currency} ${commission.platformFee.toStringAsFixed(2)} · Mentor payout: ${p.currency} ${commission.mentorPayout.toStringAsFixed(2)}',
                          ),
                          isThreeLine: true,
                          trailing: ElevatedButton(
                            onPressed: _bookingPackageId == p.id
                                ? null
                                : () async {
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
                                    final uid =
                                        deps.authRepository.currentUser?.uid;
                                    if (uid == null) return;
                                    setState(() => _bookingPackageId = p.id);
                                    try {
                                      final bookingId = await deps
                                          .mentorRepository
                                          .createBooking(
                                        MentorBooking(
                                          id: '',
                                          mentorId: mentor.id,
                                          userId: uid,
                                          packageId: p.id,
                                          packageName: p.name,
                                          price: p.price,
                                          currency: p.currency,
                                          status: MentorBookingStatus
                                              .pendingPayment,
                                          createdAt: DateTime.now(),
                                          mentorName: mentor.name,
                                          durationMinutes: p.durationMinutes,
                                          commissionRate:
                                              commission.commissionRate,
                                          platformFee: commission.platformFee,
                                          mentorPayout: commission.mentorPayout,
                                        ),
                                      );
                                      if (!ctx.mounted) return;
                                      if (deps.paymentGateway?.isConfigured ==
                                              true &&
                                          bookingId.isNotEmpty) {
                                        await runSslCommerzCheckoutFlow(
                                          ctx,
                                          category: PaidServiceCategory
                                              .mentorMarketplace,
                                          referenceId: bookingId,
                                          expectedAmountBdt: p.price,
                                          itemTitle:
                                              '${mentor.name} · ${p.name}',
                                        );
                                      } else {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                                'Booking request created.'),
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(
                                            () => _bookingPackageId = null);
                                      }
                                    }
                                  },
                            child: Text(
                              _bookingPackageId == p.id
                                  ? 'Booking…'
                                  : 'Book (${p.currency} ${p.price.toStringAsFixed(0)})',
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 20),
              const Text('Student Reviews', style: AppText.title),
              const SizedBox(height: 8),
              StreamBuilder<List<MentorReview>>(
                stream: deps.mentorRepository.watchReviews(mentor.id),
                builder: (_, snap) {
                  final reviews = snap.data ?? const <MentorReview>[];
                  if (reviews.isEmpty) {
                    return const Text('No reviews yet.');
                  }
                  return Column(
                    children: reviews
                        .map((r) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text('${r.userName} · ★ ${r.rating}'),
                                subtitle: Text(r.review),
                              ),
                            ))
                        .toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FacultyReferencePointView extends StatelessWidget {
  const FacultyReferencePointView({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Reference Point Directory')),
      body: FutureBuilder<List<Mentor>>(
        future: deps.mentorRepository.fetchFacultyReferences(),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final mentors = snap.data ?? const <Mentor>[];
          if (mentors.isEmpty) {
            return const Center(child: Text('No faculty contacts found.'));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: mentors.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final m = mentors[idx];
                  return Card(
                    child: ListTile(
                      title: Text('${m.name} (${m.designation})',
                          style: AppText.title),
                      subtitle: Text(
                        '${m.department.label} · ${m.university}\n${m.email}',
                      ),
                      isThreeLine: true,
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
