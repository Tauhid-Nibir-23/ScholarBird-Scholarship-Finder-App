import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAuthRepo implements AuthRepository {
  @override
  AuthSessionUser? get currentUser => const AuthSessionUser(
        uid: 'u_perf',
        email: 'perf@scholarbird.app',
        displayName: 'Perf Student',
        emailVerified: true,
      );

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'tok';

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

class _TestUserRepo implements UserRepository {
  @override
  Future<UserProfile?> fetchProfile(String uid) async => UserProfile(uid: uid);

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
      Stream.value(UserProfile(uid: uid, degree: 'Master'));
}

class _PaginatedTestScholarshipRepo
    implements ScholarshipRepository, PaginatedScholarshipRepository {
  _PaginatedTestScholarshipRepo(this.items,
      {this.failNetwork = false, this.cached = const []});

  final List<Scholarship> items;
  final bool failNetwork;
  final List<Scholarship> cached;
  int pageFetches = 0;

  @override
  Future<ScholarshipPage> fetchScholarshipsPage({
    int limit = 20,
    Object? cursor,
    bool includeHidden = false,
    String? country,
    String? degree,
    String? subject,
  }) async {
    pageFetches++;
    if (failNetwork) {
      return ScholarshipPage(
        items: cached.take(limit).toList(),
        hasMore: false,
        fromCache: true,
        cachedAt: DateTime.now().toUtc(),
      );
    }
    final filtered = const FilterScholarshipsUseCase()(
      scholarships: items,
      country: country ?? 'All',
      degree: degree ?? 'All',
      subject: subject ?? 'All',
    );
    final offset = cursor is int ? cursor : 0;
    final page = filtered.skip(offset).take(limit).toList();
    final nextOffset = offset + page.length;
    return ScholarshipPage(
      items: page,
      nextCursor: nextOffset < filtered.length ? nextOffset : null,
      hasMore: nextOffset < filtered.length,
    );
  }

  @override
  Future<List<Scholarship>> loadCachedScholarships() async => cached;

  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => 's_new';

  @override
  Future<void> deleteScholarship(String scholarshipId) async {}

  @override
  Future<Scholarship?> getById(String scholarshipId) async => null;

  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {}

  @override
  Future<void> updateScholarship(String id, Map<String, dynamic> data) async {}

  @override
  Stream<Set<String>> watchSavedIds(String uid) => Stream.value(const {});

  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream.value(items);
}

class _UnusedAppRepo implements ApplicationRepository {
  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async =>
      const {'ok': true};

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

class _UnusedSubRepo implements SubscriptionRepository {
  @override
  Future<SubscriptionInfo> activatePlan(SubscriptionPlanId plan,
          {double? amount, String currency = 'BDT'}) async =>
      const SubscriptionInfo(status: 'premium');

  @override
  Future<SubscriptionInfo> cancelSubscription() async =>
      const SubscriptionInfo(status: 'free');

  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) =>
      Stream.value(const []);

  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) =>
      Stream.value(const SubscriptionInfo(status: 'premium'));
}

class _UnusedCommunityRepo implements CommunityRepository {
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

class _UnusedMentorRepo implements MentorRepository {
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

class _UnusedAiRepo implements AiRepository {
  @override
  Future<String> generateRaw(String prompt) async => '';

  @override
  Stream<String> generateRawStream(String prompt) => const Stream.empty();

  @override
  Future<bool> isConfigured() async => true;

  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
          UserProfile profile, List<Scholarship> scholarships) async =>
      const [];
}

class _UnusedModerationRepo implements ModerationRepository {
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

class _UnusedKnowledgeRepo implements KnowledgeRepository {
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

class _FakeFunctionsGateway implements FunctionsGateway {
  _FakeFunctionsGateway(this.handler);

