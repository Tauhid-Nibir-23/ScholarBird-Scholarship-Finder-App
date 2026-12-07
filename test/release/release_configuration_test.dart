import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

class _ProdTestAuthRepo implements AuthRepository {
  @override
  AuthSessionUser? get currentUser => null;
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => null;
  @override
  Future<AuthSessionUser?> reloadCurrentUser() async => null;
  @override
  Future<void> sendEmailVerification() async {}
  @override
  Future<void> sendPasswordResetEmail(String email) async {}
  @override
  Future<AuthSessionUser> signInWithEmail(
          {required String email, required String password}) async =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthSessionUser> signUpStudent(
          {required String name,
          required String email,
          required String password,
          required String department,
          required String degree}) async =>
      throw UnimplementedError();
  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(null);
}

class _ProdTestUserRepo implements UserRepository {
  @override
  Future<UserProfile?> fetchProfile(String uid) async => null;
  @override
  Future<UserRole> resolveRole(String uid) async => UserRole.student;
  @override
  Future<void> setRole(String uid, UserRole role) async {}
  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {}
  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {}
  @override
  Stream<List<UserProfile>> watchAllUsers() => Stream.value(const []);
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(null);
}

class _ProdTestScholarshipRepo implements ScholarshipRepository {
  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => '';
  @override
  Future<void> deleteScholarship(String scholarshipId) async {}
  @override
  Future<Scholarship?> getById(String scholarshipId) async => null;
  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {}
  @override
  Future<void> updateScholarship(
      String scholarshipId, Map<String, dynamic> data) async {}
  @override
  Stream<Set<String>> watchSavedIds(String uid) => Stream.value(const {});
  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream.value(const []);
}

class _ProdTestAppRepo implements ApplicationRepository {
  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async =>
      const {};
  @override
  Future<void> updateChecklist(
      String uid, String applicationId, Map<String, bool> checklist) async {}
  @override
  Future<void> updateStatus(String uid, String applicationId, String status,
      {String? adminNotes}) async {}
  @override
  Future<bool> verifyApplication(
          {required String applicationId,
          required String status,
          String? notes,
          String? applicantMessage}) async =>
      false;
  @override
  Stream<List<ScholarshipApplication>> watchAllApplications() =>
      Stream.value(const []);
  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      Stream.value(const []);
}

class _ProdTestSubRepo implements SubscriptionRepository {
  @override
  Future<SubscriptionInfo> activatePlan(SubscriptionPlanId plan,
          {double? amount, String currency = 'BDT'}) async =>
      const SubscriptionInfo(status: 'free');
  @override
  Future<SubscriptionInfo> cancelSubscription() async =>
      const SubscriptionInfo(status: 'free');
  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) =>
      Stream.value(const []);
  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) =>
      Stream.value(const SubscriptionInfo(status: 'free'));
}

class _ProdTestCommunityRepo implements CommunityRepository {
  @override
  Future<void> addComment(
      {required String postId,
      required String authorId,
      required String authorName,
      required String body,
      String authorRole = 'student'}) async {}
  @override
  Future<String> createPost(
          {required String authorId,
          required String authorName,
          required String title,
          required String body,
          String authorRole = 'student',
          String channelId = 'general'}) async =>
      '';
  @override
  Future<void> deletePost(String postId) async {}
  @override
  Future<void> moderatePost(String postId,
      {required bool approve, String? rejectionReason}) async {}
  @override
  Future<void> toggleLike(String postId, String uid) async {}
  @override
  Future<void> updatePost(String postId,
      {required String title, required String body}) async {}
  @override
  Stream<List<CommunityPost>> watchApprovedPosts({String? channelId}) =>
      Stream.value(const []);
  @override
  Stream<List<CommunityComment>> watchComments(String postId) =>
      Stream.value(const []);
  @override
  Stream<List<CommunityPost>> watchPendingPosts() => Stream.value(const []);
}

