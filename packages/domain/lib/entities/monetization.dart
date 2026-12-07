import 'package:meta/meta.dart';

import 'mentor.dart';
import 'subscription.dart';
import 'user_profile.dart';
import 'user_role.dart';

/// Paid Application Assistance packages offered by ScholarBird.
enum AssistanceServiceType {
  guidance(
    id: 'guidance',
    label: 'Application Guidance',
    description: '1-on-1 scholarship selection and timeline strategy.',
    priceBdt: 1500,
  ),
  documentPrep(
    id: 'document_prep',
    label: 'Document Preparation',
    description:
        'Verification and formatting of transcripts, CV, and references.',
    priceBdt: 2000,
  ),
  sopReview(
    id: 'sop_review',
    label: 'SOP Review',
    description:
        'Detailed structural and editorial review of your Statement of Purpose.',
    priceBdt: 1200,
  ),
  fullReview(
    id: 'full_review',
    label: 'Application Review',
    description: 'End-to-end pre-submission audit across essays and checklist.',
    priceBdt: 2500,
  );

  const AssistanceServiceType({
    required this.id,
    required this.label,
    required this.description,
    required this.priceBdt,
  });

  final String id;
  final String label;
  final String description;
  final int priceBdt;

  static AssistanceServiceType fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final v in AssistanceServiceType.values) {
      if (v.id == normalized) return v;
    }
    return AssistanceServiceType.guidance;
  }
}

/// Lifecycle states for a paid Application Assistance request.
enum AssistanceRequestStatus {
  pendingPayment('pending_payment', 'Awaiting Payment'),
  paid('paid', 'Paid'),
  inReview('in_review', 'In Progress'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled'),
  refunded('refunded', 'Refunded');

  const AssistanceRequestStatus(this.value, this.label);

  final String value;
  final String label;

  bool get isRevenueRealized =>
      this == paid || this == inReview || this == completed;

  static AssistanceRequestStatus fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final s in AssistanceRequestStatus.values) {
      if (s.value == normalized) return s;
    }
    return AssistanceRequestStatus.pendingPayment;
  }
}

/// Paid educational service categories across ScholarBird's revenue model
/// (including extensible future services under [additionalService]).
enum PaidServiceCategory {
  proMembership('pro_membership', 'Pro Membership'),
  applicationAssistance('application_assistance', 'Application Assistance'),
  mentorMarketplace('mentor_marketplace', 'Mentor Marketplace'),
  additionalService('additional_service', 'Additional Educational Service');

  const PaidServiceCategory(this.id, this.label);

  final String id;
  final String label;
}

