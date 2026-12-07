import '../entities/scholarship.dart';
import '../entities/subscription.dart';
import '../services/scholarship_filter_service.dart';

/// Use cases encapsulating pure domain workflows without UI or SDK coupling.

class FilterScholarshipsUseCase {
  const FilterScholarshipsUseCase();

  List<Scholarship> call({
    required List<Scholarship> scholarships,
    String query = '',
    String? country,
    String? degree,
    String? subject,
    String? funding,
    String? ieltsFilter,
    double? maxMinCgpa,
    int? maxBacklogsAllowed,
    bool includeHidden = false,
  }) =>
      ScholarshipFilterService.filter(
        scholarships: scholarships,
        query: query,
        country: country,
        degree: degree,
        subject: subject,
        funding: funding,
        ieltsFilter: ieltsFilter,
        maxMinCgpa: maxMinCgpa,
        maxBacklogsAllowed: maxBacklogsAllowed,
        includeHidden: includeHidden,
      );
}

class CheckPremiumEntitlementUseCase {
  const CheckPremiumEntitlementUseCase();

  bool call(SubscriptionInfo? info) => info?.isPremium ?? false;
}

class MentorCommissionBreakdown {
  const MentorCommissionBreakdown({
    required this.grossAmount,
    required this.commissionRate,
    required this.platformFee,
    required this.mentorPayout,
  });

  final double grossAmount;
  final double commissionRate;
  final double platformFee;
  final double mentorPayout;
}

/// Pure domain commission calculator for Mentor Hub bookings.
class MentorCommissionCalculator {
  const MentorCommissionCalculator._();

  static const double defaultCommissionRate = 0.15;

  static MentorCommissionBreakdown calculate({
    required double grossAmount,
    double commissionRate = defaultCommissionRate,
  }) {
    if (grossAmount <= 0) {
      return MentorCommissionBreakdown(
        grossAmount: 0,
        commissionRate: commissionRate,
        platformFee: 0,
        mentorPayout: 0,
      );
    }
    final clampedRate = commissionRate.clamp(0.0, 1.0);
    final fee = double.parse((grossAmount * clampedRate).toStringAsFixed(2));
    final payout = double.parse((grossAmount - fee).toStringAsFixed(2));
    return MentorCommissionBreakdown(
      grossAmount: grossAmount,
      commissionRate: clampedRate,
      platformFee: fee,
      mentorPayout: payout,
    );
  }
}
