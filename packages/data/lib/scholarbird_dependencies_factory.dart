import 'package:scholarbird_core/scholarbird_core.dart';

import 'cache/local_chat_history_store.dart';
import 'datasources/functions_transport.dart';
import 'datasources/linux_rest_backend.dart';
import 'repositories/cloud_ai_repository.dart';
import 'repositories/firebase_auth_and_user_repository.dart';
import 'repositories/firebase_community_mentor_knowledge_repository.dart';
import 'repositories/firebase_monetization_repository.dart';
import 'repositories/firebase_notification_and_document_repository.dart';
import 'repositories/firebase_scholarship_and_application_repository.dart';
import 'repositories/firebase_subscription_repository.dart';
import 'repositories/http_scholarship_thumbnail_resolver.dart';

/// Assembles the full dependency container for Mobile, Web, and Desktop apps.
class ScholarBirdDependenciesFactory {
  const ScholarBirdDependenciesFactory._();

  static Future<ScholarBirdDependencies> create({
    required AppConfig config,
    String? webApiKey,
  }) async {
    LinuxFirebaseRestAdapter? linuxAdapter;
    if (CrossPlatformFunctionsGateway.usesRestFallback &&
        config.target == AppPlatformTarget.desktop &&
        webApiKey != null &&
        webApiKey.isNotEmpty) {
      linuxAdapter = LinuxFirebaseRestAdapter(
        apiKey: webApiKey,
        projectId: config.firebaseProjectId,
      );
      await linuxAdapter.restoreSession();
    }

    final functionsGateway = CrossPlatformFunctionsGateway(
      projectId: config.firebaseProjectId,
      region: config.functionsRegion,
      idTokenProvider: linuxAdapter != null ? linuxAdapter.getIdToken : null,
    );
    final authRepository = FirebaseAuthRepository(linuxAdapter: linuxAdapter);

    return ScholarBirdDependencies(
      config: config,
      authRepository: authRepository,
      userRepository: FirebaseUserRepository(
        functionsGateway: functionsGateway,
        linuxAdapter: linuxAdapter,
      ),
      scholarshipRepository:
          FirebaseScholarshipRepository(linuxAdapter: linuxAdapter),
      applicationRepository:
          FirebaseApplicationRepository(functionsGateway: functionsGateway),
      subscriptionRepository:
          FirebaseSubscriptionRepository(functionsGateway: functionsGateway),
      communityRepository: FirebaseCommunityRepository(),
      mentorRepository: FirebaseMentorRepository(),
      aiRepository: CloudAiRepository(
        functionsGateway: functionsGateway,
        geminiProxyUrl: config.geminiProxyUrl,
        geminiModel: config.geminiModel,
        idTokenProvider: ({bool forceRefresh = false}) =>
            authRepository.getIdToken(forceRefresh: forceRefresh),
      ),
      moderationRepository:
          FirebaseModerationRepository(functionsGateway: functionsGateway),
      knowledgeRepository: FirebaseKnowledgeRepository(),
      functionsGateway: functionsGateway,
      monetizationRepository: FirebaseMonetizationRepository(
        functionsGateway: functionsGateway,
      ),
      paymentGateway: ServerSslCommerzPaymentGateway(
        functionsGateway: functionsGateway,
      ),
      notificationRepository: FirebaseNotificationRepository(),
      documentRepository: FirebaseUserDocumentRepository(
        functionsGateway: functionsGateway,
      ),
      activityLogRepository: FirebaseAdminActivityLogRepository(),
      chatHistoryStore: LocalChatHistoryStore(),
      thumbnailResolver: HttpScholarshipThumbnailResolver(
        geminiProxyUrl: config.geminiProxyUrl,
        idTokenProvider: ({bool forceRefresh = false}) =>
            authRepository.getIdToken(forceRefresh: forceRefresh),
      ),
    );
  }
}
