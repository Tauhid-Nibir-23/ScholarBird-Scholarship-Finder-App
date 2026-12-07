import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

class _MonetizationTestBackend {
  final List<UserProfile> users = [
    const UserProfile(
      uid: 's_free',
      name: 'Free Student',
      email: 'free@scholarbird.app',
      role: UserRole.student,
      subscriptionStatus: 'free',
    ),
    UserProfile(
      uid: 's_pro',
      name: 'Pro Student',
      email: 'pro@scholarbird.app',
      role: UserRole.student,
      subscriptionStatus: 'premium',
      subscriptionExpiry: DateTime.now().add(const Duration(days: 60)),
    ),
    UserProfile(
      uid: 's_expired',
      name: 'Expired Student',
      email: 'expired@scholarbird.app',
      role: UserRole.student,
      subscriptionStatus: 'premium',
      subscriptionExpiry: DateTime.now().subtract(const Duration(days: 3)),
    ),
    const UserProfile(
      uid: 'admin_1',
      name: 'Admin',
      email: 'admin@scholarbird.app',
      role: UserRole.admin,
    ),
  ];

  final List<PaymentRecord> payments = [
    PaymentRecord(
      transactionId: 'tx_ssl_1',
      plan: 'pro_six_months',
      planLabel: 'Pro 6 Months',
      amount: 4500,
      currency: 'BDT',
      status: 'VALID',
      provider: 'sslcommerz',
      createdAt: DateTime(2026, 12, 1),
    ),
    PaymentRecord(
      transactionId: 'tx_demo_1',
      plan: 'pro_monthly',
      planLabel: 'Pro Monthly',
      amount: 990,
      currency: 'BDT',
      status: 'VALID',
      provider: 'demo',
      createdAt: DateTime(2026, 12, 1),
    ),
  ];

  final List<AssistanceRequest> assistanceRequests = [
    AssistanceRequest(
      id: 'ar_1',
      userId: 's_free',
      userEmail: 'free@scholarbird.app',
      serviceType: AssistanceServiceType.fullReview,
      amountBdt: 2500,
      status: AssistanceRequestStatus.paid,
      createdAt: DateTime(2026, 12, 1),
    ),
    AssistanceRequest(
      id: 'ar_pending',
      userId: 's_free',
      userEmail: 'free@scholarbird.app',
      serviceType: AssistanceServiceType.sopReview,
      amountBdt: 1200,
      status: AssistanceRequestStatus.pendingPayment,
      createdAt: DateTime(2026, 12, 2),
    ),
  ];

  final List<MentorBooking> bookings = [
    MentorBooking(
      id: 'bk_1',
      mentorId: 'm_1',
      userId: 's_pro',
      packageId: 'pkg_1',
      packageName: 'Review',
      price: 2000,
      currency: 'BDT',
      status: MentorBookingStatus.completed,
      createdAt: DateTime(2026, 12, 1),
      platformFee: 300,
      mentorPayout: 1700,
    ),
    MentorBooking(
      id: 'bk_pending',
      mentorId: 'm_1',
      userId: 's_free',
      packageId: 'pkg_2',
      packageName: 'Quick Chat',
      price: 500,
      currency: 'BDT',
      status: MentorBookingStatus.pendingPayment,
      createdAt: DateTime(2026, 12, 2),
      platformFee: 75,
      mentorPayout: 425,
    ),
  ];

  final List<Scholarship> sixtyScholarships = List.generate(
    60,
    (i) => Scholarship(
      id: 's_$i',
      title: 'Scholarship Opportunity #${i + 1}',
      country: i.isEven ? 'Germany' : 'Canada',
      degree: 'Master',
      field: 'Computer Science',
      funding: 'Fully Funded',
      deadline: '2026-12-31',
      description: 'Merit-based international award.',
    ),
  );
}