/// Domain record for a student Application Assistance order.
@immutable
class AssistanceRequest {
  const AssistanceRequest({
    required this.id,
    required this.userId,
    required this.serviceType,
    required this.amountBdt,
    required this.status,
    required this.createdAt,
    this.userEmail = '',
    this.scholarshipId = '',
    this.scholarshipTitle = '',
    this.notes = '',
    this.currency = 'BDT',
    this.paymentProvider = '',
    this.transactionId = '',
    this.assignedStaffUid = '',
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String userEmail;
  final AssistanceServiceType serviceType;
  final String scholarshipId;
  final String scholarshipTitle;
  final String notes;
  final double amountBdt;
  final String currency;
  final AssistanceRequestStatus status;
  final String paymentProvider;
  final String transactionId;
  final String assignedStaffUid;
  final DateTime createdAt;
  final DateTime? updatedAt;
}

/// Checkout session returned by a server-verified [PaymentGatewayProvider].
@immutable
class PaymentCheckoutSession {
  const PaymentCheckoutSession({
    required this.providerId,
    required this.transactionId,
    required this.amount,
    required this.currency,
    required this.configured,
    this.checkoutUrl,
    this.sessionKey = '',
    this.status = 'pending',
    this.isSandbox = true,
    this.statusMessage = '',
  });

  final String providerId;
  final String transactionId;
  final double amount;
  final String currency;
  final bool configured;
  final String? checkoutUrl;
  final String sessionKey;
  final String status;
  final bool isSandbox;
  final String statusMessage;
}

/// Server-verified payment confirmation result. Never trust client callbacks
/// without backend verification.
@immutable
class PaymentVerificationResult {
  const PaymentVerificationResult({
    required this.verified,
    required this.providerId,
    required this.transactionId,
    required this.amount,
    required this.currency,
    required this.status,
    this.category = '',
    this.referenceId = '',
    this.message = '',
  });

  final bool verified;
  final String providerId;
  final String transactionId;
  final double amount;
  final String currency;
  final String status;
  final String category;
  final String referenceId;
  final String message;
}

/// Pluggable payment gateway abstraction so live providers (SSLCommerz, Stripe,
/// etc.) can be swapped or explicitly marked unconfigured without client fakes.
abstract interface class PaymentGatewayProvider {
  String get providerId;
  bool get isConfigured;

  Future<PaymentCheckoutSession> createCheckout({
    required PaidServiceCategory category,
    required String referenceId,
    required double expectedAmountBdt,
    String? idempotencyKey,
  });

  Future<PaymentVerificationResult> verifyPayment({
    required String transactionId,
    required String validationToken,
    required String referenceId,
  });

  Future<PaymentVerificationResult> checkTransactionStatus({
    required String transactionId,
  });
}

/// Real-time financial & subscription metrics computed strictly from live
/// domain records (never synthetic placeholder numbers).
@immutable
class AdminRevenueMetrics {
  const AdminRevenueMetrics({
    required this.totalStudents,
    required this.freeUsers,
    required this.proUsers,
    required this.activeSubscriptions,
    required this.expiredSubscriptions,
    required this.subscriptionRevenueBdt,
    required this.assistanceRevenueBdt,
    required this.mentorCommissionRevenueBdt,
    required this.pendingTransactionsCount,
    required this.pendingTransactionsAmountBdt,
    required this.verifiedTransactionsCount,
    required this.demoTransactionsCount,
  });

  final int totalStudents;
  final int freeUsers;
  final int proUsers;
  final int activeSubscriptions;
  final int expiredSubscriptions;
  final double subscriptionRevenueBdt;
  final double assistanceRevenueBdt;
  final double mentorCommissionRevenueBdt;
  final int pendingTransactionsCount;
  final double pendingTransactionsAmountBdt;
  final int verifiedTransactionsCount;
  final int demoTransactionsCount;

  double get totalRealizedRevenueBdt =>
      subscriptionRevenueBdt +
      assistanceRevenueBdt +
      mentorCommissionRevenueBdt;
}

/// Pure domain analytics calculator derived exclusively from live Firestore lists.
class RevenueAnalyticsCalculator {
  const RevenueAnalyticsCalculator._();

  static AdminRevenueMetrics compute({
    required List<UserProfile> users,
    required List<PaymentRecord> payments,
    required List<AssistanceRequest> assistanceRequests,
    required List<MentorBooking> mentorBookings,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();

    var totalStudents = 0;
    var freeUsers = 0;
    var proUsers = 0;
    var activeSubscriptions = 0;
    var expiredSubscriptions = 0;

    for (final user in users) {
      if (user.role == UserRole.student) {
        totalStudents++;
      }
      final subStatus = user.subscriptionStatus.trim().toLowerCase();
      final expiry = user.subscriptionExpiry;
      final isExpired =
          subStatus == 'premium' && expiry != null && !expiry.isAfter(clock);
      final isActive =
          subStatus == 'premium' && (expiry == null || expiry.isAfter(clock));

      if (isActive) {
        activeSubscriptions++;
        if (user.role == UserRole.student) proUsers++;
      } else {
        if (isExpired || subStatus == 'expired') {
          expiredSubscriptions++;
        }
        if (user.role == UserRole.student) freeUsers++;
      }
    }

    var subscriptionRevenueBdt = 0.0;
    var verifiedTxCount = 0;
    var demoTxCount = 0;
    var pendingCount = 0;
    var pendingAmount = 0.0;

    for (final p in payments) {
      final st = p.status.trim().toUpperCase();
      final prov = p.provider.trim().toLowerCase();
      if (st == 'PENDING' || st == 'INITIATED') {
        pendingCount++;
        pendingAmount += p.amount;
        continue;
      }
      if (st == 'VALID' || st == 'VALIDATED' || st == 'SUCCEEDED') {
        if (prov == 'demo') {
          demoTxCount++;
        } else {
          verifiedTxCount++;
          subscriptionRevenueBdt += p.amount;
        }
      }
    }

    var assistanceRevenueBdt = 0.0;
    for (final req in assistanceRequests) {
      if (req.status == AssistanceRequestStatus.pendingPayment) {
        pendingCount++;
        pendingAmount += req.amountBdt;
      } else if (req.status.isRevenueRealized) {
        assistanceRevenueBdt += req.amountBdt;
      }
    }

    var mentorCommissionRevenueBdt = 0.0;
    for (final booking in mentorBookings) {
      if (booking.status == MentorBookingStatus.pendingPayment) {
        pendingCount++;
        pendingAmount += booking.price;
      } else if (booking.status == MentorBookingStatus.confirmed ||
          booking.status == MentorBookingStatus.completed) {
        mentorCommissionRevenueBdt += booking.platformFee;
      }
    }

    return AdminRevenueMetrics(
      totalStudents: totalStudents,
      freeUsers: freeUsers,
      proUsers: proUsers,
      activeSubscriptions: activeSubscriptions,
      expiredSubscriptions: expiredSubscriptions,
      subscriptionRevenueBdt:
          double.parse(subscriptionRevenueBdt.toStringAsFixed(2)),
      assistanceRevenueBdt:
          double.parse(assistanceRevenueBdt.toStringAsFixed(2)),
      mentorCommissionRevenueBdt:
          double.parse(mentorCommissionRevenueBdt.toStringAsFixed(2)),
      pendingTransactionsCount: pendingCount,
      pendingTransactionsAmountBdt:
          double.parse(pendingAmount.toStringAsFixed(2)),
      verifiedTransactionsCount: verifiedTxCount,
      demoTransactionsCount: demoTxCount,
    );
  }
}
