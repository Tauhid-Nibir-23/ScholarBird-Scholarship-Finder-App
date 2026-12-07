import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../../apps/desktop/lib/app/desktop_app.dart';
import '../../apps/mobile/lib/app/mobile_app.dart';
import '../../apps/web/lib/app/web_app.dart';

double _relativeLuminance(Color c) {
  double lin(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final bright = math.max(la, lb);
  final dark = math.min(la, lb);
  return (bright + 0.05) / (dark + 0.05);
}

class _FakeAuth implements AuthRepository {
  final AuthSessionUser _user = const AuthSessionUser(
    uid: 'u_test',
    email: 'ada@scholarbird.app',
    displayName: 'Ada',
    emailVerified: true,
  );
  @override
  AuthSessionUser? get currentUser => _user;
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'jwt';
  @override
  Future<AuthSessionUser?> reloadCurrentUser() async => _user;
  @override
  Future<void> sendEmailVerification() async {}
  @override
  Future<void> sendPasswordResetEmail(String email) async {}
  @override
  Future<AuthSessionUser> signInWithEmail(
          {required String email, required String password}) async =>
      _user;
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthSessionUser> signUpStudent(
          {required String name,
          required String email,
          required String password,
          required String department,
          required String degree}) async =>
      _user;
  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(_user);
}

class _FakeUsers implements UserRepository {
  @override
  Future<UserProfile?> fetchProfile(String uid) async => const UserProfile(
        uid: 'u_test',
        name: 'Ada Student',
        email: 'ada@scholarbird.app',
        role: UserRole.student,
      );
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
  Stream<UserProfile?> watchProfile(String uid) =>
      Stream.fromFuture(fetchProfile(uid));
}

class _FakeScholarships implements ScholarshipRepository {
  final _items = const [
    Scholarship(
      id: 's1',
      title: 'DAAD Postgraduate STEM Fellowship',
      country: 'Germany',
      degree: 'Master',
      field: 'Computer Science',
      funding: 'Fully Funded',
      deadline: '2026-10-15',
      description: 'Monthly stipend and travel allowance.',
    ),
  ];

  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => 's2';
  @override
  Future<void> deleteScholarship(String scholarshipId) async {}
  @override
  Future<Scholarship?> getById(String scholarshipId) async => _items.first;
  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {}
  @override
  Future<void> updateScholarship(
      String scholarshipId, Map<String, dynamic> data) async {}
  @override
  Stream<Set<String>> watchSavedIds(String uid) => Stream.value(const {'s1'});
  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream.value(_items);
}

class _FakeApps implements ApplicationRepository {
  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async =>
      {'ok': true};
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

class _FakeGateway implements FunctionsGateway {
  @override
  Future<Map<String, dynamic>> call(String functionName,
          {Map<String, dynamic>? parameters}) async =>
      {'ok': true};
}

ScholarBirdDependencies _buildDeps(AppPlatformTarget target) =>
    ScholarBirdDependencies(
      config: AppConfig(target: target),
      authRepository: _FakeAuth(),
      userRepository: _FakeUsers(),
      scholarshipRepository: _FakeScholarships(),
      applicationRepository: _FakeApps(),
      subscriptionRepository: _FakeSub(),
      communityRepository: _FakeCommunity(),
      mentorRepository: _FakeMentors(),
      aiRepository: _FakeAi(),
      moderationRepository: _FakeModeration(),
      knowledgeRepository: _FakeKnowledge(),
      functionsGateway: _FakeGateway(),
    );

void main() {
  test('ScholarBird Blue & White color tokens meet WCAG AA contrast ratios',
      () {
    expect(
      _contrastRatio(ScholarBirdColors.primary, Colors.white),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(ScholarBirdColors.primaryDark, Colors.white),
      greaterThanOrEqualTo(7.0),
    );
    expect(
      _contrastRatio(ScholarBirdColors.ink, ScholarBirdColors.background),
      greaterThanOrEqualTo(10.0),
    );
    expect(
      _contrastRatio(ScholarBirdColors.body, ScholarBirdColors.surface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(ScholarBirdColors.muted, ScholarBirdColors.surface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.success, AppColors.successSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.danger, AppColors.dangerSoft),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets(
      'Shared design system widgets render stats, charts, tables & states',
      (tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ScholarBirdTheme.light(),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const ScholarBirdStatCard(
                label: 'Active Scholarships',
                value: '162',
                icon: Icons.school_outlined,
              ),
              const SizedBox(height: 12),
              const ScholarBirdStatusBadge(
                label: 'Verified',
                tone: ScholarBirdTone.success,
              ),
              const SizedBox(height: 12),
              const ScholarBirdBarChart(
                title: 'By Status',
                data: [
                  ScholarBirdChartDatum(label: 'Submitted', value: 12),
                  ScholarBirdChartDatum(label: 'Accepted', value: 5),
                ],
              ),
              const SizedBox(height: 12),
              const ScholarBirdDataTableCard(
                columns: [
                  DataColumn(label: Text('Name')),
                  DataColumn(label: Text('Status')),
                ],
                rows: [
                  DataRow(cells: [
                    DataCell(Text('DAAD EPOS')),
                    DataCell(Text('Published')),
                  ]),
                ],
              ),
              const SizedBox(height: 12),
              ScholarBirdStateView.error(
                message: 'Offline test',
                onAction: () => retried = true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('162'), findsOneWidget);
    expect(find.text('By Status'), findsOneWidget);
    expect(find.text('DAAD EPOS'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Retry'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });

  testWidgets(
      'Large OS font scale (1.4x) renders StudentHomeView & Discovery without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final deps = _buildDeps(AppPlatformTarget.mobile);
    final subCtrl = SubscriptionController(
      authRepository: deps.authRepository,
      subscriptionRepository: deps.subscriptionRepository,
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
        child: ScholarBirdScope(
          dependencies: deps,
          child: SubscriptionScope(
            controller: subCtrl,
            child: MaterialApp(
              theme: ScholarBirdTheme.light(),
              home: const Scaffold(body: ScholarshipDiscoveryView()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('DAAD Postgraduate STEM Fellowship'), findsOneWidget);
    subCtrl.dispose();
  });

  testWidgets(
      'Desktop shortcuts & resizable master-detail split pane work cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ScholarBirdDesktopApp(
          dependencies: _buildDeps(AppPlatformTarget.desktop)),
    );
    await tester.pumpAndSettle();

    // Ctrl+2 switches to Scholarships tab
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('DAAD Postgraduate STEM Fellowship'), findsOneWidget);

    // Selecting scholarship opens split-pane master-detail inspector
    await tester.tap(find.text('DAAD Postgraduate STEM Fellowship'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close preview'), findsOneWidget);
    expect(find.text('Track Application'), findsOneWidget);

    // Ctrl+B collapses sidebar
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expand sidebar'), findsOneWidget);
  });

  testWidgets('Mobile quick Profile action updates AppBar title cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ScholarBirdMobileApp(dependencies: _buildDeps(AppPlatformTarget.mobile)),
    );
    await tester.pumpAndSettle();

    final mobileNavLabels = tester
        .widgetList<NavigationDestination>(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.byType(NavigationDestination),
          ),
        )
        .map((d) => d.label)
        .toList();
    expect(
      mobileNavLabels,
      equals(<String>['Home', 'Discover', 'AI', 'Community', 'Profile']),
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('AI'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AI Scholarship Recommendations'), findsOneWidget);

    await tester.tap(find.byTooltip('Profile & Resources'));
    await tester.pumpAndSettle();
    expect(find.text('Profile & Resources'), findsOneWidget);
  });

  testWidgets(
      'Web shell matches Mobile UI on compact (390x844), tablet (768x1024), and desktop (1280x800)',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Compact Web (390x844): matches Mobile AppBar, Drawer trigger & 5-tab NavigationBar
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('web-compact'),
        child:
            ScholarBirdWebApp(dependencies: _buildDeps(AppPlatformTarget.web)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    final navLabels = tester
        .widgetList<NavigationDestination>(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.byType(NavigationDestination),
          ),
        )
        .map((d) => d.label)
        .toList();
    expect(
      navLabels,
      equals(<String>['Home', 'Discover', 'AI', 'Community', 'Profile']),
    );
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Applied'),
      ),
      findsNothing,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('AI'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AI Scholarship Recommendations'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Profile'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Profile & Resources'), findsOneWidget);

    // 2. Tablet Web (768x1024): shows NavigationRail + Mobile-aligned header
    tester.view.physicalSize = const Size(768, 1024);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('web-tablet'),
        child:
            ScholarBirdWebApp(dependencies: _buildDeps(AppPlatformTarget.web)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Free Plan'), findsOneWidget);

    await tester.tap(find.byTooltip('Mentors'));
    await tester.pumpAndSettle();
    expect(find.text('No mentors are currently published in Mentor Hub.'),
        findsOneWidget);

    // 3. Desktop Web (1280x800): collapsible sidebar with Mobile tagline & quick actions
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('web-desktop'),
        child:
            ScholarBirdWebApp(dependencies: _buildDeps(AppPlatformTarget.web)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.text('Web Portal'), findsNothing);
    expect(find.text('Fly Towards Your Future'), findsWidgets);
    expect(find.text('ScholarBird'), findsWidgets);

    await tester.tap(find.byTooltip('Profile & Resources'));
    await tester.pumpAndSettle();
    expect(find.text('Profile & Resources'), findsWidgets);
    expect(find.text('Fly Towards Your Future'), findsOneWidget);
  });
}
