import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../../apps/desktop/lib/app/desktop_app.dart';
import '../../apps/mobile/lib/app/mobile_app.dart';
import '../../apps/web/lib/app/web_app.dart';

/// Stateful in-memory backend fixture simulating real end-to-end mutations
/// across Authentication, Discovery, Applications, AI, Community, Pro Billing,
/// Mentor Marketplace, and Admin/Moderator consoles.
class _InMemoryBackend {
  final authController = StreamController<AuthSessionUser?>.broadcast();
  AuthSessionUser? currentUser;

  final Map<String, UserProfile> users = {
    'u_student': const UserProfile(
      uid: 'u_student',
      name: 'Ada Student',
      email: 'student@scholarbird.app',
      degree: 'Postgraduate',
      country: 'Germany',
      role: UserRole.student,
      subscriptionStatus: 'free',
    ),
    'u_suspended': const UserProfile(
      uid: 'u_suspended',
      name: 'Suspended User',
      email: 'suspended@scholarbird.app',
      role: UserRole.student,
      suspended: true,
    ),
    'u_mod': const UserProfile(
      uid: 'u_mod',
      name: 'Maya Mod',
      email: 'mod@scholarbird.app',
      role: UserRole.moderator,
    ),
    'u_admin': const UserProfile(
      uid: 'u_admin',
      name: 'Tariq Admin',
      email: 'admin@scholarbird.app',
      role: UserRole.admin,
    ),
  };

  final Map<String, SubscriptionInfo> subscriptions = {
    'u_student': const SubscriptionInfo(status: 'free'),
    'u_mod': const SubscriptionInfo(status: 'free'),
    'u_admin': const SubscriptionInfo(status: 'free'),
  };
  final subControllers = <String, StreamController<SubscriptionInfo>>{};
  final List<PaymentRecord> payments = [];

  final List<Scholarship> scholarships = List.generate(
    25,
    (i) => Scholarship(
      id: 'sch_$i',
      title: i == 0 ? 'DAAD STEM Excellence' : 'Global Fellowship #$i',
      country: i.isEven ? 'Germany' : 'United Kingdom',
      degree: i.isEven ? 'Master' : 'PhD',
      field: i == 0 ? 'Computer Science' : 'Engineering',
      funding: 'Fully Funded',
      deadline: '2026-11-30',
      description: 'Award #$i for international scholars.',
    ),
  );
  bool throwOnScholarshipStream = false;
  final Set<String> savedIds = {'sch_0'};

  final List<ScholarshipApplication> applications = [
    ScholarshipApplication(
      id: 'u_student_sch_0',
      userId: 'u_student',
      scholarshipId: 'sch_0',
      scholarshipTitle: 'DAAD STEM Excellence',
      country: 'Germany',
      applicantEmail: 'student@scholarbird.app',
      status: ApplicationStatus.inProgress,
      rawStatus: 'IN_PROGRESS',
      appliedAt: DateTime(2026, 11, 10),
    ),
    ScholarshipApplication(
      id: 'other_app',
      userId: 'other',
      scholarshipId: 'sch_1',
      scholarshipTitle: 'Chevening Leadership',
      country: 'United Kingdom',
      applicantEmail: 'other@scholarbird.app',
      status: ApplicationStatus.accepted,
      rawStatus: 'approved',
      appliedAt: DateTime(2026, 11, 12),
    ),
  ];

  final List<CommunityPost> posts = [
    CommunityPost(
      id: 'post_1',
      authorId: 'u_student',
      authorName: 'Ada Student',
      title: 'My DAAD Interview Tips',
      body: 'Prepare a 2-minute motivation summary.',
      status: CommunityPostStatus.approved,
      createdAt: DateTime(2026, 11, 15),
    ),
    CommunityPost(
      id: 'post_other',
      authorId: 'u_other',
      authorName: 'Other Peer',
      title: 'Visa Checklist',
      body: 'Blocked account documents ready.',
      status: CommunityPostStatus.approved,
      createdAt: DateTime(2026, 11, 14),
    ),
    CommunityPost(
      id: 'post_pending',
      authorId: 'u_student',
      authorName: 'Ada Student',
      title: 'Draft Pending Post',
      body: 'Awaiting moderator approval.',
      status: CommunityPostStatus.pending,
      createdAt: DateTime(2026, 11, 16),
    ),
  ];

