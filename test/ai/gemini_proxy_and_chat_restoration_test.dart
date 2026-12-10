import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyFunctionsGateway implements FunctionsGateway {
  int callCount = 0;

  @override
  Future<Map<String, dynamic>> call(
    String functionName, {
    Map<String, dynamic>? parameters,
  }) async {
    callCount++;
    return <String, dynamic>{'ok': true, 'text': 'unexpected-fallback'};
  }
}

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo(this._user);

  final AuthSessionUser? _user;

  @override
  AuthSessionUser? get currentUser => _user;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      _user == null ? null : 'fake-firebase-id-token';

  @override
  Future<AuthSessionUser?> reloadCurrentUser() async => _user;

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<AuthSessionUser> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      throw UnimplementedError();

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
      throw UnimplementedError();

  @override
  Stream<AuthSessionUser?> watchAuthState() =>
      Stream<AuthSessionUser?>.value(_user);
}

class _FakeUserRepo implements UserRepository {
  _FakeUserRepo(this.profile);

  final UserProfile? profile;

  @override
  Future<UserProfile?> fetchProfile(String uid) async => profile;

  @override
  Future<UserRole> resolveRole(String uid) async =>
      profile?.role ?? UserRole.student;

  @override
  Future<void> setRole(String uid, UserRole role) async {}

  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {}

  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {}

  @override
  Stream<List<UserProfile>> watchAllUsers() =>
      Stream<List<UserProfile>>.value(const <UserProfile>[]);

  @override
  Stream<UserProfile?> watchProfile(String uid) =>
      Stream<UserProfile?>.value(profile);
}

class _FakeDocumentRepo implements UserDocumentRepository {
  _FakeDocumentRepo(this.docs);

  final List<UserDocumentRecord> docs;

  @override
  Future<void> deleteDocument({required String documentType}) async {}

  @override
  Future<String> getSignedDownloadUrl({required String documentType}) async =>
      '';

  @override
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required List<int> bytes,
    String? contentType,
  }) async {}

  @override
  Stream<List<UserDocumentRecord>> watchDocuments(String uid) =>
      Stream<List<UserDocumentRecord>>.value(docs);
}

class _FakeKnowledgeRepo implements KnowledgeRepository {
  _FakeKnowledgeRepo(this.refs);

  final List<ReferenceContact> refs;

  @override
  Stream<List<ReferenceContact>> watchAcademicReferences(String uid) =>
      Stream<List<ReferenceContact>>.value(refs);

  @override
  Stream<List<JourneyPost>> watchJourneyPosts({bool publishedOnly = true}) =>
      Stream<List<JourneyPost>>.value(const <JourneyPost>[]);

  @override
  Stream<List<ReferenceResource>> watchReferenceResources({
    bool publishedOnly = true,
  }) =>
      Stream<List<ReferenceResource>>.value(const <ReferenceResource>[]);
}

class _NoopScholarshipRepo implements ScholarshipRepository {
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
  Stream<Set<String>> watchSavedIds(String uid) =>
      Stream<Set<String>>.value(const <String>{});

  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream<List<Scholarship>>.value(const <Scholarship>[]);
}

class _NoopAppRepo implements ApplicationRepository {
  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async =>
      const <String, dynamic>{};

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
      Stream<List<ScholarshipApplication>>.value(
          const <ScholarshipApplication>[]);

  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      Stream<List<ScholarshipApplication>>.value(
          const <ScholarshipApplication>[]);
}

class _ProSubRepo implements SubscriptionRepository {
  @override
  Future<SubscriptionInfo> activatePlan(
    SubscriptionPlanId plan, {
    String? paymentReference,
    double? amount,
    String currency = 'BDT',
  }) async =>
      const SubscriptionInfo(status: 'free');

