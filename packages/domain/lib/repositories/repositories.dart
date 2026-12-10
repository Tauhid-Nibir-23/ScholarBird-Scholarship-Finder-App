import '../entities/ai_hub.dart';
import '../entities/application.dart';
import '../entities/community.dart';
import '../entities/knowledge_and_references.dart';
import '../entities/mentor.dart';
import '../entities/moderation.dart';
import '../entities/monetization.dart';
import '../entities/notification_and_document.dart';
import '../entities/scholarship.dart';
import '../entities/subscription.dart';
import '../entities/user_profile.dart';
import '../entities/user_role.dart';
import '../services/moderation_domain_service.dart';

/// Authenticated identity snapshot exposed by [AuthRepository].
class AuthSessionUser {
  const AuthSessionUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.emailVerified,
    this.photoUrl = '',
  });

  final String uid;
  final String email;
  final String displayName;
  final bool emailVerified;
  final String photoUrl;
}

/// Abstracts authentication operations across Firebase Auth native SDKs and
/// REST adapters (e.g., Linux desktop).
abstract interface class AuthRepository {
  AuthSessionUser? get currentUser;
  Stream<AuthSessionUser?> watchAuthState();
  Future<AuthSessionUser> signInWithEmail({
    required String email,
    required String password,
  });
  Future<AuthSessionUser> signUpStudent({
    required String name,
    required String email,
    required String password,
    required String department,
    required String degree,
  });
  Future<void> signOut();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> sendEmailVerification();
  Future<AuthSessionUser?> reloadCurrentUser();
  Future<String?> getIdToken({bool forceRefresh = false});
}

abstract interface class UserRepository {
  Stream<UserProfile?> watchProfile(String uid);
  Future<UserProfile?> fetchProfile(String uid);
  Future<UserRole> resolveRole(String uid);
  Future<void> updateProfile(String uid, Map<String, dynamic> fields);
  Stream<List<UserProfile>> watchAllUsers();
  Future<void> setRole(String uid, UserRole role);
  Future<void> setSuspended(String uid, bool suspended, {String? reason});
}

/// Optional profile avatar upload/removal capability implemented by
/// production user repositories without breaking existing test doubles.
abstract interface class ProfilePhotoRepository {
  Future<String> uploadProfilePhoto({
    required String uid,
    required List<int> bytes,
    String contentType = 'image/jpeg',
  });
  Future<void> removeProfilePhoto(String uid);
}

/// Optional admin broadcast notification composer capability implemented by
/// production notification repositories without breaking existing test doubles.
abstract interface class AdminNotificationComposerRepository {
  Future<String> broadcastNotification({
    required String title,
    required String body,
    required String audienceType,
    String? audienceValue,
    String? actionUrl,
  });
}

/// Optional admin Mentor Hub CRUD capability implemented cleanly by
/// production mentor repositories without breaking existing test doubles.
abstract interface class AdminMentorCrudRepository {
  Future<String> createMentor(Map<String, dynamic> data);
  Future<void> updateMentor(String mentorId, Map<String, dynamic> data);
  Future<void> deleteMentor(String mentorId);
}

/// Optional admin Reference Resource & Journey CRUD capability implemented cleanly
/// by production knowledge repositories without breaking existing test doubles.
abstract interface class AdminKnowledgeCrudRepository {
  Future<String> createReferenceResource(Map<String, dynamic> data);
  Future<void> updateReferenceResource(
    String resourceId,
    Map<String, dynamic> data,
  );
  Future<void> deleteReferenceResource(String resourceId);
  Future<String> createJourneyPost(Map<String, dynamic> data);
  Future<void> updateJourneyPost(String postId, Map<String, dynamic> data);
  Future<void> deleteJourneyPost(String postId);
}

/// Read-only audit entry from `activity_logs` written by Cloud Functions.
class AdminActivityLogEntry {
  const AdminActivityLogEntry({
    required this.id,
    required this.action,
    this.actor = '',
    this.target = '',
    this.details = '',
    this.createdAt,
  });

  final String id;
  final String action;
  final String actor;
  final String target;
  final String details;
  final DateTime? createdAt;
}

/// Repository streaming read-only Cloud Functions audit entries (`activity_logs`).
abstract interface class AdminActivityLogRepository {
  Stream<List<AdminActivityLogEntry>> watchActivityLogs({int limit = 100});
}

abstract interface class ScholarshipRepository {
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false});
  Future<Scholarship?> getById(String scholarshipId);
  Stream<Set<String>> watchSavedIds(String uid);
  Future<void> toggleSaved(String uid, String scholarshipId);
  Future<String> createScholarship(Map<String, dynamic> data);
  Future<void> updateScholarship(
    String scholarshipId,
    Map<String, dynamic> data,
  );
  Future<void> deleteScholarship(String scholarshipId);
}