  final List<MentorProfile> mentors = const [
    MentorProfile(
      id: 'm_free',
      name: 'Dr. Elena Rostova',
      university: 'TU Munich',
      country: 'Germany',
      bio: 'DAAD alumni advisor.',
      hourlyPrice: 40,
      rating: 4.9,
      totalReviews: 12,
    ),
    MentorProfile(
      id: 'm_pro',
      name: 'Prof. Arthur Pendelton',
      university: 'Oxford',
      country: 'United Kingdom',
      bio: 'Rhodes & Chevening Pro mentor.',
      hourlyPrice: 120,
      rating: 5.0,
      totalReviews: 30,
      premiumOnly: true,
    ),
  ];
  final List<MentorBooking> bookings = [];
  final List<ContentReport> reports = [
    ContentReport(
      id: 'rep_1',
      reporterId: 'u_student',
      contentType: ReportContentType.scholarship,
      contentId: 'sch_1',
      reason: ReportReason.misinformation,
      description: 'Deadline appears outdated on external site.',
      createdAt: DateTime(2026, 11, 18),
      status: ReportStatus.open,
      priority: ReportPriority.medium,
    ),
  ];

  void signInAs(String uid) {
    final u = users[uid]!;
    currentUser = AuthSessionUser(
      uid: u.uid,
      email: u.email,
      displayName: u.name,
      emailVerified: true,
    );
    authController.add(currentUser);
  }

  void grantPro(String uid) {
    final next = SubscriptionInfo(
      status: 'premium',
      plan: 'pro_six_months',
      expiry: DateTime.now().add(const Duration(days: 180)),
      gateway: 'demo',
    );
    subscriptions[uid] = next;
    subControllers[uid]?.add(next);
  }

  ScholarBirdDependencies buildDeps(AppPlatformTarget target) =>
      ScholarBirdDependencies(
        config: AppConfig(target: target),
        authRepository: _AuthRepo(this),
        userRepository: _UserRepo(this),
        scholarshipRepository: _ScholarshipRepo(this),
        applicationRepository: _ApplicationRepo(this),
        subscriptionRepository: _SubscriptionRepo(this),
        communityRepository: _CommunityRepo(this),
        mentorRepository: _MentorRepo(this),
        aiRepository: _AiRepo(),
        moderationRepository: _ModerationRepo(this),
        knowledgeRepository: _KnowledgeRepo(),
        functionsGateway: _Gateway(),
      );
}

class _AuthRepo implements AuthRepository {
  _AuthRepo(this.b);
  final _InMemoryBackend b;

  @override
  AuthSessionUser? get currentUser => b.currentUser;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'jwt';

  @override
  Future<AuthSessionUser?> reloadCurrentUser() async => b.currentUser;

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<AuthSessionUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (password != 'secret123') {
      throw const AuthFailure('[firebase_auth/invalid-credential] wrong');
    }
    final match = b.users.values.firstWhere(
      (u) => u.email == email,
      orElse: () => throw const AuthFailure('[firebase_auth/user-not-found]'),
    );
    b.signInAs(match.uid);
    return b.currentUser!;
  }

  @override
  Future<void> signOut() async {
    b.currentUser = null;
    b.authController.add(null);
  }

  @override
  Future<AuthSessionUser> signUpStudent({
    required String name,
    required String email,
    required String password,
    required String department,
    required String degree,
  }) async {
    final uid = 'u_new_${b.users.length}';
    b.users[uid] = UserProfile(
      uid: uid,
      name: name,
      email: email,
      degree: degree,
      role: UserRole.student,
    );
    b.subscriptions[uid] = const SubscriptionInfo(status: 'free');
    b.signInAs(uid);
    return b.currentUser!;
  }

  @override
  Stream<AuthSessionUser?> watchAuthState() async* {
    yield b.currentUser;
    yield* b.authController.stream;
  }
}

class _UserRepo implements UserRepository {
  _UserRepo(this.b);
  final _InMemoryBackend b;

  @override
  Future<UserProfile?> fetchProfile(String uid) async => b.users[uid];

  @override
  Future<UserRole> resolveRole(String uid) async =>
      b.users[uid]?.role ?? UserRole.student;

