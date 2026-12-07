import 'package:flutter_test/flutter_test.dart';
import 'package:ScholarBird/models/subscription_model.dart';
import 'package:ScholarBird/services/subscription_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SubscriptionModel Tests', () {
    test('SubscriptionPlan ids align with Cloud Function allowlist', () {
      // The id values mirror the keys of PREMIUM_PLANS in
      // functions/index.js -> grantPremiumDemo. The Cloud Function
      // rejects any plan id outside that allowlist.
      expect(SubscriptionPlan.monthly.id, 'pro_monthly');
      expect(SubscriptionPlan.monthly.amount, 299);
      expect(SubscriptionPlan.monthly.label, 'Monthly');
      expect(SubscriptionPlan.monthly.durationDays, 30);

      expect(SubscriptionPlan.sixMonths.id, 'pro_six_months');
      expect(SubscriptionPlan.sixMonths.amount, 1299);
      expect(SubscriptionPlan.sixMonths.label, '6 Months');
      expect(SubscriptionPlan.sixMonths.durationDays, 180);

      expect(SubscriptionPlan.yearly.id, 'pro_yearly');
      expect(SubscriptionPlan.yearly.amount, 2499);
      expect(SubscriptionPlan.yearly.label, 'Yearly');
      expect(SubscriptionPlan.yearly.durationDays, 365);
    });

    test('PremiumActivationResult.isPremium reflects server status', () {
      final expiry = DateTime.now().add(const Duration(days: 30));

      final active = PremiumActivationResult(
        status: 'PREMIUM',
        transactionId: 'demo_42',
        plan: 'pro_monthly',
        expiry: expiry,
        alreadyPremium: false,
      );
      expect(active.isPremium, isTrue);

      final inactive = PremiumActivationResult(
        status: 'FAILED',
        transactionId: 'demo_42',
        plan: 'pro_monthly',
        expiry: expiry,
        alreadyPremium: false,
      );
      expect(inactive.isPremium, isFalse);
    });
  });
}
