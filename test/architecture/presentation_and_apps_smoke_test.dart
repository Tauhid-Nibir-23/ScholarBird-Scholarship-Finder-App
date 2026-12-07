import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

class _FakeAuthRepo implements AuthRepository {
  @override
  AuthSessionUser? get currentUser => const AuthSessionUser(
        uid: 'u1',
        email: 'student@example.com',
        displayName: 'Test Student',
        emailVerified: true,
      );

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'jwt';

  @override
  Future<AuthSessionUser?> reloadCurrentUser() async => currentUser;

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<AuthSessionUser> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      currentUser!;

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthSessionUser> signUpStudent({
    required String name,
    required String email,
    required String password,
    required String department,
    required String degree,
  }) async =>
      currentUser!;

  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(currentUser);
}

class _FakeUserRepo implements UserRepository {
  @override
  Future<UserProfile?> fetchProfile(String uid) async => UserProfile(
        uid: uid,
        name: 'Test Student',
        email: 'student@example.com',
        degree: 'Postgraduate',
        country: 'Germany',
      );

  @override
  Future<UserRole> resolveRole(String uid) async => UserRole.student;

  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {}

  @override
  Future<void> setRole(String uid, UserRole role) async {}

  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {}

  @override
  Stream<List<UserProfile>> watchAllUsers() => Stream.value(const []);

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(UserProfile(
        uid: uid,
        name: 'Test Student',
        email: 'student@example.com',
        degree: 'Postgraduate',
        country: 'Germany',
      ));
}

class _FakeScholarshipRepo implements ScholarshipRepository {
  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => 's1';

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
      Stream.value(const [
        Scholarship(
          id: 's1',
          title: 'DAAD Postgraduate',
          country: 'Germany',
          degree: 'Master',
          funding: 'Full Funding',
          deadline: 'Oct 2026',
          description: 'Study in Germany',
        ),
      ]);
}

class _FakeApplicationRepo implements ApplicationRepository {
  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async => {};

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
      true;

  @override
  Stream<List<ScholarshipApplication>> watchAllApplications() =>
      Stream.value(const []);

  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      Stream.value(const []);
}

class _FakeSubscriptionRepo implements SubscriptionRepository {
  _FakeSubscriptionRepo({this.isPremium = false});
  final bool isPremium;

  @override
  Future<SubscriptionInfo> activatePlan(SubscriptionPlanId plan,
          {double? amount, String currency = 'BDT'}) async =>
      SubscriptionInfo(status: 'premium', plan: plan.id);

  @override
  Future<SubscriptionInfo> cancelSubscription() async =>
      const SubscriptionInfo(status: 'free');

  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) => Stream.value([
        PaymentRecord(
          transactionId: 'tx_1',
          plan: 'pro_six_months',
          planLabel: 'Pro 6 Months',
          amount: 4500,
          currency: 'BDT',
          status: 'VALID',
          provider: 'demo',
          createdAt: DateTime(2026, 11, 1),
        ),
      ]);

  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) => Stream.value(
        isPremium
            ? SubscriptionInfo(
                status: 'premium',
                plan: 'pro_six_months',
                expiry: DateTime.now().add(const Duration(days: 90)),
                gateway: 'demo',
              )
            : const SubscriptionInfo(status: 'free'),
      );
}

class _FakeCommunityRepo implements CommunityRepository {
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
      'p1';

  @override
  Future<void> updatePost(String postId,
      {required String title, required String body}) async {}

  @override
  Future<void> deletePost(String postId) async {}

  @override
  Future<void> moderatePost(String postId,
      {required bool approve, String? rejectionReason}) async {}

  @override
  Future<void> toggleLike(String postId, String uid) async {}

  @override
  Stream<List<CommunityPost>> watchApprovedPosts({String? channelId}) =>
      Stream.value(const []);

  @override
  Stream<List<CommunityComment>> watchComments(String postId) =>
      Stream.value(const []);

  @override
  Stream<List<CommunityPost>> watchPendingPosts() => Stream.value(const []);
}

class _FakeMentorRepo implements MentorRepository {
  @override
  Future<String> createBooking(MentorBooking booking) async => 'b1';

  @override
  Future<void> updateBookingStatus(
      String bookingId, MentorBookingStatus status) async {}

  @override
  Future<List<Mentor>> fetchFacultyReferences() async => const [];

