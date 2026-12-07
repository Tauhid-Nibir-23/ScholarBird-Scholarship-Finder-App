import 'dart:async';

import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'payment_checkout_dialog.dart';

/// Presentation controller holding live subscription state via [SubscriptionRepository].
class SubscriptionController extends ChangeNotifier {
  SubscriptionController({
    required AuthRepository authRepository,
    required SubscriptionRepository subscriptionRepository,
  })  : _authRepository = authRepository,
        _subscriptionRepository = subscriptionRepository {
    _authSub = _authRepository.watchAuthState().listen(_onAuthChanged);
    _onAuthChanged(_authRepository.currentUser);
  }

  final AuthRepository _authRepository;
  final SubscriptionRepository _subscriptionRepository;

  StreamSubscription<AuthSessionUser?>? _authSub;
  StreamSubscription<SubscriptionInfo>? _sub;
  SubscriptionInfo _info = const SubscriptionInfo(status: 'free');
  bool _loading = false;

  SubscriptionInfo get info => _info;
  bool get isPremium => _info.isPremium;
  bool get loading => _loading;

  void _onAuthChanged(AuthSessionUser? user) {
    _sub?.cancel();
    if (user == null) {
      _info = const SubscriptionInfo(status: 'free');
      notifyListeners();
      return;
    }
    _loading = true;
    notifyListeners();
    _sub = _subscriptionRepository.watchSubscription(user.uid).listen(
      (next) {
        _info = next;
        _loading = false;
        notifyListeners();
      },
      onError: (_) {
        _loading = false;
        notifyListeners();
      },
    );
  }

  Future<SubscriptionInfo> activatePlan(SubscriptionPlanId plan) async {
    final next = await _subscriptionRepository.activatePlan(plan);
    _info = next;
    notifyListeners();
    return next;
  }

  Future<SubscriptionInfo> cancelSubscription() async {
    final next = await _subscriptionRepository.cancelSubscription();
    _info = next;
    notifyListeners();
    return next;
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

class SubscriptionScope extends InheritedNotifier<SubscriptionController> {
  const SubscriptionScope({
    required SubscriptionController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static SubscriptionController of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<SubscriptionScope>();
    assert(scope != null, 'SubscriptionScope missing from widget tree.');
    return scope!.notifier!;
  }

  static SubscriptionController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SubscriptionScope>()?.notifier;
}

class PremiumFeatureUi {
  const PremiumFeatureUi({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  final PremiumFeatureKey key;
  final String title;
  final String description;
  final IconData icon;

  static const aiRecommendations = PremiumFeatureUi(
    key: PremiumFeatureKey.aiRecommendations,
    title: 'AI-Powered Recommendations',
    description:
        'Get personalised scholarship matches ranked by your profile strength.',
    icon: Icons.auto_awesome,
  );

  static const sopGenerator = PremiumFeatureUi(
    key: PremiumFeatureKey.sopGenerator,
    title: 'SOP Generator',
    description:
        'Draft a tailored Statement of Purpose from your profile and documents.',
    icon: Icons.edit_document,
  );

  static const aiChatAssistant = PremiumFeatureUi(
    key: PremiumFeatureKey.aiChatAssistant,
    title: 'AI Chat Assistant',
    description:
        'Chat with ScholarBird AI for guidance on scholarships, SOPs, and visas.',
    icon: Icons.chat_bubble_outline_rounded,
  );

  static const profileAnalysis = PremiumFeatureUi(
    key: PremiumFeatureKey.cvGenerator,
    title: 'AI Profile Analysis',
    description:
        'Evaluate profile readiness and spot missing documents before applying.',
    icon: Icons.analytics_outlined,
  );
}

class PremiumGuard extends StatelessWidget {
  const PremiumGuard({
    super.key,
    required this.feature,
    required this.child,
    this.onUpgrade,
  });

  final PremiumFeatureUi feature;
  final Widget child;
  final VoidCallback? onUpgrade;

  @override
  Widget build(BuildContext context) {
    if (SubscriptionScope.of(context).isPremium) {
      return child;
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(feature.icon,
                      color: ScholarBirdColors.primary, size: 28),
                ),
                const SizedBox(height: 16),
                Text(feature.title,
                    style: AppText.title, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  feature.description,
                  style: AppText.body,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onUpgrade ??
                        () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SubscriptionUpgradeView(),
                              ),
                            ),
                    icon: const Icon(Icons.workspace_premium),
                    label: const Text('Upgrade to Pro'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> promptUpgrade(
    BuildContext context, {
    required PremiumFeatureUi feature,
    VoidCallback? onUpgrade,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(feature.icon, color: ScholarBirdColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(feature.title)),
          ],
        ),
        content: Text(feature.description),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              if (onUpgrade != null) {
                onUpgrade();
              } else {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SubscriptionUpgradeView(),
                  ),
                );
              }
            },
            child: const Text('View Plans'),
          ),
        ],
      ),
    );
  }
}

class SubscriptionUpgradeView extends StatefulWidget {
  const SubscriptionUpgradeView({super.key});

  @override
  State<SubscriptionUpgradeView> createState() =>
      _SubscriptionUpgradeViewState();
}