class _ProdTestMentorRepo implements MentorRepository {
  @override
  Future<String> createBooking(MentorBooking booking) async => '';
  @override
  Future<List<Mentor>> fetchFacultyReferences() async => const [];
  @override
  Future<List<MentorPackage>> fetchPackages(String mentorId) async => const [];
  @override
  Future<void> updateBookingStatus(
      String bookingId, MentorBookingStatus status) async {}
  @override
  Stream<List<MentorProfile>> watchMentors({bool includeDisabled = false}) =>
      Stream.value(const []);
  @override
  Stream<List<MentorReview>> watchReviews(String mentorId) =>
      Stream.value(const []);
  @override
  Stream<List<MentorBooking>> watchUserBookings(String uid) =>
      Stream.value(const []);
}

class _ProdTestAiRepo implements AiRepository {
  @override
  Future<String> generateRaw(String prompt) async => '';
  @override
  Stream<String> generateRawStream(String prompt) => const Stream.empty();
  @override
  Future<bool> isConfigured() async => false;
  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
          UserProfile profile, List<Scholarship> scholarships) async =>
      const [];
}

class _ProdTestModerationRepo implements ModerationRepository {
  @override
  Future<void> applyModerationAction(
      {required ContentReport report,
      required ModerationAction action}) async {}
  @override
  Future<String> submitReport(
          {required ReportContentType contentType,
          String? contentId,
          required ReportReason reason,
          required String description}) async =>
      '';
  @override
  Stream<List<ContentReport>> watchReports() => Stream.value(const []);
}

class _ProdTestKnowledgeRepo implements KnowledgeRepository {
  @override
  Stream<List<ReferenceContact>> watchAcademicReferences(String uid) =>
      Stream.value(const []);
  @override
  Stream<List<JourneyPost>> watchJourneyPosts({bool publishedOnly = true}) =>
      Stream.value(const []);
  @override
  Stream<List<ReferenceResource>> watchReferenceResources(
          {bool publishedOnly = true}) =>
      Stream.value(const []);
}

class _ProdTestGw implements FunctionsGateway {
  @override
  Future<Map<String, dynamic>> call(String functionName,
          {Map<String, dynamic>? parameters}) async =>
      const {};
}