  @override
  Future<SubscriptionInfo> cancelSubscription() async =>
      const SubscriptionInfo(status: 'free');

  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) =>
      Stream<List<PaymentRecord>>.value(const <PaymentRecord>[]);

  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) =>
      Stream<SubscriptionInfo>.value(
        SubscriptionInfo(
          status: 'premium',
          plan: SubscriptionPlanId.proYearly.id,
          expiry: DateTime.utc(2028, 1, 1),
        ),
      );
}

class _NoopCommunityRepo implements CommunityRepository {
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
      Stream<List<CommunityPost>>.value(const <CommunityPost>[]);

  @override
  Stream<List<CommunityComment>> watchComments(String postId) =>
      Stream<List<CommunityComment>>.value(const <CommunityComment>[]);

  @override
  Stream<List<CommunityPost>> watchPendingPosts() =>
      Stream<List<CommunityPost>>.value(const <CommunityPost>[]);
}

class _NoopMentorRepo implements MentorRepository {
  @override
  Future<String> createBooking(MentorBooking booking) async => '';

  @override
  Future<List<Mentor>> fetchFacultyReferences() async => const <Mentor>[];

  @override
  Future<List<MentorPackage>> fetchPackages(String mentorId) async =>
      const <MentorPackage>[];

  @override
  Future<void> updateBookingStatus(
      String bookingId, MentorBookingStatus status) async {}

  @override
  Stream<List<MentorProfile>> watchMentors({bool includeDisabled = false}) =>
      Stream<List<MentorProfile>>.value(const <MentorProfile>[]);

  @override
  Stream<List<MentorReview>> watchReviews(String mentorId) =>
      Stream<List<MentorReview>>.value(const <MentorReview>[]);

  @override
  Stream<List<MentorBooking>> watchUserBookings(String uid) =>
      Stream<List<MentorBooking>>.value(const <MentorBooking>[]);
}

class _NoopModerationRepo implements ModerationRepository {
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
  Stream<List<ContentReport>> watchReports() =>
      Stream<List<ContentReport>>.value(const <ContentReport>[]);
}