class _SubscriptionUpgradeViewState extends State<SubscriptionUpgradeView> {
  SubscriptionPlanId _selected = SubscriptionPlanId.proSixMonths;
  bool _submitting = false;

  Future<void> _activate() async {
    final allowDemo = ScholarBirdScope.of(context).config.enableDemoFeatures;
    if (!allowDemo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Live billing gateway setup required before activating Pro plans in production.',
          ),
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await SubscriptionScope.of(context).activatePlan(_selected);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_selected.label} activated.')),
      );
      Navigator.of(context).maybePop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Activation failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _payWithSslCommerz() async {
    setState(() => _submitting = true);
    try {
      final result = await runSslCommerzCheckoutFlow(
        context,
        category: PaidServiceCategory.proMembership,
        referenceId: _selected.id,
        expectedAmountBdt: _selected.priceBdt.toDouble(),
        itemTitle: _selected.label,
      );
      if (!mounted) return;
      if (result?.verified == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_selected.label} payment verified!')),
        );
        Navigator.of(context).maybePop();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final allowDemo = deps.config.enableDemoFeatures;
    final gatewayConfigured = deps.paymentGateway?.isConfigured == true;
    return Scaffold(
      appBar: AppBar(title: const Text('ScholarBird Pro')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Unlock AI Guidance, Unlimited Applications & Community Access',
                style: AppText.headline,
              ),
              if (!allowDemo) ...[
                const SizedBox(height: 12),
                Card(
                  color: AppColors.warningSoft,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: const [
                        Icon(Icons.lock_outline, color: AppColors.warning),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Production mode active: demo Pro activation is disabled until live payment gateway checkout is enabled.',
                            style: AppText.body,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ...SubscriptionPlanId.values.map((plan) {
                final selected = plan == _selected;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _selected = plan),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? ScholarBirdColors.primary
                              : ScholarBirdColors.border,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: ScholarBirdColors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(plan.label, style: AppText.title),
                                Text(
                                  '${plan.durationDays} days · ৳${plan.priceBdt} BDT (\$${plan.priceUsd.toStringAsFixed(2)})',
                                  style: AppText.subtitle,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),
              if (gatewayConfigured) ...[
                ElevatedButton.icon(
                  onPressed: _submitting ? null : _payWithSslCommerz,
                  icon: const Icon(Icons.payment_outlined),
                  label: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Pay with SSLCommerz (৳${_selected.priceBdt} BDT)',
                        ),
                ),
                const SizedBox(height: 10),
              ],
              if (!gatewayConfigured || allowDemo)
                ElevatedButton(
                  onPressed: _submitting || !allowDemo ? null : _activate,
                  child: _submitting && !gatewayConfigured
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          allowDemo
                              ? 'Demo Activate ${_selected.label}'
                              : 'Live Payment Gateway Pending',
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ManageSubscriptionView extends StatelessWidget {
  const ManageSubscriptionView({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final controller = SubscriptionScope.of(context);
    final info = controller.info;
    final uid = deps.authRepository.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('Manage Subscription')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: !info.isPremium
              ? Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SubscriptionUpgradeView(),
                      ),
                    ),
                    child: const Text('Upgrade to Premium'),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _kvCard('Current Plan', info.plan ?? 'Premium'),
                    _kvCard('Status', 'Premium Active'),
                    _kvCard('Remaining Days', '${info.daysRemaining}'),
                    _kvCard('Payment Method', info.gateway ?? 'Demo'),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Cancel Subscription'),
                            content: const Text(
                              'Downgrade your account back to the Free plan?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Keep Pro'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Downgrade to Free'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !context.mounted) return;
                        await controller.cancelSubscription();
                      },
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel / Downgrade to Free'),
                    ),
                    const SizedBox(height: 20),
                    const Text('Payment History', style: AppText.title),
                    const SizedBox(height: 8),
                    if (uid == null)
                      const Text('Sign in to view payment history.')
                    else
                      StreamBuilder<List<PaymentRecord>>(
                        stream: deps.subscriptionRepository
                            .watchPaymentHistory(uid),
                        builder: (ctx, snap) {
                          if (snap.connectionState == ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final items = snap.data ?? const [];
                          if (items.isEmpty) {
                            return const Card(
                              child: ListTile(
                                leading: Icon(Icons.receipt_long_outlined),
                                title: Text('No payment history available.'),
                              ),
                            );
                          }
                          return Column(
                            children: items
                                .map((p) => Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        leading: const Icon(
                                          Icons.receipt_long_outlined,
                                          color: ScholarBirdColors.primary,
                                        ),
                                        title: Text(p.planLabel),
                                        subtitle: Text(
                                          '${p.createdAt == null ? 'Recent' : '${p.createdAt!.day}/${p.createdAt!.month}/${p.createdAt!.year}'} · ${p.status}',
                                        ),
                                        trailing: Text(
                                          p.amount > 0
                                              ? '${p.currency} ${p.amount.toStringAsFixed(0)}'
                                              : p.status,
                                        ),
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

  Widget _kvCard(String title, String value) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(title: Text(title), trailing: Text(value)),
      );
}
