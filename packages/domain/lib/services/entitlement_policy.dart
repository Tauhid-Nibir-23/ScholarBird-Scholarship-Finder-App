import '../entities/mentor.dart';
import '../entities/scholarship.dart';
import '../entities/subscription.dart';
import '../entities/user_role.dart';

/// Centralized source of truth for Free vs Pro tier privileges across
/// Scholarships, AI Hub, Applications, Community, and Mentors.
class EntitlementPolicy {
  const EntitlementPolicy._();

  /// Free students are limited to the first 50 scholarships in the catalogue.
  static const int freeCatalogueLimit = 50;

  static bool hasFullAccess(
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) {
    if (role.isStaff) return true;
    if (subscription == null) return false;
    if (subscription.status.trim().toLowerCase() != 'premium') return false;
    final exp = subscription.expiry;
    if (exp == null) return true;
    return exp.isAfter(now ?? DateTime.now());
  }

  /// Caps the scholarship catalogue to the first 50 records for Free students,
  /// while exposing the full catalogue to Pro members and staff.
  static List<Scholarship> visibleScholarships(
    List<Scholarship> all,
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) {
    if (hasFullAccess(subscription, role: role, now: now)) {
      return all;
    }
    if (all.length <= freeCatalogueLimit) return all;
    return all.take(freeCatalogueLimit).toList(growable: false);
  }

  static bool isCatalogueTruncated(
    int totalAvailable,
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) =>
      !hasFullAccess(subscription, role: role, now: now) &&
      totalAvailable > freeCatalogueLimit;

  static bool canAccessFeature(
    PremiumFeatureKey feature,
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) =>
      hasFullAccess(subscription, role: role, now: now);

  static bool canPublishCommunityPost(
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) =>
      hasFullAccess(subscription, role: role, now: now);

  static bool canStartApplicationTracking(
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) =>
      hasFullAccess(subscription, role: role, now: now);

  static bool canBookMentor(
    MentorProfile mentor,
    SubscriptionInfo? subscription, {
    UserRole role = UserRole.student,
    DateTime? now,
  }) =>
      !mentor.premiumOnly || hasFullAccess(subscription, role: role, now: now);
}