  @override
  Future<void> setRole(String uid, UserRole role) async {
    final u = b.users[uid]!;
    b.users[uid] = UserProfile(
      uid: u.uid,
      name: u.name,
      email: u.email,
      role: role,
      suspended: u.suspended,
    );
  }

  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {
    final u = b.users[uid]!;
    b.users[uid] = UserProfile(
      uid: u.uid,
      name: u.name,
      email: u.email,
      role: u.role,
      suspended: suspended,
    );
  }

  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {}

  @override
  Stream<List<UserProfile>> watchAllUsers() =>
      Stream.value(b.users.values.toList());

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(b.users[uid]);
}

class _ScholarshipRepo implements ScholarshipRepository {
  _ScholarshipRepo(this.b);
  final _InMemoryBackend b;
  final _savedCtrl = StreamController<Set<String>>.broadcast();
  final _schCtrl = StreamController<List<Scholarship>>.broadcast();

  void _emitScholarships() => _schCtrl.add(List.of(b.scholarships));

  @override
  Future<String> createScholarship(Map<String, dynamic> data) async {
    final id = 'sch_new_${b.scholarships.length}';
    b.scholarships.insert(
      0,
      Scholarship(
        id: id,
        title: (data['title'] ?? '').toString(),
        country: (data['country'] ?? '').toString(),
        degree: (data['degree'] ?? '').toString(),
        field: (data['field'] ?? '').toString(),
        funding: (data['fundingType'] ?? 'Fully Funded').toString(),
        deadline: (data['deadline'] ?? '').toString(),
        description: (data['description'] ?? '').toString(),
      ),
    );
    _emitScholarships();
    return id;
  }

  @override
  Future<void> deleteScholarship(String scholarshipId) async {
    b.scholarships.removeWhere((s) => s.id == scholarshipId);
    _emitScholarships();
  }

  @override
  Future<Scholarship?> getById(String scholarshipId) async =>
      b.scholarships.firstWhere((s) => s.id == scholarshipId);

  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {
    if (!b.savedIds.remove(scholarshipId)) {
      b.savedIds.add(scholarshipId);
    }
    _savedCtrl.add(Set.of(b.savedIds));
  }

  @override
  Future<void> updateScholarship(
    String scholarshipId,
    Map<String, dynamic> data,
  ) async {
    final idx = b.scholarships.indexWhere((s) => s.id == scholarshipId);
    if (idx < 0) return;
    final old = b.scholarships[idx];
    b.scholarships[idx] = Scholarship(
      id: old.id,
      title: (data['title'] ?? old.title).toString(),
      country: (data['country'] ?? old.country).toString(),
      degree: (data['degree'] ?? old.degree).toString(),
      field: (data['field'] ?? old.field).toString(),
      funding: old.funding,
      deadline: old.deadline,
      description: old.description,
      isHidden: (data['isHidden'] as bool?) ?? old.isHidden,
    );
    _emitScholarships();
  }

  @override
  Stream<Set<String>> watchSavedIds(String uid) async* {
    yield Set.of(b.savedIds);
    yield* _savedCtrl.stream;
  }

  @override
  Stream<List<Scholarship>> watchScholarships(
      {bool includeHidden = false}) async* {
    if (b.throwOnScholarshipStream) {
      throw const NetworkFailure('Simulated offline failure');
    }
    yield b.scholarships.where((s) => includeHidden || !s.isHidden).toList();
    yield* _schCtrl.stream.map(
        (list) => list.where((s) => includeHidden || !s.isHidden).toList());
  }
}

class _ApplicationRepo implements ApplicationRepository {
  _ApplicationRepo(this.b);
  final _InMemoryBackend b;

  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async =>
      {'ok': true};

  @override
  Future<void> updateChecklist(
      String uid, String applicationId, Map<String, bool> checklist) async {}

  @override
  Future<void> updateStatus(String uid, String applicationId, String status,
      {String? adminNotes}) async {
    final idx = b.applications.indexWhere((a) => a.id == applicationId);
    if (idx < 0) return;
    final old = b.applications[idx];
    b.applications[idx] = ScholarshipApplication(
      id: old.id,
      userId: old.userId,
      scholarshipId: old.scholarshipId,
      scholarshipTitle: old.scholarshipTitle,
      country: old.country,
      applicantEmail: old.applicantEmail,
      status: ApplicationStatus.fromRaw(status),
      rawStatus: status,
      appliedAt: old.appliedAt,
    );
  }