void main() {
  group('CloudAiRepository proxy transport & security', () {
    test(
        'routes JSON & SSE streaming requests to GEMINI_PROXY_URL with Bearer Firebase ID token',
        () async {
      final gw = _SpyFunctionsGateway();
      String? capturedAuthHeader;
      String? capturedAcceptHeader;

      final client = MockClient.streaming((request, bodyStream) async {
        capturedAuthHeader = request.headers['Authorization'];
        capturedAcceptHeader = request.headers['Accept'];
        final bodyBytes = await bodyStream.fold<List<int>>(
          <int>[],
          (prev, next) => prev..addAll(next),
        );
        final payload =
            jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
        expect(payload['stream'], isTrue);
        expect(payload['model'], equals('gemini-3.8-flash'));

        final stream = Stream<List<int>>.fromIterable(<List<int>>[
          utf8.encode(
            'data: {"text":"Focus on ","model":"gemini-3.8-flash"}\n\n',
          ),
          utf8.encode(
            'data: {"text":"DAAD research track.","model":"gemini-3.8-flash"}\n\n',
          ),
          utf8.encode('data: [DONE]\n\n'),
        ]);
        return http.StreamedResponse(
          stream,
          200,
          headers: <String, String>{'content-type': 'text/event-stream'},
        );
      });

      final repo = CloudAiRepository(
        functionsGateway: gw,
        httpClient: client,
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        geminiModel: 'gemini-3.8-flash',
        idTokenProvider: ({bool forceRefresh = false}) async =>
            'firebase-jwt-abc',
        releaseModeOverrideForTesting: true,
      );

      expect(await repo.isConfigured(), isTrue);
      final chunks =
          await repo.generateRawStream('Suggest German scholarships').toList();

      expect(chunks, equals(<String>['Focus on ', 'DAAD research track.']));
      expect(capturedAuthHeader, equals('Bearer firebase-jwt-abc'));
      expect(capturedAcceptHeader, equals('text/event-stream'));
      expect(gw.callCount, equals(0));
      expect(repo.usageMetrics.successfulRequests, equals(1));
      expect(repo.usageMetrics.lastModel, equals('gemini-3.8-flash'));
    });

    test(
        'never falls back to aiGenerate or direct keys when GEMINI_PROXY_URL fails',
        () async {
      final gw = _SpyFunctionsGateway();
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode(<String, String>{'error': 'Daily AI quota exceeded.'}),
          429,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final repo = CloudAiRepository(
        functionsGateway: gw,
        httpClient: client,
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        idTokenProvider: ({bool forceRefresh = false}) async => 'jwt-token',
      );

      await expectLater(
        () => repo.generateRaw('Hello'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('Daily AI quota exceeded'),
          ),
        ),
      );
      expect(gw.callCount, equals(0));
    });

    test(
        'release mode without GEMINI_PROXY_URL reports unconfigured instead of probing Firebase aiGenerate',
        () async {
      final gw = _SpyFunctionsGateway();
      final repo = CloudAiRepository(
        functionsGateway: gw,
        geminiProxyUrl: '',
        releaseModeOverrideForTesting: true,
      );

      expect(await repo.isConfigured(), isFalse);
      await expectLater(
        () => repo.generateRaw('Test prompt'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('GEMINI_PROXY_URL is missing'),
          ),
        ),
      );
      await expectLater(
        () => repo.generateRawStream('Test prompt').toList(),
        throwsA(isA<AppException>()),
      );
      expect(gw.callCount, equals(0));
    });

    test(
        'isModelCompatibilityError allows fallback ONLY on model unavailability errors',
        () {
      expect(
        CloudAiRepository.isModelCompatibilityError(
          '404 models/gemini-3.5-flash is not found',
        ),
        isTrue,
      );
      expect(
        CloudAiRepository.isModelCompatibilityError(
          'This model is no longer available.',
        ),
        isTrue,
      );
      expect(
        CloudAiRepository.isModelCompatibilityError('401 Unauthorized'),
        isFalse,
      );
      expect(
        CloudAiRepository.isModelCompatibilityError('403 API key invalid'),
        isFalse,
      );
      expect(
        CloudAiRepository.isModelCompatibilityError(
          '429 Resource exhausted quota exceeded',
        ),
        isFalse,
      );
      expect(
        CloudAiRepository.isModelCompatibilityError(
          '503 billing account unavailable',
        ),
        isFalse,
      );
    });

    test(
        'retries exactly once on HTTP 401 via forceRefresh in JSON and SSE streaming and never retries 403/429/5xx',
        () async {
      // 1) JSON path: 401 -> forceRefresh -> 200
      final tokenCallsJson = <bool>[];
      var jsonRequests = 0;
      final jsonClient = MockClient((request) async {
        jsonRequests++;
        if (request.headers['Authorization'] == 'Bearer stale-jwt') {
          return http.Response('{"error":"Token expired."}', 401);
        }
        expect(request.headers['Authorization'], equals('Bearer fresh-jwt'));
        return http.Response(
            '{"ok":true,"text":"Refreshed ok","model":"gemini-3.8-flash"}',
            200);
      });

      final jsonRepo = CloudAiRepository(
        functionsGateway: _SpyFunctionsGateway(),
        httpClient: jsonClient,
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        idTokenProvider: ({bool forceRefresh = false}) async {
          tokenCallsJson.add(forceRefresh);
          return forceRefresh ? 'fresh-jwt' : 'stale-jwt';
        },
      );
      expect(await jsonRepo.generateRaw('Hi'), equals('Refreshed ok'));
      expect(jsonRequests, equals(2));
      expect(tokenCallsJson, equals(<bool>[false, true]));

      // 2) SSE streaming path: 401 -> forceRefresh -> 200 with zero duplicated output
      var sseRequests = 0;
      final tokenCallsSse = <bool>[];
      final sseClient = MockClient.streaming((request, bodyStream) async {
        await bodyStream.drain<void>();
        sseRequests++;
        if (request.headers['Authorization'] == 'Bearer stale-sse-jwt') {
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode('{"error":"Expired"}')),
            401,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        expect(
          request.headers['Authorization'],
          equals('Bearer fresh-sse-jwt'),
        );
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable(<List<int>>[
            utf8.encode(
                'data: {"text":"Clean ","model":"gemini-3.8-flash"}\n\n'),
            utf8.encode(
                'data: {"text":"stream.","model":"gemini-3.8-flash"}\n\n'),
            utf8.encode('data: [DONE]\n\n'),
          ]),
          200,
          headers: <String, String>{'content-type': 'text/event-stream'},
        );
      });

      final sseRepo = CloudAiRepository(
        functionsGateway: _SpyFunctionsGateway(),
        httpClient: sseClient,
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        idTokenProvider: ({bool forceRefresh = false}) async {
          tokenCallsSse.add(forceRefresh);
          return forceRefresh ? 'fresh-sse-jwt' : 'stale-sse-jwt';
        },
      );
      final sseChunks = await sseRepo.generateRawStream('Stream').toList();
      expect(sseChunks, equals(<String>['Clean ', 'stream.']));
      expect(sseRequests, equals(2));
      expect(tokenCallsSse, equals(<bool>[false, true]));

      // 3) Repeated 401 stops after max 2 requests (no infinite retry loop)
      var repeat401Calls = 0;
      final always401Repo = CloudAiRepository(
        functionsGateway: _SpyFunctionsGateway(),
        httpClient: MockClient((_) async {
          repeat401Calls++;
          return http.Response('{"error":"Still invalid"}', 401);
        }),
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        idTokenProvider: ({bool forceRefresh = false}) async => 'jwt',
      );
      await expectLater(
        () => always401Repo.generateRaw('Loop check'),
        throwsA(isA<AppException>()),
      );
      expect(repeat401Calls, equals(2));

      // 4) Non-401 errors (403, 429, 500) NEVER retry
      for (final status in <int>[403, 429, 500]) {
        var calls = 0;
        var forced = false;
        final noRetryRepo = CloudAiRepository(
          functionsGateway: _SpyFunctionsGateway(),
          httpClient: MockClient((_) async {
            calls++;
            return http.Response('{"error":"Failure $status"}', status);
          }),
          geminiProxyUrl:
              'https://scholarbird-gemini-proxy.example.workers.dev',
          idTokenProvider: ({bool forceRefresh = false}) async {
            if (forceRefresh) forced = true;
            return 'jwt';
          },
        );
        await expectLater(
          () => noRetryRepo.generateRaw('No retry'),
          throwsA(isA<AppException>()),
        );
        expect(calls, equals(1), reason: 'Status $status must not retry');
        expect(forced, isFalse, reason: 'Status $status must not refresh JWT');
      }
    });
  });

  group('Chat context, memory window & per-user SharedPreferences history', () {
    test(
        'builds prompt with structured user context and latest 12 conversation turns',
        () {
      final ctx = ScholarBirdChatContext.fromDomain(
        profile: const UserProfile(
          uid: 'stu_1',
          name: 'Nadia Rahman',
          degree: 'Masters',
          cgpa: 3.82,
          country: 'Bangladesh',
          preferredStudyCountries: <String>['Germany', 'Sweden'],
          skills: <String>['Machine Learning', 'Python'],
          academicBackground: 'BSc in Computer Science',
        ),
        documents: <UserDocumentRecord>[
          UserDocumentRecord(
            documentType: 'CV',
            fileName: 'nadia_cv.pdf',
            uploadedAt: DateTime.utc(2026, 1, 1),
          ),
          const UserDocumentRecord(
            documentType: 'IELTS_TRF',
            fileName: '',
            uploadedAt: null,
          ),
        ],
        references: const <ReferenceContact>[
          ReferenceContact(
            id: 'r1',
            fullName: 'Dr. Rahman',
            designation: 'Professor',
            department: 'CSE',
            university: 'BUET',
            email: 'r@buet.ac.bd',
            phone: '+8801700000000',
          ),
        ],
      );

      final history = <ChatMessage>[
        for (var i = 0; i < 16; i++)
          ChatMessage(
            id: 'm_$i',
            role: i.isEven ? ChatRole.user : ChatRole.assistant,
            content: 'Turn message #$i',
            createdAt: DateTime.utc(2026, 1, 1, 0, i),
          ),
        // System error bubble must be excluded from the 12-turn conversation memory.
        ChatMessage(
          id: 'err_1',
          role: ChatRole.system,
          content: 'Unable to answer right now: transient error',
          createdAt: DateTime.utc(2026, 1, 1, 0, 20),
        ),
      ];

      final prompt = buildScholarBirdChatPrompt(
        context: ctx,
        history: history,
        userMessage: 'Check my DAAD readiness',
      );

      expect(prompt, contains('Nadia Rahman'));
      expect(prompt, contains('"uploadedDocuments":["CV"]'));
      expect(prompt, contains('"missingDocuments":["IELTS_TRF"]'));
      expect(prompt, contains('"referencesCount":1'));
      expect(prompt, contains('"university":"BUET"'));
      expect(prompt, contains('REFUSAL & SAFETY POLICY'));
      expect(prompt, isNot(contains('Unable to answer right now')));
      // Turns 0..3 must be pruned; turns 4..15 (latest 12) remain.
      expect(prompt, isNot(contains('Turn message #0\n')));
      expect(prompt, isNot(contains('Turn message #3\n')));
      expect(prompt, contains('Turn message #4'));
      expect(prompt, contains('Turn message #15'));
      expect(
          prompt, contains('LATEST USER QUESTION:\nCheck my DAAD readiness'));
    });

    test('LocalChatHistoryStore isolates users and caps at 200 messages',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = LocalChatHistoryStore();

      final userAMsgs = List<ChatMessage>.generate(
        205,
        (i) => ChatMessage(
          id: 'a_$i',
          role: ChatRole.user,
          content: 'Message $i',
          createdAt: DateTime.utc(2026, 2, 1, 0, 0, i),
        ),
      );
      await store.save('uid-alpha', userAMsgs);
      await store.save('uid-beta', <ChatMessage>[
        ChatMessage(
          id: 'b_1',
          role: ChatRole.assistant,
          content: 'Beta greeting',
          createdAt: DateTime.utc(2026, 2, 1),
        ),
      ]);

      final loadedA = await store.load('uid-alpha');
      final loadedB = await store.load('uid-beta');
      expect(loadedA.length, equals(LocalChatHistoryStore.maxStoredMessages));
      expect(loadedA.first.content, equals('Message 5'));
      expect(loadedA.last.content, equals('Message 204'));
      expect(loadedB.map((m) => m.content), equals(<String>['Beta greeting']));

      await store.clear('uid-alpha');
      expect(await store.load('uid-alpha'), isEmpty);
      expect((await store.load('uid-beta')).length, equals(1));
    });
  });

  group('AiAssistantChatView restored behavior', () {
    testWidgets(
        'renders starter chips, streams response with context & memory, persists across remount, and clears history',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = LocalChatHistoryStore();
      final sentPrompts = <String>[];

      final client = MockClient.streaming((request, bodyStream) async {
        final bodyBytes = await bodyStream.fold<List<int>>(
          <int>[],
          (prev, next) => prev..addAll(next),
        );
        final decoded =
            jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
        sentPrompts.add(decoded['prompt'] as String);

        final stream = Stream<List<int>>.fromIterable(<List<int>>[
          utf8.encode(
              'data: {"text":"Germany ","model":"gemini-3.8-flash"}\n\n'),
          utf8.encode(
            'data: {"text":"offers DAAD funding.","model":"gemini-3.8-flash"}\n\n',
          ),
          utf8.encode('data: [DONE]\n\n'),
        ]);
        return http.StreamedResponse(
          stream,
          200,
          headers: <String, String>{'content-type': 'text/event-stream'},
        );
      });

      final deps = ScholarBirdDependencies(
        config: const AppConfig(
          target: AppPlatformTarget.web,
          geminiProxyUrl:
              'https://scholarbird-gemini-proxy.example.workers.dev',
        ),
        authRepository: _FakeAuthRepo(
          const AuthSessionUser(
            uid: 'student_chat_1',
            email: 's@scholarbird.app',
            displayName: 'Tasnim',
            emailVerified: true,
          ),
        ),
        userRepository: _FakeUserRepo(
          const UserProfile(
            uid: 'student_chat_1',
            name: 'Tasnim',
            degree: 'Masters',
            cgpa: 3.9,
            country: 'Bangladesh',
          ),
        ),
        scholarshipRepository: _NoopScholarshipRepo(),
        applicationRepository: _NoopAppRepo(),
        subscriptionRepository: _ProSubRepo(),
        communityRepository: _NoopCommunityRepo(),
        mentorRepository: _NoopMentorRepo(),
        aiRepository: CloudAiRepository(
          functionsGateway: _SpyFunctionsGateway(),
          httpClient: client,
          geminiProxyUrl:
              'https://scholarbird-gemini-proxy.example.workers.dev',
          idTokenProvider: ({bool forceRefresh = false}) async => 'jwt-token',
        ),
        moderationRepository: _NoopModerationRepo(),
        knowledgeRepository: _FakeKnowledgeRepo(const <ReferenceContact>[]),
        functionsGateway: _SpyFunctionsGateway(),
        documentRepository: _FakeDocumentRepo(<UserDocumentRecord>[
          UserDocumentRecord(
            documentType: 'SOP',
            fileName: 'sop.pdf',
            uploadedAt: DateTime.utc(2026, 1, 1),
          ),
        ]),
        chatHistoryStore: store,
      );

      Widget buildApp() {
        final subController = SubscriptionController(
          subscriptionRepository: deps.subscriptionRepository,
          authRepository: deps.authRepository,
        );
        return ScholarBirdScope(
          dependencies: deps,
          child: SubscriptionScope(
            controller: subController,
            child: const MaterialApp(
              home: AiAssistantChatView(),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Context summary pill & starter suggestions shown on empty chat.
      expect(find.textContaining('Masters'), findsWidgets);
      expect(find.textContaining('1 docs uploaded'), findsOneWidget);
      expect(
          find.text(kScholarBirdChatStarterSuggestions.first), findsOneWidget);

      await tester.enterText(
        find.byType(TextField),
        'Review my Germany eligibility',
      );
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text('Review my Germany eligibility'), findsOneWidget);
      expect(find.text('Germany offers DAAD funding.'), findsOneWidget);
      expect(
        (deps.aiRepository as CloudAiRepository)
            .usageMetrics
            .successfulRequests,
        equals(1),
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect((await store.load('student_chat_1')).length, equals(2));
      expect(sentPrompts.length, equals(1));
      expect(sentPrompts.first, contains('"uploadedDocuments":["SOP"]'));
      expect(sentPrompts.first, contains('Tasnim'));

      // Re-mount cleanly to verify per-user conversation persistence.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('Review my Germany eligibility'), findsOneWidget);
      expect(find.text('Germany offers DAAD funding.'), findsOneWidget);

      // Clear chat with confirmation dialog.
      await tester.tap(find.byTooltip('Clear chat'));
      await tester.pumpAndSettle();
      expect(find.text('Clear chat history?'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('Germany offers DAAD funding.'), findsNothing);
      expect(await store.load('student_chat_1'), isEmpty);
    });
  });

  group('ScholarshipPageImageParser & HttpScholarshipThumbnailResolver', () {
    test(
        'blocks SSRF targets, normalizes schemeless URLs, and ranks hero campus photos',
        () {
      expect(
          ScholarshipPageImageParser.isSafePublicHttpUrl(
              'http://127.0.0.1:8787'),
          isFalse);
      expect(
          ScholarshipPageImageParser.isSafePublicHttpUrl(
              'http://169.254.169.254/latest/meta-data/'),
          isFalse);
      expect(
          ScholarshipPageImageParser.isSafePublicHttpUrl(
              'http://10.0.0.1/admin'),
          isFalse);
      expect(ScholarshipPageImageParser.isSafePublicHttpUrl('http://[::1]/'),
          isFalse);
      expect(
          ScholarshipPageImageParser.isSafePublicHttpUrl(
              'http://localhost/foo'),
          isFalse);
      expect(
        ScholarshipPageImageParser.normalizePublicHttpUrl(
            'si.se/en/apply/scholarships/'),
        'https://si.se/en/apply/scholarships/',
      );

      const html = '''
        <html>
          <head>
            <meta content="/assets/brand-logo.svg" property="og:image" />
            <meta content="https://si.se/uploads/swedish-campus-hero.jpg" property="og:image" />
            <meta content="/images/favicon.png" name="twitter:image" />
          </head>
          <body>
            <img src="/icons/small-flag.png" width="32" height="24" alt="flag" />
            <img src="/photos/student-quad-building.jpg" width="900" height="600" alt="Campus hall" />
          </body>
        </html>
      ''';
      final candidates = ScholarshipPageImageParser.extractCandidateImageUrls(
        html,
        'https://si.se/en/apply/scholarships/',
      );
      expect(candidates.first, 'https://si.se/uploads/swedish-campus-hero.jpg');
      expect(candidates,
          contains('https://si.se/photos/student-quad-building.jpg'));
      expect(
        candidates.any((u) =>
            u.contains('logo') || u.contains('favicon') || u.contains('flag')),
        isFalse,
      );
    });

    test(
        'resolves thumbnail via Worker proxy first, then direct HTML, then Wikimedia fallback',
        () async {
      // Tier 1: Worker proxy `resolveThumbnail`
      String? capturedAction;
      String? capturedAuth;
      final proxyClient = MockClient((request) async {
        capturedAuth = request.headers['authorization'];
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedAction = body['action'] as String?;
        return http.Response(
          jsonEncode({
            'ok': true,
            'source': 'webpage',
            'imageUrl': 'https://si.se/uploads/si-hero.jpg',
            'candidates': ['https://si.se/uploads/si-hero.jpg'],
          }),
          200,
        );
      });
      final proxyResolver = HttpScholarshipThumbnailResolver(
        httpClient: proxyClient,
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        idTokenProvider: ({bool forceRefresh = false}) async => 'jwt-token',
      );
      final proxyResult = await proxyResolver.resolveThumbnail(
        officialUrl: 'https://si.se/en/apply/scholarships/',
        university: 'Swedish Institute',
      );
      expect(capturedAction, 'resolveThumbnail');
      expect(capturedAuth, 'Bearer jwt-token');
      expect(proxyResult?.imageUrl, 'https://si.se/uploads/si-hero.jpg');
      expect(proxyResult?.source, 'webpage');

      // Tier 2: Direct HTML page fetch when no proxy is configured
      final directClient = MockClient((request) async {
        if (request.url.host == 'university.example.edu') {
          return http.Response(
            '<html><head><meta property="og:image" content="https://university.example.edu/hero-campus.jpg"></head></html>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        return http.Response('not found', 404);
      });
      final directResolver = HttpScholarshipThumbnailResolver(
        httpClient: directClient,
        geminiProxyUrl: '',
      );
      final directResult = await directResolver.resolveThumbnail(
        officialUrl: 'university.example.edu/scholarships',
        university: 'Example University',
      );
      expect(directResult?.source, 'webpage');
      expect(directResult?.imageUrl,
          'https://university.example.edu/hero-campus.jpg');

      // Tier 3: Wikimedia campus fallback when target webpage lacks raster image
      final wikiClient = MockClient((request) async {
        if (request.url.host == 'en.wikipedia.org') {
          return http.Response(
            jsonEncode({
              'query': {
                'pages': {
                  '42': {
                    'index': 0,
                    'title': 'KTH Royal Institute of Technology',
                    'thumbnail': {
                      'source':
                          'https://upload.wikimedia.org/wikipedia/commons/kth_courtyard.jpg',
                      'width': 1200,
                    },
                  },
                },
              },
            }),
            200,
          );
        }
        return http.Response('<html><body>No image</body></html>', 200,
            headers: {'content-type': 'text/html'});
      });
      final wikiResolver = HttpScholarshipThumbnailResolver(
        httpClient: wikiClient,
        geminiProxyUrl: '',
      );
      final wikiResult = await wikiResolver.resolveThumbnail(
        officialUrl: 'https://text-only.example.edu/notice',
        university: 'KTH Royal Institute of Technology',
        country: 'Sweden',
      );
      expect(wikiResult?.source, 'wikimedia');
      expect(
        wikiResult?.imageUrl,
        'https://upload.wikimedia.org/wikipedia/commons/kth_courtyard.jpg',
      );
    });

    test(
        'CloudAiRepository never calls Firebase aiGenerate in debug or release, auto-probes localhost:8787 on debug web, and checks Worker health',
        () async {
      Uri? hitUri;
      final localProxyClient = MockClient((request) async {
        hitUri = request.url;
        return http.Response(
          jsonEncode({
            'ok': true,
            'text': 'From local dev proxy',
            'model': 'gemini-3.5-flash-lite'
          }),
          200,
        );
      });
      final spyGw = _SpyFunctionsGateway();
      final localhostRepo = CloudAiRepository(
        functionsGateway: spyGw,
        httpClient: localProxyClient,
        geminiProxyUrl: '',
        idTokenProvider: ({bool forceRefresh = false}) async => 'tok-123',
        releaseModeOverrideForTesting: false,
        debugLocalhostWebOverrideForTesting: true,
      );
      final text = await localhostRepo.generateRaw('Extract details');
      expect(hitUri.toString(), 'http://127.0.0.1:8787');
      expect(text, 'From local dev proxy');
      expect(spyGw.callCount, equals(0));

      // Without GEMINI_PROXY_URL or dev key in non-web debug mode, must NOT call aiGenerate.
      final unconfiguredDebugRepo = CloudAiRepository(
        functionsGateway: spyGw,
        geminiProxyUrl: '',
        releaseModeOverrideForTesting: false,
        debugLocalhostWebOverrideForTesting: false,
      );
      expect(await unconfiguredDebugRepo.isConfigured(), isFalse);
      await expectLater(
        () => unconfiguredDebugRepo.generateRaw('Extract details'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('GEMINI_PROXY_URL is missing'),
          ),
        ),
      );
      expect(spyGw.callCount, equals(0));

      // Verify ScholarBirdChatService sends native systemInstruction + prompt cleanly.
      String? capturedSystemInstruction;
      final chatClient = MockClient.streaming((request, bodyStream) async {
        final bytes =
            await bodyStream.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
        final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        capturedSystemInstruction = decoded['systemInstruction'] as String?;
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([
            utf8.encode(
                'data: {"text":"Chevening fits!","model":"gemini-3.5-flash-lite"}\n\n'),
            utf8.encode('data: [DONE]\n\n'),
          ]),
          200,
          headers: const <String, String>{'content-type': 'text/event-stream'},
        );
      });
      final chatRepo = CloudAiRepository(
        httpClient: chatClient,
        geminiProxyUrl: 'https://scholarbird-gemini-proxy.example.workers.dev',
        idTokenProvider: ({bool forceRefresh = false}) async => 'jwt-chat',
      );
      final chatService = ScholarBirdChatService(aiRepository: chatRepo);
      final chunks = await chatService
          .streamReply(
            context: ScholarBirdChatContext.fromDomain(),
            history: const <ChatMessage>[],
            userMessage: 'Am I eligible for Chevening?',
          )
          .toList();
      expect(chunks, equals(<String>['Chevening fits!']));
      expect(capturedSystemInstruction, contains('REFUSAL & SAFETY POLICY'));
    });
  });
}