  @override
  Future<List<MentorPackage>> fetchPackages(String mentorId) async => const [];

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

class _FakeAiRepo implements AiRepository {
  @override
  Future<String> generateRaw(String prompt) async => 'Generated output';

  @override
  Stream<String> generateRawStream(String prompt) =>
      Stream.value('Generated stream');

  @override
  Future<bool> isConfigured() async => true;

  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
          UserProfile profile, List<Scholarship> scholarships) async =>
      const [];
}

class _FakeModerationRepo implements ModerationRepository {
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
      'r1';

  @override
  Stream<List<ContentReport>> watchReports() => Stream.value(const []);
}

class _FakeKnowledgeRepo implements KnowledgeRepository {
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

class _FakeGateway implements FunctionsGateway {
  @override
  Future<Map<String, dynamic>> call(String functionName,
          {Map<String, dynamic>? parameters}) async =>
      {'ok': true};
}

ScholarBirdDependencies _buildDeps({bool isPremium = false}) =>
    ScholarBirdDependencies(
      config: const AppConfig(target: AppPlatformTarget.web),
      authRepository: _FakeAuthRepo(),
      userRepository: _FakeUserRepo(),
      scholarshipRepository: _FakeScholarshipRepo(),
      applicationRepository: _FakeApplicationRepo(),
      subscriptionRepository: _FakeSubscriptionRepo(isPremium: isPremium),
      communityRepository: _FakeCommunityRepo(),
      mentorRepository: _FakeMentorRepo(),
      aiRepository: _FakeAiRepo(),
      moderationRepository: _FakeModerationRepo(),
      knowledgeRepository: _FakeKnowledgeRepo(),
      functionsGateway: _FakeGateway(),
    );

Widget _wrapWithDeps(Widget child, {bool isPremium = false}) {
  final deps = _buildDeps(isPremium: isPremium);
  final controller = SubscriptionController(
    authRepository: deps.authRepository,
    subscriptionRepository: deps.subscriptionRepository,
  );
  return ScholarBirdScope(
    dependencies: deps,
    child: SubscriptionScope(
      controller: controller,
      child: MaterialApp(
        theme: ScholarBirdTheme.light(),
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets('Public SignUpView renders only student registration form',
      (tester) async {
    await tester.pumpWidget(
      _wrapWithDeps(SignUpView(onSignedUp: (_) {})),
    );
    expect(find.text('Create Student Account'), findsOneWidget);
    expect(find.text('Moderator'), findsNothing);
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets('AiAdvisorView locks top matches CTA for free users',
      (tester) async {
    await tester.pumpWidget(_wrapWithDeps(const AiAdvisorView()));
    await tester.pumpAndSettle();

    expect(find.text('Unlock AI Top Matches (Pro)'), findsOneWidget);
    await tester.tap(find.text('Unlock AI Top Matches (Pro)'));
    await tester.pumpAndSettle();
    expect(find.text('View Plans'), findsOneWidget);
  });

  testWidgets('ManageSubscriptionView streams payment history records',
      (tester) async {
    await tester.pumpWidget(
      _wrapWithDeps(const ManageSubscriptionView(), isPremium: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pro 6 Months'), findsOneWidget);
    expect(find.text('BDT 4500'), findsOneWidget);
  });

  testWidgets(
      'ScholarBirdAdaptiveShell switches between drawer and desktop rail',
      (tester) async {
    const destinations = [
      ScholarBirdNavDestination(
        id: 'home',
        label: 'Home',
        icon: Icons.home_outlined,
      ),
      ScholarBirdNavDestination(
        id: 'scholarships',
        label: 'Scholarships',
        icon: Icons.school_outlined,
      ),
    ];

    // Compact mobile viewport (< 840) uses AppBar + Drawer trigger.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: ScholarBirdAdaptiveShell(
          destinations: destinations,
          selectedIndex: 0,
          onSelect: (_) {},
          body: const Text('Body'),
        ),
      ),
    );
    expect(find.byIcon(Icons.menu), findsOneWidget);

    // Wide desktop viewport (>= 840) shows persistent sidebar.
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      MaterialApp(
        home: ScholarBirdAdaptiveShell(
          destinations: destinations,
          selectedIndex: 0,
          onSelect: (_) {},
          body: const Text('Body'),
        ),
      ),
    );
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.text('Scholarships'), findsOneWidget);
  });
}
