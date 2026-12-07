/// Pure domain models for ScholarBird subscriptions, plans, payments, and
/// premium feature gating.

enum SubscriptionPlanId {
  proMonthly('pro_monthly', 'Pro Monthly', 30, 9.99, 990),
  proSixMonths('pro_six_months', 'Pro 6 Months', 180, 44.99, 4500),
  proYearly('pro_yearly', 'Pro Yearly', 365, 69.99, 6990),
  proLifetime('pro_lifetime', 'Pro Lifetime', 365 * 100, 149.99, 14990);

  const SubscriptionPlanId(
    this.id,
    this.label,
    this.durationDays,
    this.priceUsd,
    this.priceBdt,
  );

  final String id;
  final String label;
  final int durationDays;
  final double priceUsd;
  final int priceBdt;

  static SubscriptionPlanId? tryFromId(String? raw) {
    final normalized = (raw ?? '').trim();
    for (final value in SubscriptionPlanId.values) {
      if (value.id == normalized) return value;
    }
    return null;
  }
}

/// Pure domain subscription state derived from `users/{uid}` fields.
class SubscriptionInfo {
  const SubscriptionInfo({
    required this.status,
    this.plan,
    this.start,
    this.expiry,
    this.gateway,
    this.transactionId,
  });

  final String status;
  final String? plan;
  final DateTime? start;
  final DateTime? expiry;
  final String? gateway;
  final String? transactionId;

  bool get isPremium {
    if (status.trim().toLowerCase() != 'premium') return false;
    final exp = expiry;
    if (exp == null) return true;
    return exp.isAfter(DateTime.now());
  }

  int get daysRemaining {
    final exp = expiry;
    if (!isPremium || exp == null) return 0;
    final diff = exp.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }
}

/// Payment receipt recorded under `users/{uid}/payments/{txId}`.
class PaymentRecord {
  const PaymentRecord({
    required this.transactionId,
    required this.plan,
    required this.planLabel,
    required this.amount,
    required this.currency,
    required this.status,
    required this.provider,
    this.createdAt,
  });

  final String transactionId;
  final String plan;
  final String planLabel;
  final double amount;
  final String currency;
  final String status;
  final String provider;
  final DateTime? createdAt;
}

/// Canonical domain identifiers for premium-gated capabilities.
enum PremiumFeatureKey {
  aiRecommendations,
  sopGenerator,
  aiChatAssistant,
  cvGenerator,
  premiumFilters,
  unlimitedSavedScholarships,
  premiumBadge,
}