  @override
  Future<bool> verifyApplication(
          {required String applicationId,
          required String status,
          String? notes,
          String? applicantMessage}) async =>
      true;

  @override
  Stream<List<ScholarshipApplication>> watchAllApplications() =>
      Stream.value(List.of(b.applications));

  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      Stream.value(b.applications.where((a) => a.userId == uid).toList());
}

class _SubscriptionRepo implements SubscriptionRepository {
  _SubscriptionRepo(this.b);
  final _InMemoryBackend b;

  StreamController<SubscriptionInfo> _ctrl(String uid) =>
      b.subControllers.putIfAbsent(
        uid,
        () => StreamController<SubscriptionInfo>.broadcast(),
      );

  @override
  Future<SubscriptionInfo> activatePlan(
    SubscriptionPlanId plan, {
    double? amount,
    String currency = 'BDT',
  }) async {
    final uid = b.currentUser!.uid;
    final next = SubscriptionInfo(
      status: 'premium',
      plan: plan.id,
      expiry: DateTime.now().add(Duration(days: plan.durationDays)),
      gateway: 'demo',
    );
    b.subscriptions[uid] = next;
    b.payments.add(PaymentRecord(
      transactionId: 'tx_${b.payments.length}',
      plan: plan.id,
      planLabel: plan.label,
      amount: plan.priceBdt.toDouble(),
      currency: currency,
      status: 'VALID',
      provider: 'demo',
      createdAt: DateTime.now(),
    ));
    _ctrl(uid).add(next);
    return next;
  }

  @override
  Future<SubscriptionInfo> cancelSubscription() async {
    final uid = b.currentUser!.uid;
    const free = SubscriptionInfo(status: 'free');
    b.subscriptions[uid] = free;
    _ctrl(uid).add(free);
    return free;
  }

  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) =>
      Stream.value(List.of(b.payments));

  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) async* {
    yield b.subscriptions[uid] ?? const SubscriptionInfo(status: 'free');
    yield* _ctrl(uid).stream;
  }
}

class _CommunityRepo implements CommunityRepository {
  _CommunityRepo(this.b);
  final _InMemoryBackend b;
  final _ctrl = StreamController<List<CommunityPost>>.broadcast();
  final Map<String, List<CommunityComment>> _comments = {};

  void _emit() => _ctrl.add(List.of(b.posts));

  @override
  Future<void> addComment({
    required String postId,
    required String authorId,
    required String authorName,
    required String body,
    String authorRole = 'student',
  }) async {
    _comments.putIfAbsent(postId, () => []).add(
          CommunityComment(
            id: 'c_${DateTime.now().microsecondsSinceEpoch}',
            postId: postId,
            authorId: authorId,
            authorName: authorName,
            body: body,
            createdAt: DateTime.now(),
          ),
        );
  }

  @override
  Future<String> createPost({
    required String authorId,
    required String authorName,
    required String title,
    required String body,
    String authorRole = 'student',
    String channelId = 'general',
  }) async {
    final id = 'post_${b.posts.length}';
    b.posts.insert(
      0,
      CommunityPost(
        id: id,
        authorId: authorId,
        authorName: authorName,
        title: title,
        body: body,
        status: authorRole == 'student'
            ? CommunityPostStatus.pending
            : CommunityPostStatus.approved,
        createdAt: DateTime.now(),
      ),
    );
    _emit();
    return id;
  }

  @override
  Future<void> deletePost(String postId) async {
    b.posts.removeWhere((p) => p.id == postId);
    _emit();
  }

  @override
  Future<void> moderatePost(
    String postId, {
    required bool approve,
    String? rejectionReason,
  }) async {
    final idx = b.posts.indexWhere((p) => p.id == postId);
    if (idx < 0) return;
    final old = b.posts[idx];
    b.posts[idx] = CommunityPost(
      id: old.id,
      authorId: old.authorId,
      authorName: old.authorName,
      title: old.title,
      body: old.body,
      status:
          approve ? CommunityPostStatus.approved : CommunityPostStatus.rejected,
      createdAt: old.createdAt,
    );
    _emit();
  }

  @override
  Future<void> toggleLike(String postId, String uid) async {}