  final Future<Map<String, dynamic>> Function(
      String functionName, Map<String, dynamic>? parameters) handler;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> call(String functionName,
      {Map<String, dynamic>? parameters}) {
    calls++;
    return handler(functionName, parameters);
  }
}

Scholarship _makeScholarship(int index) {
  return Scholarship(
    id: 'sch_$index',
    title: index == 6 ? 'DAAD STEM Excellence' : 'Global Opportunity #$index',
    country: index.isEven ? 'Germany' : 'Japan',
    degree: index % 3 == 0 ? 'Master' : 'Bachelor',
    funding: 'Full Funding',
    deadline: '2026-12-31',
    description: 'International merit award #$index',
    field: index.isEven ? 'Computer Science' : 'Engineering',
  );
}

void main() {
  tearDown(() {
    NetworkStatusMonitor.shared.markOnline();
  });

  test(
      'ScholarshipLocalCache persists bounded records and reports TTL freshness',
      () async {
    SharedPreferences.setMockInitialValues({});
    final cache = ScholarshipLocalCache(
      ttl: const Duration(minutes: 5),
      maxCachedItems: 10,
    );

    final items = List.generate(25, _makeScholarship);
    await cache.write(items);

    final snapshot = await cache.read();
    expect(snapshot.items.length, equals(10));
    expect(snapshot.isFresh, isTrue);

    // Cold read into a fresh cache instance backed by persisted SharedPreferences.
    final coldCache = ScholarshipLocalCache(
      ttl: const Duration(minutes: 5),
      maxCachedItems: 10,
    );
    final restored = await coldCache.read();
    expect(restored.items.length, equals(10));
    expect(restored.items.first.id, equals('sch_0'));
    expect(restored.isFresh, isTrue);
  });

  test('PaginatedScholarshipRepository advances cursors and falls back offline',
      () async {
    final all = List.generate(45, _makeScholarship);
    final onlineRepo = _PaginatedTestScholarshipRepo(all);

    final page1 = await onlineRepo.fetchPage(limit: 20);
    expect(page1.items.length, equals(20));
    expect(page1.hasMore, isTrue);
    expect(page1.fromCache, isFalse);

    final page2 =
        await onlineRepo.fetchPage(limit: 20, cursor: page1.nextCursor);
    expect(page2.items.length, equals(20));
    expect(page2.hasMore, isTrue);

    final page3 =
        await onlineRepo.fetchPage(limit: 20, cursor: page2.nextCursor);
    expect(page3.items.length, equals(5));
    expect(page3.hasMore, isFalse);

    final offlineRepo = _PaginatedTestScholarshipRepo(
      all,
      failNetwork: true,
      cached: all.take(12).toList(),
    );
    final cachedPage = await offlineRepo.fetchPage(limit: 20);
    expect(cachedPage.fromCache, isTrue);
    expect(cachedPage.items.length, equals(12));
  });

  test(
      'RetryHelper retries transient TimeoutExceptions and fails fast on non-transient errors',
      () async {
    var attempts = 0;
    final recovered = await RetryHelper.runWithTimeout<String>(
      () async {
        attempts++;
        if (attempts == 1) {
          throw TimeoutException('Simulated timeout');
        }
        return 'ok';
      },
      timeout: const Duration(seconds: 2),
      maxAttempts: 2,
      initialDelay: const Duration(milliseconds: 10),
    );
    expect(recovered, equals('ok'));
    expect(attempts, equals(2));

    var permAttempts = 0;
    await expectLater(
      RetryHelper.runWithTimeout<String>(
        () async {
          permAttempts++;
          throw StateError('permission-denied');
        },
        maxAttempts: 3,
        initialDelay: const Duration(milliseconds: 10),
      ),
      throwsStateError,
    );
    expect(permAttempts, equals(1));
  });

  test(
      'CloudAiRepository bounds prompt payload, retries transient errors, and tracks telemetry',
      () async {
    var capturedPromptItems = 0;
    var httpAttempts = 0;
    final gw = _FakeFunctionsGateway((name, params) async {
      throw StateError('Firebase Callable aiGenerate must not be called.');
    });
    final client = MockClient((request) async {
      httpAttempts++;
      if (httpAttempts == 1) {
        throw TimeoutException('Simulated upstream AI timeout');
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final prompt = (body['prompt'] ?? '').toString();
      final marker = 'SCHOLARSHIPS:\n';
      final start = prompt.indexOf(marker) + marker.length;
      final end = prompt.indexOf('\n\nReturn JSON only');
      final list = jsonDecode(prompt.substring(start, end)) as List;
      capturedPromptItems = list.length;
      return http.Response(
        jsonEncode({
          'ok': true,
          'model': 'gemini-3.5-flash-lite',
          'latencyMs': 185,
          'text': jsonEncode([
            {
              'scholarshipName': 'DAAD STEM Excellence',
              'matchProbability': '92%',
              'reason': 'Strong academic and degree alignment.',
            }
          ]),
        }),
        200,
      );
    });

    final repo = CloudAiRepository(
      functionsGateway: gw,
      httpClient: client,
      geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
      idTokenProvider: ({bool forceRefresh = false}) async => 'jwt-perf',
      requestTimeout: const Duration(seconds: 5),
    );

    final recs = await repo.recommendScholarships(
      const UserProfile(uid: 'u1', degree: 'Master', cgpa: 3.85),
      List.generate(150, _makeScholarship),
    );

    expect(recs.length, equals(1));
    expect(capturedPromptItems, equals(60));
    expect(gw.calls, equals(0));
    expect(httpAttempts, equals(2));
    expect(repo.usageMetrics.totalRequests, equals(1));
    expect(repo.usageMetrics.successfulRequests, equals(1));
    expect(repo.usageMetrics.failedRequests, equals(0));
    expect(repo.usageMetrics.lastModel, equals('gemini-3.5-flash-lite'));
    expect(repo.usageMetrics.lastLatencyMs, equals(185));
  });

  testWidgets(
      'ScholarBirdLazyIndexedStack builds tabs lazily and preserves live state',
      (tester) async {
    final builds = [0, 0, 0];
    int activeIndex = 0;
    late StateSetter setParentState;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setParentState = setState;
            return ScholarBirdLazyIndexedStack(
              index: activeIndex,
              builders: List.generate(3, (i) {
                return (_) {
                  builds[i]++;
                  return Text('Tab $i');
                };
              }),
            );
          },
        ),
      ),
    );

