import 'package:flutter/widgets.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../config/app_config.dart';

/// Container holding all domain repository implementations and platform config
/// wired at app startup in `apps/mobile`, `apps/web`, or `apps/desktop`.
class ScholarBirdDependencies {
  const ScholarBirdDependencies({
    required this.config,
    required this.authRepository,
    required this.userRepository,
    required this.scholarshipRepository,
    required this.applicationRepository,
    required this.subscriptionRepository,
    required this.communityRepository,
    required this.mentorRepository,
    required this.aiRepository,
    required this.moderationRepository,
    required this.knowledgeRepository,
    required this.functionsGateway,
    this.monetizationRepository,
    this.paymentGateway,
    this.notificationRepository,
    this.documentRepository,
    this.activityLogRepository,
    this.chatHistoryStore,
    this.thumbnailResolver,
  });

  final AppConfig config;
  final AuthRepository authRepository;
  final UserRepository userRepository;
  final ScholarshipRepository scholarshipRepository;
  final ApplicationRepository applicationRepository;
  final SubscriptionRepository subscriptionRepository;
  final CommunityRepository communityRepository;
  final MentorRepository mentorRepository;
  final AiRepository aiRepository;
  final ModerationRepository moderationRepository;
  final KnowledgeRepository knowledgeRepository;
  final FunctionsGateway functionsGateway;
  final MonetizationRepository? monetizationRepository;
  final PaymentGatewayProvider? paymentGateway;
  final NotificationRepository? notificationRepository;
  final UserDocumentRepository? documentRepository;
  final AdminActivityLogRepository? activityLogRepository;
  final ChatHistoryStore? chatHistoryStore;
  final ScholarshipThumbnailResolver? thumbnailResolver;
}

/// Inherited lookup exposing [ScholarBirdDependencies] to presentation widgets
/// without introducing Firebase/Supabase imports into `packages/presentation`.
class ScholarBirdScope extends InheritedWidget {
  const ScholarBirdScope({
    required this.dependencies,
    required super.child,
    super.key,
  });

  final ScholarBirdDependencies dependencies;

  static ScholarBirdDependencies of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<ScholarBirdScope>();
    assert(
      scope != null,
      'ScholarBirdScope missing above ${context.widget.runtimeType}.',
    );
    return scope!.dependencies;
  }

  static ScholarBirdDependencies? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ScholarBirdScope>()
      ?.dependencies;

  @override
  bool updateShouldNotify(ScholarBirdScope oldWidget) =>
      !identical(dependencies, oldWidget.dependencies);
}