void main() {
  test(
      'AppEnvironment parses development, testing, and production flags safely',
      () {
    expect(AppEnvironment.parse('development'), AppEnvironment.development);
    expect(AppEnvironment.parse('testing'), AppEnvironment.testing);
    expect(AppEnvironment.parse('staging'), AppEnvironment.testing);
    expect(AppEnvironment.parse('production'), AppEnvironment.production);
    expect(AppEnvironment.parse('prod'), AppEnvironment.production);
    expect(AppEnvironment.parse(null), AppEnvironment.development);
  });

  test('Environment config files contain clean non-secret defaults per tier',
      () {
    for (final envName in ['development', 'testing', 'production']) {
      final file = File('config/env/$envName.json');
      expect(file.existsSync(), isTrue, reason: 'Missing $envName.json');
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(map['APP_ENV'], equals(envName));
      expect(map.containsKey('GEMINI_API_KEY'), isFalse);
      expect(map.containsKey('SSLCOMMERZ_STORE_PASSWORD'), isFalse);
      expect(map.containsKey('SUPABASE_SERVICE_ROLE_KEY'), isFalse);
      if (envName == 'production') {
        expect(map['ENABLE_DEMO_FEATURES'], equals('false'));
      }
    }
  });

  test(
      'Firebase Hosting config defines SPA rewrites and explicit cache headers',
      () {
    final jsonMap = jsonDecode(File('firebase.json').readAsStringSync())
        as Map<String, dynamic>;
    final hosting = jsonMap['hosting'] as Map<String, dynamic>;
    expect(hosting['public'], equals('apps/web/build/web'));
    final rewrites = hosting['rewrites'] as List<dynamic>;
    expect(
      rewrites
          .any((r) => r['source'] == '**' && r['destination'] == '/index.html'),
      isTrue,
    );
    final headers = hosting['headers'] as List<dynamic>;
    expect(headers.length, greaterThanOrEqualTo(3));
  });

  test(
      'Android Gradle config enforces minify, shrinkResources, and guarded signing',
      () {
    final gradle =
        File('apps/mobile/android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('isMinifyEnabled = true'));
    expect(gradle, contains('isShrinkResources = true'));
    expect(gradle, contains('requireReleaseSigning'));
    expect(gradle, contains('key.properties'));
    expect(File('apps/mobile/android/key.properties.example').existsSync(),
        isTrue);
    expect(File('apps/mobile/android/app/proguard-rules.pro').existsSync(),
        isTrue);
  });

  test('Windows runner metadata & Inno Setup installer script are configured',
      () {
    final rc = File('apps/desktop/windows/runner/Runner.rc').readAsStringSync();
    expect(rc, contains('"CompanyName", "ScholarBird"'));
    expect(rc, contains('"ProductName", "ScholarBird"'));
    expect(rc, isNot(contains('"com.example"')));
    expect(
      File('apps/desktop/windows/installer/scholarbird_setup.iss').existsSync(),
      isTrue,
    );
    expect(
      File('apps/desktop/windows/runner/resources/app_icon.ico').existsSync(),
      isTrue,
    );
  });

  test('CI & controlled release workflows guard production deployments', () {
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(ci, contains('dart format --output=none --set-exit-if-changed'));
    expect(ci, contains('build-windows'));
    expect(ci, contains('windows-latest'));
    expect(ci, isNot(contains('firebase deploy')));

    final release = File('.github/workflows/release.yml').readAsStringSync();
    expect(release, contains('workflow_dispatch:'));
    expect(release, contains('DEPLOY_PRODUCTION'));
    expect(release, contains('requireReleaseSigning=true'));
  });

  test(
      'Mobile and Desktop routers enforce RoleAuthGate on admin/moderator routes',
      () {
    for (final path in [
      'apps/mobile/lib/app/router/mobile_router.dart',
      'apps/desktop/lib/app/router/desktop_router.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, contains('case ScholarBirdRoutes.admin:'));
      expect(source, contains('case ScholarBirdRoutes.moderator:'));
      // Direct unguarded pushes in onGenerateRoute must not bypass EntryGate.
      final routeMethod = source.split('onGenerateRoute').last;
      expect(routeMethod, isNot(contains('AdminConsoleView(')));
      expect(routeMethod, isNot(contains('ModeratorWorkspaceView(')));
    }
  });

  testWidgets(
      'SubscriptionUpgradeView disables demo activation in production mode',
      (tester) async {
    final deps = ScholarBirdDependencies(
      config: const AppConfig(
        target: AppPlatformTarget.web,
        environment: AppEnvironment.production,
        enableDemoFeatures: false,
      ),
      authRepository: _ProdTestAuthRepo(),
      userRepository: _ProdTestUserRepo(),
      scholarshipRepository: _ProdTestScholarshipRepo(),
      applicationRepository: _ProdTestAppRepo(),
      subscriptionRepository: _ProdTestSubRepo(),
      communityRepository: _ProdTestCommunityRepo(),
      mentorRepository: _ProdTestMentorRepo(),
      aiRepository: _ProdTestAiRepo(),
      moderationRepository: _ProdTestModerationRepo(),
      knowledgeRepository: _ProdTestKnowledgeRepo(),
      functionsGateway: _ProdTestGw(),
    );

    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: deps,
        child: const MaterialApp(
          home: SubscriptionUpgradeView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
          'Production mode active: demo Pro activation is disabled'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Live Payment Gateway Pending'),
      200,
    );
    expect(find.text('Live Payment Gateway Pending'), findsOneWidget);
  });
}