/// Optional server-side pagination and local cache interface implemented by
/// production scholarship repositories without breaking existing test doubles.
abstract interface class PaginatedScholarshipRepository {
  Future<ScholarshipPage> fetchScholarshipsPage({
    int limit = 20,
    Object? cursor,
    bool includeHidden = false,
    String? country,
    String? degree,
    String? subject,
  });

  Future<List<Scholarship>> loadCachedScholarships();
}

/// Unified pagination and cache helpers usable on any [ScholarshipRepository].
extension ScholarshipRepositoryPaginationExt on ScholarshipRepository {
  Future<ScholarshipPage> fetchPage({
    int limit = 20,
    Object? cursor,
    bool includeHidden = false,
    String? country,
    String? degree,
    String? subject,
  }) async {
    final Object self = this;
    if (self is PaginatedScholarshipRepository) {
      return self.fetchScholarshipsPage(
        limit: limit,
        cursor: cursor,
        includeHidden: includeHidden,
        country: country,
        degree: degree,
        subject: subject,
      );
    }
    final all = await watchScholarships(includeHidden: includeHidden).first;
    final offset = cursor is int ? cursor : 0;
    final slice = all.skip(offset).take(limit).toList();
    final nextOffset = offset + slice.length;
    return ScholarshipPage(
      items: slice,
      nextCursor: nextOffset < all.length ? nextOffset : null,
      hasMore: nextOffset < all.length,
    );
  }

  Future<List<Scholarship>> getCachedScholarships() async {
    final Object self = this;
    if (self is PaginatedScholarshipRepository) {
      return self.loadCachedScholarships();
    }
    return const <Scholarship>[];
  }
}

abstract interface class ApplicationRepository {
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid);
  Stream<List<ScholarshipApplication>> watchAllApplications();
  Future<Map<String, dynamic>> startTracking(String scholarshipId);
  Future<void> updateChecklist(
    String uid,
    String applicationId,
    Map<String, bool> checklist,
  );
  Future<void> updateStatus(
    String uid,
    String applicationId,
    String status, {
    String? adminNotes,
  });
  Future<bool> verifyApplication({
    required String applicationId,
    required String status,
    String? notes,
    String? applicantMessage,
  });
}

/// Optional capability interface for Moderator-scoped application reviews
/// reading the canonical top-level `/applications` queue without unrestricted
/// private user directory access and mutating only via `verifyApplication`.
abstract interface class ModeratorApplicationReviewRepository {
  Stream<List<ScholarshipApplication>> watchModeratorReviewQueue();
  Future<bool> submitModeratorReview({
    required String applicationId,
    required String status,
    String? notes,
    String? moderationNote,
    bool escalatedToAdmin = false,
    String? escalationNote,
    String? applicantMessage,
  });
}

abstract interface class SubscriptionRepository {
  Stream<SubscriptionInfo> watchSubscription(String uid);
  Future<SubscriptionInfo> activatePlan(
    SubscriptionPlanId plan, {
    double? amount,
    String currency = 'BDT',
  });
  Future<SubscriptionInfo> cancelSubscription();
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid);
}

abstract interface class CommunityRepository {
  Stream<List<CommunityPost>> watchApprovedPosts({String? channelId});
  Stream<List<CommunityPost>> watchPendingPosts();
  Future<String> createPost({
    required String authorId,
    required String authorName,
    required String title,
    required String body,
    String authorRole = 'student',
    String channelId = 'general',
  });
  Future<void> updatePost(
    String postId, {
    required String title,
    required String body,
  });
  Future<void> deletePost(String postId);
  Future<void> toggleLike(String postId, String uid);
  Stream<List<CommunityComment>> watchComments(String postId);
  Future<void> addComment({
    required String postId,
    required String authorId,
    required String authorName,
    required String body,
    String authorRole = 'student',
  });
  Future<void> moderatePost(
    String postId, {
    required bool approve,
    String? rejectionReason,
  });
}

abstract interface class MentorRepository {
  Stream<List<MentorProfile>> watchMentors({bool includeDisabled = false});
  Future<List<MentorPackage>> fetchPackages(String mentorId);
  Stream<List<MentorBooking>> watchUserBookings(String uid);
  Future<String> createBooking(MentorBooking booking);
  Future<void> updateBookingStatus(
    String bookingId,
    MentorBookingStatus status,
  );
  Stream<List<MentorReview>> watchReviews(String mentorId);
  Future<List<Mentor>> fetchFacultyReferences();
}

