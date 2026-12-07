/// Canonical Firestore collection and route constants shared across ScholarBird.

const String kCollectionUsers = 'users';
const String kCollectionScholarships = 'scholarships';
const String kCollectionApplications = 'applications';
const String kCollectionActivityLogs = 'activity_logs';
const String kCollectionNotifications = 'notifications';
const String kCollectionReferencePoints = 'reference_points';
const String kCollectionMentorsMarketplace = 'mentors_marketplace';
const String kCollectionMentorPackages = 'mentor_packages';
const String kCollectionMentorBookings = 'mentor_bookings';
const String kCollectionMentorReviews = 'mentor_reviews';
const String kCollectionReferenceResources = 'reference_resources';
const String kCollectionJourneyPosts = 'journey_posts';
const String kCollectionCommunityPosts = 'community_posts';
const String kCollectionContentReports = 'content_reports';
const String kCollectionAssistanceRequests = 'assistance_requests';

abstract final class ScholarBirdRoutes {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String signup = '/signup';
  static const String verifyEmail = '/verify-email';
  static const String home = '/home';
  static const String scholarships = '/scholarships';
  static const String scholarshipDetails = '/scholarship-details';
  static const String applications = '/applications';
  static const String saved = '/saved';
  static const String profile = '/profile';
  static const String community = '/community';
  static const String aiAdvisor = '/ai-advisor';
  static const String sopGenerator = '/sop-generator';
  static const String profileAnalysis = '/profile-analysis';
  static const String aiChat = '/ai-chat';
  static const String mentors = '/mentors';
  static const String resources = '/resources';
  static const String journey = '/journey';
  static const String subscription = '/subscription';
  static const String admin = '/admin';
  static const String moderator = '/moderator';
}