    expect(builds, equals([1, 0, 0]));

    setParentState(() => activeIndex = 2);
    await tester.pump();
    expect(builds, equals([2, 0, 1]));

    setParentState(() => activeIndex = 0);
    await tester.pump();
    expect(builds[1], equals(0), reason: 'Unvisited tab 1 must never build.');
  });

  testWidgets(
      'ScholarshipDiscoveryView debounces search and surfaces offline fallback banner',
      (tester) async {
    final items = List.generate(15, _makeScholarship);
    final repo = _PaginatedTestScholarshipRepo(items);
    final deps = ScholarBirdDependencies(
      config: const AppConfig(target: AppPlatformTarget.web),
      authRepository: _TestAuthRepo(),
      userRepository: _TestUserRepo(),
      scholarshipRepository: repo,
      applicationRepository: _UnusedAppRepo(),
      subscriptionRepository: _UnusedSubRepo(),
      communityRepository: _UnusedCommunityRepo(),
      mentorRepository: _UnusedMentorRepo(),
      aiRepository: _UnusedAiRepo(),
      moderationRepository: _UnusedModerationRepo(),
      knowledgeRepository: _UnusedKnowledgeRepo(),
      functionsGateway: _FakeFunctionsGateway((_, __) async => const {}),
    );

    NetworkStatusMonitor.shared.markOffline('Network unreachable');

    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: deps,
        child: MaterialApp(
          theme: ScholarBirdTheme.light(),
          home: const Scaffold(body: ScholarshipDiscoveryView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Offline mode: showing cached scholarships where available.'),
      findsOneWidget,
    );

    // Before 250ms debounce completes, all 15 remain displayed.
    await tester.enterText(find.byType(TextField).first, 'DAAD STEM');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Showing 15 of 15 opportunities'), findsOneWidget);

    // After debounce interval settles, filtered single item renders.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1 opportunities'), findsOneWidget);
    expect(find.text('DAAD STEM Excellence'), findsOneWidget);
  });

  test(
      'FilterScholarshipsUseCase filters 1,000 scholarships within interactive budget',
      () {
    final dataset = List.generate(1000, _makeScholarship);
    const useCase = FilterScholarshipsUseCase();
    final sw = Stopwatch()..start();
    final matches = useCase(
      scholarships: dataset,
      query: 'STEM',
      country: 'Germany',
      degree: 'Master',
      subject: 'Computer Science',
    );
    sw.stop();
    // Expect fast linear scan well under 250ms even in debug VM.
    expect(matches.length, greaterThanOrEqualTo(1));
    expect(sw.elapsedMilliseconds, lessThan(250));
  });
}