  @override
  Future<void> updatePost(
    String postId, {
    required String title,
    required String body,
  }) async {
    final idx = b.posts.indexWhere((p) => p.id == postId);
    if (idx < 0) return;
    final old = b.posts[idx];
    b.posts[idx] = CommunityPost(
      id: old.id,
      authorId: old.authorId,
      authorName: old.authorName,
      title: title,
      body: body,
      status: old.status,
      createdAt: old.createdAt,
    );
    _emit();
  }

  @override
  Stream<List<CommunityPost>> watchApprovedPosts({String? channelId}) async* {
    yield b.posts
        .where((p) => p.status == CommunityPostStatus.approved)
        .toList();
    yield* _ctrl.stream.map((list) =>
        list.where((p) => p.status == CommunityPostStatus.approved).toList());
  }

  @override
  Stream<List<CommunityComment>> watchComments(String postId) =>
      Stream.value(_comments[postId] ?? const []);

  @override
  Stream<List<CommunityPost>> watchPendingPosts() async* {
    yield b.posts
        .where((p) => p.status == CommunityPostStatus.pending)
        .toList();
    yield* _ctrl.stream.map((list) =>
        list.where((p) => p.status == CommunityPostStatus.pending).toList());
  }
}

class _MentorRepo implements MentorRepository {
  _MentorRepo(this.b);
  final _InMemoryBackend b;
  final _bookingCtrl = StreamController<List<MentorBooking>>.broadcast();

  @override
  Future<String> createBooking(MentorBooking booking) async {
    final id = 'bk_${b.bookings.length}';
    final calc =
        MentorCommissionCalculator.calculate(grossAmount: booking.price);
    b.bookings.add(MentorBooking(
      id: id,
      mentorId: booking.mentorId,
      userId: booking.userId,
      packageId: booking.packageId,
      packageName: booking.packageName,
      price: booking.price,
      currency: booking.currency,
      status: booking.status,
      createdAt: booking.createdAt,
      mentorName: booking.mentorName,
      commissionRate: calc.commissionRate,
      platformFee: calc.platformFee,
      mentorPayout: calc.mentorPayout,
    ));
    _bookingCtrl.add(List.of(b.bookings));
    return id;
  }

  @override
  Future<List<Mentor>> fetchFacultyReferences() async => const [];

  @override
  Future<List<MentorPackage>> fetchPackages(String mentorId) async => [
        MentorPackage(
          id: 'pkg_$mentorId',
          mentorId: mentorId,
          name: 'SOP & Strategy Session',
          description: '60-minute review',
          price: mentorId == 'm_pro' ? 120 : 40,
          durationMinutes: 60,
        ),
      ];

  @override
  Future<void> updateBookingStatus(
      String bookingId, MentorBookingStatus status) async {
    final idx = b.bookings.indexWhere((bk) => bk.id == bookingId);
    if (idx < 0) return;
    final old = b.bookings[idx];
    b.bookings[idx] = MentorBooking(
      id: old.id,
      mentorId: old.mentorId,
      userId: old.userId,
      packageId: old.packageId,
      packageName: old.packageName,
      price: old.price,
      currency: old.currency,
      status: status,
      createdAt: old.createdAt,
      mentorName: old.mentorName,
      commissionRate: old.commissionRate,
      platformFee: old.platformFee,
      mentorPayout: old.mentorPayout,
    );
    _bookingCtrl.add(List.of(b.bookings));
  }

  @override
  Stream<List<MentorProfile>> watchMentors({bool includeDisabled = false}) =>
      Stream.value(b.mentors);

  @override
  Stream<List<MentorReview>> watchReviews(String mentorId) =>
      Stream.value(const []);

  @override
  Stream<List<MentorBooking>> watchUserBookings(String uid) async* {
    yield b.bookings.where((bk) => bk.userId == uid).toList();
    yield* _bookingCtrl.stream
        .map((list) => list.where((bk) => bk.userId == uid).toList());
  }
}

class _AiRepo implements AiRepository {
  @override
  Future<String> generateRaw(String prompt) async => 'AI response for prompt';

  @override
  Stream<String> generateRawStream(String prompt) => Stream.value('Stream');

  @override
  Future<bool> isConfigured() async => true;

  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
    UserProfile profile,
    List<Scholarship> scholarships,
  ) async =>
      const [
        ScholarshipRecommendation(
          scholarshipName: 'DAAD STEM Excellence',
          matchProbability: '94%',
          reason: 'Matches postgraduate Germany target.',
        ),
      ];
}