class _FakeAuth implements AuthRepository {
  AuthSessionUser user = const AuthSessionUser(
    uid: 's_free',
    email: 'free@scholarbird.app',
    displayName: 'Free Student',
    emailVerified: true,
  );
  @override
  AuthSessionUser? get currentUser => user;
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'jwt';
  @override
  Future<AuthSessionUser?> reloadCurrentUser() async => user;
  @override
  Future<void> sendEmailVerification() async {}
  @override
  Future<void> sendPasswordResetEmail(String email) async {}
  @override
  Future<AuthSessionUser> signInWithEmail(
          {required String email, required String password}) async =>
      user;
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthSessionUser> signUpStudent(
          {required String name,
          required String email,
          required String password,
          required String department,
          required String degree}) async =>
      user;
  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(user);
}

class _FakeUsers implements UserRepository {
  _FakeUsers(this.b);
  final _MonetizationTestBackend b;
  @override
  Future<UserProfile?> fetchProfile(String uid) async =>
      b.users.firstWhere((u) => u.uid == uid);
  @override
  Future<UserRole> resolveRole(String uid) async =>
      (await fetchProfile(uid))?.role ?? UserRole.student;
  @override
  Future<void> setRole(String uid, UserRole role) async {}
  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {}
  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {}
  @override
  Stream<List<UserProfile>> watchAllUsers() => Stream.value(b.users);
  @override
  Stream<UserProfile?> watchProfile(String uid) =>
      Stream.value(b.users.firstWhere((u) => u.uid == uid));
}

class _FakeScholarships implements ScholarshipRepository {
  _FakeScholarships(this.b);
  final _MonetizationTestBackend b;
  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => 'new';
  @override
  Future<void> deleteScholarship(String scholarshipId) async {}
  @override
  Future<Scholarship?> getById(String scholarshipId) async =>
      b.sixtyScholarships.first;
  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {}
  @override
  Future<void> updateScholarship(
      String scholarshipId, Map<String, dynamic> data) async {}
  @override
  Stream<Set<String>> watchSavedIds(String uid) => Stream.value(const {});
  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream.value(b.sixtyScholarships);
}

class _FakeApps implements ApplicationRepository {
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

class _FakeSub implements SubscriptionRepository {
  _FakeSub(this.info);
  SubscriptionInfo info;
  final _ctrl = StreamController<SubscriptionInfo>.broadcast();
  @override
  Future<SubscriptionInfo> activatePlan(SubscriptionPlanId plan,
          {double? amount, String currency = 'BDT'}) async =>
      info;
  @override
  Future<SubscriptionInfo> cancelSubscription() async =>
      const SubscriptionInfo(status: 'free');
  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) =>
      Stream.value(const []);
  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) async* {
    yield info;
    yield* _ctrl.stream;
  }
}

class _FakeCommunity implements CommunityRepository {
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

class _FakeMentors implements MentorRepository {
  @override
  Future<String> createBooking(MentorBooking booking) async => 'b1';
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

class _FakeAi implements AiRepository {
  @override
  Future<String> generateRaw(String prompt) async => 'ok';
  @override
  Stream<String> generateRawStream(String prompt) => Stream.value('ok');
  @override
  Future<bool> isConfigured() async => true;
  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
          UserProfile profile, List<Scholarship> scholarships) async =>
      const [];
}

class _FakeModeration implements ModerationRepository {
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

class _FakeKnowledge implements KnowledgeRepository {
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

class _GatewayRecorder implements FunctionsGateway {
  final List<Map<String, dynamic>> calls = [];
  String statusResponse = 'processing';