abstract interface class AiRepository {
  Future<bool> isConfigured();
  Future<List<ScholarshipRecommendation>> recommendScholarships(
    UserProfile profile,
    List<Scholarship> scholarships,
  );
  Future<String> generateRaw(String prompt);
  Stream<String> generateRawStream(String prompt);
}

/// Optional multimodal vision capability implemented cleanly by production AI
/// repositories for camera/poster scholarship extraction without breaking
/// existing test doubles.
abstract interface class MultimodalAiRepository {
  Future<String> generateFromImage({
    required String prompt,
    required List<int> imageBytes,
    String mimeType = 'image/jpeg',
    String? responseMimeType,
  });
}

/// Optional capability interface allowing AI repositories that target a backend
/// proxy supporting separate system instructions (such as the Cloudflare Worker)
/// to pass [systemInstruction] explicitly alongside the turn prompt.
abstract interface class SystemPromptAiRepository {
  Future<String> generateRawWithSystem(
    String prompt, {
    String? systemInstruction,
  });

  Stream<String> generateRawStreamWithSystem(
    String prompt, {
    String? systemInstruction,
  });
}

/// Optional scholarship banner upload capability backed by Supabase
/// `scholarship-banners` storage without breaking test doubles.
abstract interface class ScholarshipBannerRepository {
  Future<String> uploadScholarshipBanner({
    required String fileName,
    required List<int> bytes,
    String contentType = 'image/jpeg',
  });
}

/// Result returned when resolving a real scholarship/university thumbnail from
/// an official scholarship webpage or Wikimedia campus records.
class ResolvedScholarshipThumbnail {
  const ResolvedScholarshipThumbnail({
    required this.imageUrl,
    this.source = 'webpage',
    this.candidates = const <String>[],
  });

  final String imageUrl;
  final String source;
  final List<String> candidates;
}

/// Optional resolver that fetches a scholarship/university card thumbnail URL
/// from an official webpage URL or university metadata.
abstract interface class ScholarshipThumbnailResolver {
  Future<ResolvedScholarshipThumbnail?> resolveThumbnail({
    String? officialUrl,
    String? university,
    String? country,
    String? title,
  });
}

/// Per-user local storage contract for ScholarBird AI Chat history.
abstract interface class ChatHistoryStore {
  Future<List<ChatMessage>> load(String uid);
  Future<void> save(String uid, List<ChatMessage> messages);
  Future<void> clear(String uid);
}

abstract interface class ModerationRepository {
  Stream<List<ContentReport>> watchReports();
  Future<String> submitReport({
    required ReportContentType contentType,
    String? contentId,
    required ReportReason reason,
    required String description,
  });
  Future<void> applyModerationAction({
    required ContentReport report,
    required ModerationAction action,
  });
}

abstract interface class FunctionsGateway {
  Future<Map<String, dynamic>> call(
    String functionName, {
    Map<String, dynamic>? parameters,
  });
}

abstract interface class KnowledgeRepository {
  Stream<List<JourneyPost>> watchJourneyPosts({bool publishedOnly = true});
  Stream<List<ReferenceResource>> watchReferenceResources({
    bool publishedOnly = true,
  });
  Stream<List<ReferenceContact>> watchAcademicReferences(String uid);
}

/// Manages paid Application Assistance lifecycle, server-verified billing,
/// and live Admin revenue/transaction streams (no synthetic data).
abstract interface class MonetizationRepository {
  Stream<List<AssistanceRequest>> watchUserAssistanceRequests(String uid);
  Stream<List<AssistanceRequest>> watchAllAssistanceRequests();
  Stream<List<MentorBooking>> watchAllMentorBookings();
  Stream<List<PaymentRecord>> watchAllPaymentRecords();

  Future<AssistanceRequest> createAssistanceRequest({
    required AssistanceServiceType serviceType,
    String? scholarshipId,
    String? scholarshipTitle,
    String? notes,
  });

  Future<void> confirmAssistancePayment({
    required String requestId,
    required String valId,
    required String tranId,
  });

  Future<void> updateAssistanceStatus({
    required String requestId,
    required AssistanceRequestStatus status,
  });

  Future<void> confirmMentorBookingPayment({
    required String bookingId,
    required String valId,
    required String tranId,
  });
}

abstract interface class NotificationRepository {
  Stream<List<AppNotification>> watchNotifications();
  Stream<Set<String>> watchReadIds(String uid);
  Future<void> markAsRead(String uid, String notificationId);
}

abstract interface class UserDocumentRepository {
  Stream<List<UserDocumentRecord>> watchDocuments(String uid);
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required List<int> bytes,
    String? contentType,
  });
  Future<String> getSignedDownloadUrl({required String documentType});
  Future<void> deleteDocument({required String documentType});
}