class _ModerationRepo implements ModerationRepository {
  _ModerationRepo(this.b);
  final _InMemoryBackend b;
  final _ctrl = StreamController<List<ContentReport>>.broadcast();
  ModerationAction? lastApplied;

  @override
  Future<void> applyModerationAction({
    required ContentReport report,
    required ModerationAction action,
  }) async {
    ModerationActionRunner.validate(report: report, action: action);
    lastApplied = action;
    final idx = b.reports.indexWhere((r) => r.id == report.id);
    if (idx >= 0) {
      b.reports[idx] = ContentReport(
        id: report.id,
        reporterId: report.reporterId,
        contentType: report.contentType,
        contentId: report.contentId,
        reason: report.reason,
        description: report.description,
        createdAt: report.createdAt,
        status: action.targetStatus,
        priority: action.priority ?? report.priority,
        resolution: action.resolution,
      );
      _ctrl.add(List.of(b.reports));
    }
  }

  @override
  Future<String> submitReport({
    required ReportContentType contentType,
    String? contentId,
    required ReportReason reason,
    required String description,
  }) async =>
      'rep_new';

  @override
  Stream<List<ContentReport>> watchReports() async* {
    yield List.of(b.reports);
    yield* _ctrl.stream;
  }
}

class _KnowledgeRepo implements KnowledgeRepository {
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

class _Gateway implements FunctionsGateway {
  @override
  Future<Map<String, dynamic>> call(String functionName,
          {Map<String, dynamic>? parameters}) async =>
      {'ok': true};
}

Widget _mountApp(
  Widget app,
  Size size,
  WidgetTester tester,
) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  return app;
}