  @override
  Future<Map<String, dynamic>> call(
    String functionName, {
    Map<String, dynamic>? parameters,
  }) async {
    calls.add({'fn': functionName, 'params': parameters ?? const {}});
    if (functionName == 'createPaymentSession') {
      return <String, dynamic>{
        'ok': true,
        'transactionId': 'SB_TEST_100',
        'checkoutUrl': 'https://sandbox.sslcommerz.com/EasyCheckOut/sess_100',
        'sessionKey': 'sess_100',
        'amount': 4500,
        'currency': 'BDT',
        'status': 'processing',
        'isSandbox': true,
      };
    }
    if (functionName == 'getPaymentTransactionStatus') {
      return <String, dynamic>{
        'ok': true,
        'transactionId': 'SB_TEST_100',
        'status': statusResponse,
        'category': 'pro_membership',
        'referenceId': 'pro_six_months',
        'amount': 4500,
        'currency': 'BDT',
        'provider': 'sslcommerz',
      };
    }
    return <String, dynamic>{'ok': true};
  }
}

class _FakeGateway implements FunctionsGateway {
  @override
  Future<Map<String, dynamic>> call(String functionName,
          {Map<String, dynamic>? parameters}) async =>
      {'ok': true};
}

class _FakeMonetization implements MonetizationRepository {
  _FakeMonetization(this.b);
  final _MonetizationTestBackend b;
  final _reqCtrl = StreamController<List<AssistanceRequest>>.broadcast();

  @override
  Future<void> confirmAssistancePayment(
      {required String requestId,
      required String valId,
      required String tranId}) async {}

  @override
  Future<void> confirmMentorBookingPayment(
      {required String bookingId,
      required String valId,
      required String tranId}) async {}

  @override
  Future<AssistanceRequest> createAssistanceRequest(
      {required AssistanceServiceType serviceType,
      String? scholarshipId,
      String? scholarshipTitle,
      String? notes}) async {
    final created = AssistanceRequest(
      id: 'ar_new_${b.assistanceRequests.length}',
      userId: 's_free',
      userEmail: 'free@scholarbird.app',
      serviceType: serviceType,
      scholarshipTitle: scholarshipTitle ?? '',
      notes: notes ?? '',
      amountBdt: serviceType.priceBdt.toDouble(),
      status: AssistanceRequestStatus.pendingPayment,
      createdAt: DateTime.now(),
    );
    b.assistanceRequests.insert(0, created);
    _reqCtrl.add(List.of(b.assistanceRequests));
    return created;
  }

  @override
  Future<void> updateAssistanceStatus(
      {required String requestId,
      required AssistanceRequestStatus status}) async {}

  @override
  Stream<List<AssistanceRequest>> watchAllAssistanceRequests() async* {
    yield List.of(b.assistanceRequests);
    yield* _reqCtrl.stream;
  }

  @override
  Stream<List<MentorBooking>> watchAllMentorBookings() =>
      Stream.value(b.bookings);

  @override
  Stream<List<PaymentRecord>> watchAllPaymentRecords() =>
      Stream.value(b.payments);

  @override
  Stream<List<AssistanceRequest>> watchUserAssistanceRequests(
      String uid) async* {
    yield b.assistanceRequests.where((r) => r.userId == uid).toList();
    yield* _reqCtrl.stream
        .map((list) => list.where((r) => r.userId == uid).toList());
  }
}

void main() {
  group('EntitlementPolicy central business rules', () {
    test('caps Free students at first 50 scholarships and unlocks Pro/Staff',
        () {
      final list = List.generate(
        60,
        (i) => Scholarship(
          id: '$i',
          title: 'S$i',
          country: 'UK',
          degree: 'Master',
          funding: 'Full',
          deadline: '2026',
          description: 'Award description.',
        ),
      );
      const free = SubscriptionInfo(status: 'free');
      final pro = SubscriptionInfo(
        status: 'premium',
        expiry: DateTime.now().add(const Duration(days: 10)),
      );
      final expired = SubscriptionInfo(
        status: 'premium',
        expiry: DateTime.now().subtract(const Duration(minutes: 1)),
      );

      expect(EntitlementPolicy.visibleScholarships(list, free).length, 50);
      expect(EntitlementPolicy.isCatalogueTruncated(60, free), isTrue);
      expect(EntitlementPolicy.visibleScholarships(list, expired).length, 50);
      expect(EntitlementPolicy.visibleScholarships(list, pro).length, 60);
      expect(
        EntitlementPolicy.visibleScholarships(
          list,
          free,
          role: UserRole.admin,
        ).length,
        60,
      );

      expect(
        EntitlementPolicy.canAccessFeature(
            PremiumFeatureKey.aiRecommendations, expired),
        isFalse,
      );
      expect(EntitlementPolicy.canPublishCommunityPost(pro), isTrue);
      expect(EntitlementPolicy.canPublishCommunityPost(free), isFalse);
      expect(
        EntitlementPolicy.canBookMentor(
          const MentorProfile(id: 'm', name: 'M', premiumOnly: true),
          free,
        ),
        isFalse,
      );
    });
  });

  group('RevenueAnalyticsCalculator live computations', () {
    test(
        'computes real student, subscription, assistance, mentor & pending metrics',
        () {
      final b = _MonetizationTestBackend();
      final m = RevenueAnalyticsCalculator.compute(
        users: b.users,
        payments: b.payments,
        assistanceRequests: b.assistanceRequests,
        mentorBookings: b.bookings,
      );

      expect(m.totalStudents, equals(3));
      expect(m.freeUsers, equals(2));
      expect(m.proUsers, equals(1));
      expect(m.activeSubscriptions, equals(1));
      expect(m.expiredSubscriptions, equals(1));
      expect(m.subscriptionRevenueBdt,
          equals(4500)); // demo excluded from cash revenue
      expect(m.verifiedTransactionsCount, equals(1));
      expect(m.demoTransactionsCount, equals(1));
      expect(m.assistanceRevenueBdt, equals(2500));
      expect(m.mentorCommissionRevenueBdt, equals(300));
      expect(m.pendingTransactionsCount, equals(2));
      expect(m.pendingTransactionsAmountBdt, equals(1700));
    });
  });

  group(
      'Monetization UI flows (Discovery 50 limit, Assistance & Admin Finance)',
      () {
    testWidgets(
        'Free user sees 50 of 60 scholarships + Upgrade CTA; Pro sees all 60',
        (tester) async {
      final b = _MonetizationTestBackend();
      final auth = _FakeAuth();
      final sub = _FakeSub(const SubscriptionInfo(status: 'free'));
      final deps = ScholarBirdDependencies(
        config: const AppConfig(target: AppPlatformTarget.web),
        authRepository: auth,
        userRepository: _FakeUsers(b),
        scholarshipRepository: _FakeScholarships(b),
        applicationRepository: _FakeApps(),
        subscriptionRepository: sub,
        communityRepository: _FakeCommunity(),
        mentorRepository: _FakeMentors(),
        aiRepository: _FakeAi(),
        moderationRepository: _FakeModeration(),
        knowledgeRepository: _FakeKnowledge(),
        functionsGateway: _FakeGateway(),
        monetizationRepository: _FakeMonetization(b),
      );
      final subCtrl = SubscriptionController(
        authRepository: auth,
        subscriptionRepository: sub,
      );

      await tester.pumpWidget(
        ScholarBirdScope(
          dependencies: deps,
          child: SubscriptionScope(
            controller: subCtrl,
            child: MaterialApp(
              theme: ScholarBirdTheme.light(),
              home: const Scaffold(body: ScholarshipDiscoveryView()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
            'Free plan displays the first 50 of 60 scholarships'),
        findsOneWidget,
      );
      subCtrl.dispose();
    });

    testWidgets(
        'AssistanceRequestsView creates request and Admin Revenue tab displays real metrics',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final b = _MonetizationTestBackend();
      final auth = _FakeAuth();
      final sub = _FakeSub(const SubscriptionInfo(status: 'free'));
      final deps = ScholarBirdDependencies(
        config: const AppConfig(target: AppPlatformTarget.web),
        authRepository: auth,
        userRepository: _FakeUsers(b),
        scholarshipRepository: _FakeScholarships(b),
        applicationRepository: _FakeApps(),
        subscriptionRepository: sub,
        communityRepository: _FakeCommunity(),
        mentorRepository: _FakeMentors(),
        aiRepository: _FakeAi(),
        moderationRepository: _FakeModeration(),
        knowledgeRepository: _FakeKnowledge(),
        functionsGateway: _FakeGateway(),
        monetizationRepository: _FakeMonetization(b),
      );

      await tester.pumpWidget(
        ScholarBirdScope(
          dependencies: deps,
          child: MaterialApp(
            theme: ScholarBirdTheme.light(),
            home: const AssistanceRequestsView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Request Application Guidance (৳1500)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request Application Guidance (৳1500)'));
      await tester.pumpAndSettle();
      expect(b.assistanceRequests.length, equals(3));

      await tester.pumpWidget(
        ScholarBirdScope(
          dependencies: deps,
          child: MaterialApp(
            theme: ScholarBirdTheme.light(),
            home: AdminConsoleView(onSignedOut: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revenue & Finance'));
      await tester.pumpAndSettle();

      expect(find.text('Total Students'), findsOneWidget);
      expect(find.text('Subscription Revenue'), findsOneWidget);
      expect(find.text('৳4500'), findsOneWidget);
      expect(find.text('৳2500'), findsOneWidget);
      expect(find.text('৳300'), findsOneWidget);
      expect(find.text('Expired Subscriptions'), findsOneWidget);
    });

    testWidgets(
        'ServerSslCommerzPaymentGateway creates checkout & verifies backend status without trusting redirects',
        (tester) async {
      final gwCalls = _GatewayRecorder();
      final sslGateway = ServerSslCommerzPaymentGateway(
        functionsGateway: gwCalls,
      );

      final session = await sslGateway.createCheckout(
        category: PaidServiceCategory.proMembership,
        referenceId: 'pro_six_months',
        expectedAmountBdt: 4500,
        idempotencyKey: 'idem_ui_1',
      );
      expect(session.configured, isTrue);
      expect(session.transactionId, equals('SB_TEST_100'));
      expect(session.checkoutUrl,
          equals('https://sandbox.sslcommerz.com/EasyCheckOut/sess_100'));

      // Pending/failed status never reports verified == true
      gwCalls.statusResponse = 'processing';
      final pendingRes = await sslGateway.checkTransactionStatus(
        transactionId: 'SB_TEST_100',
      );
      expect(pendingRes.verified, isFalse);

      gwCalls.statusResponse = 'failed';
      final failedRes = await sslGateway.checkTransactionStatus(
        transactionId: 'SB_TEST_100',
      );
      expect(failedRes.verified, isFalse);

      // Verified paid status only after backend confirmation
      gwCalls.statusResponse = 'paid';
      final paidRes = await sslGateway.checkTransactionStatus(
        transactionId: 'SB_TEST_100',
      );
      expect(paidRes.verified, isTrue);

      // SubscriptionUpgradeView in production exposes Pay with SSLCommerz and keeps demo disabled
      final b = _MonetizationTestBackend();
      final auth = _FakeAuth();
      final sub = _FakeSub(const SubscriptionInfo(status: 'free'));
      final deps = ScholarBirdDependencies(
        config: const AppConfig(
          target: AppPlatformTarget.web,
          environment: AppEnvironment.production,
          enableDemoFeatures: false,
        ),
        authRepository: auth,
        userRepository: _FakeUsers(b),
        scholarshipRepository: _FakeScholarships(b),
        applicationRepository: _FakeApps(),
        subscriptionRepository: sub,
        communityRepository: _FakeCommunity(),
        mentorRepository: _FakeMentors(),
        aiRepository: _FakeAi(),
        moderationRepository: _FakeModeration(),
        knowledgeRepository: _FakeKnowledge(),
        functionsGateway: gwCalls,
        monetizationRepository: _FakeMonetization(b),
        paymentGateway: sslGateway,
      );
      final subCtrl = SubscriptionController(
        authRepository: auth,
        subscriptionRepository: sub,
      );

      await tester.pumpWidget(
        ScholarBirdScope(
          dependencies: deps,
          child: SubscriptionScope(
            controller: subCtrl,
            child: MaterialApp(
              theme: ScholarBirdTheme.light(),
              home: const SubscriptionUpgradeView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('demo Pro activation is disabled'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Pay with SSLCommerz (৳4500 BDT)'),
        200,
      );
      expect(find.text('Pay with SSLCommerz (৳4500 BDT)'), findsOneWidget);
      subCtrl.dispose();
    });
  });
}