void main() {
  testWidgets('Three-platform shells launch & route authenticated roles',
      (tester) async {
    final backend = _InMemoryBackend()..signInAs('u_student');

    // Mobile (Android/iOS viewport 390x844)
    await tester.pumpWidget(_mountApp(
      ScholarBirdMobileApp(
          dependencies: backend.buildDeps(AppPlatformTarget.mobile)),
      const Size(390, 844),
      tester,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Fly Towards Your Future'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    // Web (Chrome viewport 1280x800)
    await tester.pumpWidget(_mountApp(
      ScholarBirdWebApp(dependencies: backend.buildDeps(AppPlatformTarget.web)),
      const Size(1280, 800),
      tester,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Fly Towards Your Future'), findsWidgets);
    expect(find.text('Web Portal'), findsNothing);

    // Desktop (Windows/Linux/macOS viewport 1366x768)
    await tester.pumpWidget(_mountApp(
      ScholarBirdDesktopApp(
          dependencies: backend.buildDeps(AppPlatformTarget.desktop)),
      const Size(1366, 768),
      tester,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Mentor Hub'), findsOneWidget);
  });

  testWidgets(
      'Journey A: Auth blocks invalid credentials, role mismatch & suspended user',
      (tester) async {
    final backend = _InMemoryBackend();
    await tester.pumpWidget(_mountApp(
      ScholarBirdWebApp(dependencies: backend.buildDeps(AppPlatformTarget.web)),
      const Size(1280, 800),
      tester,
    ));
    await tester.pumpAndSettle();

    // Tap Student tile
    await tester.tap(find.text('Student'));
    await tester.pumpAndSettle();

    // 1. Invalid password -> friendly message
    await tester.enterText(find.widgetWithText(TextField, 'Email Address'),
        'student@scholarbird.app');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password'), 'wrongpass');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Invalid email or password'), findsOneWidget);

    // 2. Suspended user -> blocked and signed out
    await tester.enterText(find.widgetWithText(TextField, 'Email Address'),
        'suspended@scholarbird.app');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password'), 'secret123');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'This account has been suspended. Please contact ScholarBird support.',
      ),
      findsOneWidget,
    );
    expect(backend.currentUser, isNull);

    // 3. Role mismatch -> student trying to sign in as admin fails
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Email Address'),
        'student@scholarbird.app');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password'), 'secret123');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.text('This account is not registered as a Admin.'),
        findsOneWidget);
  });

  testWidgets(
      'Journey B & C: Discovery filters, pagination, retry, and Application submission',
      (tester) async {
    final backend = _InMemoryBackend()..signInAs('u_student');

    // Verify error + retry on network failure
    backend.throwOnScholarshipStream = true;
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: backend.buildDeps(AppPlatformTarget.web),
        child: MaterialApp(
          theme: ScholarBirdTheme.light(),
          home: const Scaffold(body: ScholarshipDiscoveryView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);

    backend.throwOnScholarshipStream = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    // Pagination shows 20 of 25 initially with Load More button at bottom of scroll
    await tester.scrollUntilVisible(
      find.text('Load More (5 remaining)'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Load More (5 remaining)'), findsOneWidget);
    await tester.tap(find.text('Load More (5 remaining)'));
    await tester.pumpAndSettle();
    expect(find.text('Load More (5 remaining)'), findsNothing);

    // Filter by search query matching DAAD STEM Excellence
    await tester.scrollUntilVisible(
      find.byType(TextField).first,
      -400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byType(TextField).first, 'DAAD STEM');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('DAAD STEM Excellence'), findsOneWidget);
    expect(find.text('Global Fellowship #1'), findsNothing);

    // Application Detail -> Mark Submitted
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: backend.buildDeps(AppPlatformTarget.mobile),
        child: MaterialApp(
          theme: ScholarBirdTheme.light(),
          home: ApplicationDetailView(application: backend.applications.first),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Submitted'));
    await tester.pumpAndSettle();
    expect(
        backend.applications.first.status, equals(ApplicationStatus.submitted));
  });

  testWidgets(
      'Journey E, F & G: Community edit/delete/Pro, Subscription downgrade, Mentor commission & cancel',
      (tester) async {
    final backend = _InMemoryBackend()..signInAs('u_student');
    final deps = backend.buildDeps(AppPlatformTarget.desktop);
    final subCtrl = SubscriptionController(
      authRepository: deps.authRepository,
      subscriptionRepository: deps.subscriptionRepository,
    );

    // Community: Author sees edit/delete only on own post ('post_1'), NOT on 'post_other'
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: deps,
        child: SubscriptionScope(
          controller: subCtrl,
          child: MaterialApp(
            theme: ScholarBirdTheme.light(),
            home: const CommunityFeedView(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit post'), findsOneWidget);
    expect(find.byTooltip('Delete post'), findsOneWidget);

    // Free student tapping New Post is prompted to upgrade
    await tester.tap(find.text('New Post'));
    await tester.pumpAndSettle();
    expect(find.text('ScholarBird Pro Community'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    // Grant Pro -> cancel / downgrade to Free via ManageSubscriptionView
    backend.grantPro('u_student');
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: deps,
        child: SubscriptionScope(
          controller: subCtrl,
          child: MaterialApp(
            theme: ScholarBirdTheme.light(),
            home: const ManageSubscriptionView(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancel / Downgrade to Free'), findsOneWidget);
    await tester.tap(find.text('Cancel / Downgrade to Free'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Downgrade to Free'));
    await tester.pumpAndSettle();
    expect(subCtrl.isPremium, isFalse);

    // Mentor Marketplace: commission breakdown & Free block on premiumOnly mentor
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: deps,
        child: SubscriptionScope(
          controller: subCtrl,
          child: MaterialApp(
            theme: ScholarBirdTheme.light(),
            home: MentorDetailView(mentor: backend.mentors.last),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Platform fee (15%): USD 18.00'), findsOneWidget);
    await tester.tap(find.text('Book (USD 120)'));
    await tester.pumpAndSettle();
    expect(find.text('Pro Mentor Access'), findsOneWidget);

    subCtrl.dispose();
  });

  testWidgets(
      'Journey H: Admin overview/CRUD & Moderator report action validation',
      (tester) async {
    final backend = _InMemoryBackend()..signInAs('u_admin');
    final deps = backend.buildDeps(AppPlatformTarget.web);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Admin Overview counts 'approved' as Accepted / Approved = 1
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
    expect(find.text('Accepted / Approved'), findsOneWidget);
    expect(find.text('1'), findsWidgets);

    // Moderator reviews report -> applies In Review via ModerationActionRunner
    backend.signInAs('u_mod');
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: backend.buildDeps(AppPlatformTarget.web),
        child: MaterialApp(
          theme: ScholarBirdTheme.light(),
          home: ModeratorWorkspaceView(onSignedOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Content Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsOneWidget);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(backend.reports.first.status, equals(ReportStatus.inReview));
  });
}
