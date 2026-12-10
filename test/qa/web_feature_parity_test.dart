import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../../apps/web/lib/app/web_app.dart';
import '../../apps/web/lib/presentation/screens/web_documents_view.dart';
import '../../apps/web/lib/presentation/screens/web_edit_profile_view.dart';
import '../../apps/web/lib/presentation/screens/web_file_picker.dart';
import '../../apps/web/lib/presentation/screens/web_home_view.dart';
import '../../apps/web/lib/presentation/screens/web_notifications_view.dart';
import '../../apps/web/lib/presentation/screens/web_shell_screen.dart';

class _StatefulAuth implements AuthRepository {
  _StatefulAuth({AuthSessionUser? initialUser, this.throwResetError = false})
      : _user = initialUser;

  AuthSessionUser? _user;
  final bool throwResetError;
  int verificationEmailsSent = 0;
  bool verifyOnReload = false;

  @override
  AuthSessionUser? get currentUser => _user;

  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(_user);

  @override
  Future<AuthSessionUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthSessionUser(
      uid: 'u_web',
      email: email,
      displayName: 'Web Student',
      emailVerified: true,
    );
    return _user!;
  }

  @override
  Future<AuthSessionUser> signUpStudent({
    required String name,
    required String email,
    required String password,
    required String department,
    required String degree,
  }) async =>
      _user!;

  @override
  Future<void> signOut() async => _user = null;

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (throwResetError) {
      throw const AuthFailure('user-not-found');
    }
  }

  @override
  Future<void> sendEmailVerification() async => verificationEmailsSent++;

  @override
  Future<AuthSessionUser?> reloadCurrentUser() async {
    if (verifyOnReload && _user != null) {
      _user = AuthSessionUser(
        uid: _user!.uid,
        email: _user!.email,
        displayName: _user!.displayName,
        emailVerified: true,
      );
    }
    return _user;
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'jwt';
}

class _MutableUsers implements UserRepository, ProfilePhotoRepository {
  _MutableUsers(this._profile);

  UserProfile _profile;
  final _ctrl = StreamController<UserProfile?>.broadcast();
  Map<String, dynamic>? lastUpdatedFields;
  bool photoRemoved = false;

  @override
  Future<UserProfile?> fetchProfile(String uid) async => _profile;

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield _profile;
    yield* _ctrl.stream;
  }

  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {
    lastUpdatedFields = fields;
    _profile = UserProfile(
      uid: uid,
      name: (fields['name'] ?? _profile.name).toString(),
      email: _profile.email,
      phone: (fields['phone'] ?? _profile.phone).toString(),
      country: (fields['country'] ?? _profile.country).toString(),
      nationality: (fields['nationality'] ?? _profile.nationality).toString(),
      dateOfBirth: (fields['dateOfBirth'] ?? _profile.dateOfBirth).toString(),
      gender: (fields['gender'] ?? _profile.gender).toString(),
      degree: (fields['degree'] ?? _profile.degree).toString(),
      university: (fields['university'] ?? _profile.university).toString(),
      cgpa: fields['cgpa'] is num
          ? (fields['cgpa'] as num).toDouble()
          : _profile.cgpa,
      graduationYear:
          (fields['graduationYear'] ?? _profile.graduationYear).toString(),
      academicBackground:
          (fields['academicBackground'] ?? _profile.academicBackground)
              .toString(),
      preferredStudyCountries: fields['preferredStudyCountries'] is List<String>
          ? fields['preferredStudyCountries'] as List<String>
          : _profile.preferredStudyCountries,
      skills: fields['skills'] is List<String>
          ? fields['skills'] as List<String>
          : _profile.skills,
      photoUrl: _profile.photoUrl,
      subscriptionStatus: fields.containsKey('subscriptionStatus')
          ? (fields['subscriptionStatus'] ?? 'free').toString()
          : _profile.subscriptionStatus,
      subscriptionExpiry: fields.containsKey('subscriptionExpiry')
          ? fields['subscriptionExpiry'] as DateTime?
          : _profile.subscriptionExpiry,
    );
    _ctrl.add(_profile);
  }

  @override
  Future<UserRole> resolveRole(String uid) async => _profile.role;

  @override
  Stream<List<UserProfile>> watchAllUsers() async* {
    yield [_profile];
    yield* _ctrl.stream.map((p) => [p ?? _profile]);
  }

  @override
  Future<void> setRole(String uid, UserRole role) async {}

  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {}

  @override
  Future<String> uploadProfilePhoto({
    required String uid,
    required List<int> bytes,
    String contentType = 'image/jpeg',
  }) async {
    final uploaded =
        'https://unhqqupfesjhjzjioweg.supabase.co/storage/v1/object/public/profile-images/$uid.jpg?t=999';
    _profile = UserProfile(
      uid: _profile.uid,
      name: _profile.name,
      email: _profile.email,
      country: _profile.country,
      photoUrl: uploaded,
    );
    _ctrl.add(_profile);
    return uploaded;
  }

  @override
  Future<void> removeProfilePhoto(String uid) async {
    photoRemoved = true;
    _profile = UserProfile(
      uid: _profile.uid,
      name: _profile.name,
      email: _profile.email,
      country: _profile.country,
      photoUrl: '',
    );
    _ctrl.add(_profile);
  }
}

class _RichScholarships implements ScholarshipRepository {
  final _items = const [
    Scholarship(
      id: 's1',
      title: 'Zeta Global Grant',
      country: 'UK',
      degree: 'Master',
      field: 'Data Science',
      funding: 'Partial Funding',
      deadline: '2026-12-01',
      description: 'Partial tuition waiver.',
    ),
    Scholarship(
      id: 's2',
      title: 'Alpha DAAD STEM Award',
      country: 'Germany',
      degree: 'Master',
      field: 'Computer Science',
      funding: 'Fully Funded',
      deadline: '2026-09-15',
      description: 'Full monthly stipend and travel.',
    ),
  ];

  final Set<String> _saved = {'s2'};
  final _savedCtrl = StreamController<Set<String>>.broadcast();

  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream.value(_items);

  @override
  Stream<Set<String>> watchSavedIds(String uid) async* {
    yield Set<String>.from(_saved);
    yield* _savedCtrl.stream;
  }

  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {
    if (!_saved.remove(scholarshipId)) {
      _saved.add(scholarshipId);
    }
    _savedCtrl.add(Set<String>.from(_saved));
  }

  @override
  Future<Scholarship?> getById(String scholarshipId) async =>
      _items.firstWhere((e) => e.id == scholarshipId);

  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => 's3';

  @override
  Future<void> updateScholarship(
      String scholarshipId, Map<String, dynamic> data) async {}

  @override
  Future<void> deleteScholarship(String scholarshipId) async {}
}

class _FakeNotifications
    implements NotificationRepository, AdminNotificationComposerRepository {
  _FakeNotifications({
    List<AppNotification>? items,
    this.shouldFail = false,
  }) : _items = List<AppNotification>.from(items ?? const []);

  final List<AppNotification> _items;
  final bool shouldFail;
  final Set<String> _reads = <String>{};
  final _readCtrl = StreamController<Set<String>>.broadcast();
  final _notifCtrl = StreamController<List<AppNotification>>.broadcast();

  @override
  Stream<List<AppNotification>> watchNotifications() async* {
    if (shouldFail) {
      yield* Stream<List<AppNotification>>.error('offline');
      return;
    }
    yield List<AppNotification>.from(_items);
    yield* _notifCtrl.stream;
  }

  @override
  Future<String> broadcastNotification({
    required String title,
    required String body,
    required String audienceType,
    String? audienceValue,
    String? actionUrl,
  }) async {
    final created = AppNotification(
      id: 'n_${_items.length + 1}',
      title: title,
      body: body,
      status: 'sent',
      audienceType: audienceType,
      audienceCountry: audienceType == 'country' ? (audienceValue ?? '') : '',
      audienceUserId: audienceType == 'user' ? (audienceValue ?? '') : '',
      actionUrl: actionUrl ?? '',
      createdAt: DateTime.now(),
    );
    _items.insert(0, created);
    _notifCtrl.add(List<AppNotification>.from(_items));
    return created.id;
  }

  @override
  Stream<Set<String>> watchReadIds(String uid) async* {
    yield Set<String>.from(_reads);
    yield* _readCtrl.stream;
  }

  @override
  Future<void> markAsRead(String uid, String notificationId) async {
    _reads.add(notificationId);
    _readCtrl.add(Set<String>.from(_reads));
  }
}

class _FakeDocuments implements UserDocumentRepository {
  final Map<String, UserDocumentRecord> _docs = <String, UserDocumentRecord>{};
  final _ctrl = StreamController<List<UserDocumentRecord>>.broadcast();

  List<UserDocumentRecord> _snapshot() => UserDocumentSlot.values
      .map((s) => _docs[s.id] ?? UserDocumentRecord(documentType: s.id))
      .toList(growable: false);

  @override
  Stream<List<UserDocumentRecord>> watchDocuments(String uid) async* {
    yield _snapshot();
    yield* _ctrl.stream;
  }

  @override
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required List<int> bytes,
    String? contentType,
  }) async {
    _docs[documentType] = UserDocumentRecord(
      documentType: documentType,
      fileName: fileName,
      contentType: contentType ?? 'application/pdf',
      storagePath: 'users/u_web/$documentType/$fileName',
      fileSizeBytes: bytes.length,
    );
    _ctrl.add(_snapshot());
  }

  @override
  Future<String> getSignedDownloadUrl({required String documentType}) async =>
      'https://example.supabase.co/signed/$documentType';

  @override
  Future<void> deleteDocument({required String documentType}) async {
    _docs.remove(documentType);
    _ctrl.add(_snapshot());
  }
}

class _NoopApps implements ApplicationRepository {
  _NoopApps({this.items = const []});
  final List<ScholarshipApplication> items;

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
      Stream.value(items);
  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      Stream.value(items);
}

class _ConfigurableSub implements SubscriptionRepository {
  _ConfigurableSub({this.info = const SubscriptionInfo(status: 'free')});
  final SubscriptionInfo info;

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
  Stream<SubscriptionInfo> watchSubscription(String uid) => Stream.value(info);
}

class _NoopSub extends _ConfigurableSub {
  _NoopSub() : super(info: const SubscriptionInfo(status: 'free'));
}

class _NoopCommunity implements CommunityRepository {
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

class _NoopMentors implements MentorRepository, AdminMentorCrudRepository {
  _NoopMentors({
    List<MentorProfile> initialMentors = const [],
    List<Mentor> facultyReferences = const [],
  }) {
    _mentors.addAll(initialMentors);
    _faculty.addAll(facultyReferences);
  }

  final List<MentorProfile> _mentors = [];
  final List<Mentor> _faculty = [];
  final _ctrl = StreamController<List<MentorProfile>>.broadcast();

  @override
  Future<String> createBooking(MentorBooking booking) async => 'b1';
  @override
  Future<List<Mentor>> fetchFacultyReferences() async => _faculty;
  @override
  Future<List<MentorPackage>> fetchPackages(String mentorId) async => const [];
  @override
  Future<void> updateBookingStatus(
      String bookingId, MentorBookingStatus status) async {}
  @override
  Stream<List<MentorProfile>> watchMentors(
      {bool includeDisabled = false}) async* {
    yield _mentors.where((m) => includeDisabled || !m.disabled).toList();
    yield* _ctrl.stream.map(
      (list) => list.where((m) => includeDisabled || !m.disabled).toList(),
    );
  }

  @override
  Stream<List<MentorReview>> watchReviews(String mentorId) =>
      Stream.value(const []);
  @override
  Stream<List<MentorBooking>> watchUserBookings(String uid) =>
      Stream.value(const []);

  @override
  Future<String> createMentor(Map<String, dynamic> data) async {
    final id = 'm_${_mentors.length + 1}';
    _mentors.add(
      MentorProfile(
        id: id,
        name: (data['name'] ?? '').toString(),
        country: (data['country'] ?? '').toString(),
        university: (data['university'] ?? '').toString(),
        designation: (data['designation'] ?? '').toString(),
        disabled: data['disabled'] == true,
      ),
    );
    _ctrl.add(List<MentorProfile>.from(_mentors));
    return id;
  }

  @override
  Future<void> updateMentor(String mentorId, Map<String, dynamic> data) async {}

  @override
  Future<void> deleteMentor(String mentorId) async {
    _mentors.removeWhere((m) => m.id == mentorId);
    _ctrl.add(List<MentorProfile>.from(_mentors));
  }
}

class _FakeMultimodalAi
    implements AiRepository, MultimodalAiRepository {
  _FakeMultimodalAi(this.visionResponse);

  final String visionResponse;
  int imageCallCount = 0;

  @override
  Future<String> generateRaw(String prompt) async => visionResponse;
  @override
  Stream<String> generateRawStream(String prompt) =>
      Stream.value(visionResponse);
  @override
  Future<bool> isConfigured() async => true;
  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
          UserProfile profile, List<Scholarship> scholarships) async =>
      const [];

  @override
  Future<String> generateFromImage({
    required String prompt,
    required List<int> imageBytes,
    String mimeType = 'image/jpeg',
    String? responseMimeType,
  }) async {
    imageCallCount++;
    return visionResponse;
  }
}

class _MutableAdminScholarships
    implements ScholarshipRepository, ScholarshipBannerRepository {
  _MutableAdminScholarships(List<Scholarship> initial)
      : _items = List<Scholarship>.from(initial);

  final List<Scholarship> _items;
  final _ctrl = StreamController<List<Scholarship>>.broadcast();
  final List<Map<String, dynamic>> createdPayloads = [];
  final List<Map<String, dynamic>> updatedPayloads = [];
  final List<String> deletedIds = [];

  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) async* {
    yield _items.where((s) => includeHidden || !s.isHidden).toList();
    yield* _ctrl.stream
        .map((l) => l.where((s) => includeHidden || !s.isHidden).toList());
  }

  @override
  Stream<Set<String>> watchSavedIds(String uid) => Stream.value(const {});
  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {}
  @override
  Future<Scholarship?> getById(String scholarshipId) async =>
      _items.where((s) => s.id == scholarshipId).firstOrNull;

  @override
  Future<String> createScholarship(Map<String, dynamic> data) async {
    createdPayloads.add(data);
    final id = 'sch_${_items.length + 1}';
    _items.add(FirestoreMappers.scholarshipFromMap(id, data));
    _ctrl.add(List<Scholarship>.from(_items));
    return id;
  }

  @override
  Future<void> updateScholarship(
      String scholarshipId, Map<String, dynamic> data) async {
    updatedPayloads.add(data);
    final idx = _items.indexWhere((s) => s.id == scholarshipId);
    if (idx != -1) {
      final cur = _items[idx];
      _items[idx] = FirestoreMappers.scholarshipFromMap(scholarshipId, {
        'title': data['title'] ?? cur.title,
        'university': data['university'] ?? cur.university,
        'country': data['country'] ?? cur.country,
        'degree': data['degree'] ?? cur.degree,
        'funding': data['funding'] ?? cur.funding,
        'deadline': data['deadline'] ?? cur.deadline,
        'description': data['description'] ?? cur.description,
        'field': data['field'] ?? cur.field,
        'amount': data['amount'] ?? cur.amount,
        'image': data['image'] ?? cur.imageUrl,
        'link': data['link'] ?? cur.officialUrl,
        'isHidden': data['isHidden'] ?? cur.isHidden,
      });
      _ctrl.add(List<Scholarship>.from(_items));
    }
  }

  @override
  Future<void> deleteScholarship(String scholarshipId) async {
    deletedIds.add(scholarshipId);
    _items.removeWhere((s) => s.id == scholarshipId);
    _ctrl.add(List<Scholarship>.from(_items));
  }

  @override
  Future<String> uploadScholarshipBanner({
    required String fileName,
    required List<int> bytes,
    String contentType = 'image/jpeg',
  }) async =>
      'https://cdn.scholarbird.test/scholarship-banners/$fileName';
}

class _MutableAdminApplications implements ApplicationRepository {
  _MutableAdminApplications(List<ScholarshipApplication> initial)
      : _items = List<ScholarshipApplication>.from(initial);

  final List<ScholarshipApplication> _items;
  final _ctrl = StreamController<List<ScholarshipApplication>>.broadcast();
  final List<Map<String, String?>> statusUpdates = [];

  @override
  Stream<List<ScholarshipApplication>> watchAllApplications() async* {
    yield List<ScholarshipApplication>.from(_items);
    yield* _ctrl.stream;
  }

  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      watchAllApplications()
          .map((all) => all.where((a) => a.userId == uid).toList());

  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) async =>
      {'ok': true};

  @override
  Future<void> updateChecklist(
      String uid, String applicationId, Map<String, bool> checklist) async {}

  @override
  Future<void> updateStatus(
    String uid,
    String applicationId,
    String status, {
    String? adminNotes,
  }) async {
    statusUpdates.add({
      'uid': uid,
      'applicationId': applicationId,
      'status': status,
      'adminNotes': adminNotes,
    });
    final idx = _items.indexWhere((a) => a.id == applicationId);
    if (idx != -1) {
      final cur = _items[idx];
      _items[idx] = ScholarshipApplication(
        id: cur.id,
        userId: cur.userId,
        scholarshipId: cur.scholarshipId,
        scholarshipTitle: cur.scholarshipTitle,
        country: cur.country,
        degree: cur.degree,
        university: cur.university,
        imageUrl: cur.imageUrl,
        applicantName: cur.applicantName,
        applicantEmail: cur.applicantEmail,
        applicantPhotoUrl: cur.applicantPhotoUrl,
        status: ApplicationStatus.fromRaw(status),
        rawStatus: status,
        appliedAt: cur.appliedAt,
        currentStep: cur.currentStep,
        checklist: cur.checklist,
        adminNotes: adminNotes ?? cur.adminNotes,
        moderationNote: cur.moderationNote,
        escalatedToAdmin: cur.escalatedToAdmin,
        documentCount: cur.documentCount,
      );
      _ctrl.add(List<ScholarshipApplication>.from(_items));
    }
  }

  @override
  Future<bool> verifyApplication({
    required String applicationId,
    required String status,
    String? notes,
    String? applicantMessage,
  }) async {
    await updateStatus('', applicationId, status, adminNotes: notes);
    return true;
  }
}

class _MultiUsers implements UserRepository {
  _MultiUsers(List<UserProfile> initial)
      : _users = List<UserProfile>.from(initial);

  final List<UserProfile> _users;
  final _ctrl = StreamController<List<UserProfile>>.broadcast();

  @override
  Future<UserProfile?> fetchProfile(String uid) async =>
      _users.where((u) => u.uid == uid).firstOrNull;

  @override
  Stream<UserProfile?> watchProfile(String uid) =>
      watchAllUsers().map((all) => all.where((u) => u.uid == uid).firstOrNull);

  @override
  Stream<List<UserProfile>> watchAllUsers() async* {
    yield List<UserProfile>.from(_users);
    yield* _ctrl.stream;
  }

  @override
  Future<UserRole> resolveRole(String uid) async =>
      (await fetchProfile(uid))?.role ?? UserRole.student;

  @override
  Future<void> setRole(String uid, UserRole role) async {}

  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {}

  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {
    final idx = _users.indexWhere((u) => u.uid == uid);
    if (idx != -1) {
      final cur = _users[idx];
      _users[idx] = UserProfile(
        uid: cur.uid,
        name: cur.name,
        email: cur.email,
        phone: cur.phone,
        country: cur.country,
        nationality: cur.nationality,
        degree: cur.degree,
        cgpa: cur.cgpa,
        university: cur.university,
        graduationYear: cur.graduationYear,
        skills: cur.skills,
        preferredStudyCountries: cur.preferredStudyCountries,
        academicBackground: cur.academicBackground,
        role: cur.role,
        photoUrl: cur.photoUrl,
        subscriptionStatus:
            (fields['subscriptionStatus'] ?? cur.subscriptionStatus).toString(),
        subscriptionExpiry: fields.containsKey('subscriptionExpiry')
            ? fields['subscriptionExpiry'] as DateTime?
            : cur.subscriptionExpiry,
        freeApplicationsLeft: cur.freeApplicationsLeft,
        isBanned: cur.isBanned,
        suspended: cur.suspended,
      );
      _ctrl.add(List<UserProfile>.from(_users));
    }
  }
}

class _NoopAi implements AiRepository {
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

class _NoopMod implements ModerationRepository {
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

class _NoopKnowledge
    implements KnowledgeRepository, AdminKnowledgeCrudRepository {
  final List<JourneyPost> _journeys = [];
  final List<ReferenceResource> _resources = [];
  final _jCtrl = StreamController<List<JourneyPost>>.broadcast();
  final _rCtrl = StreamController<List<ReferenceResource>>.broadcast();

  @override
  Stream<List<ReferenceContact>> watchAcademicReferences(String uid) =>
      Stream.value(const []);
  @override
  Stream<List<JourneyPost>> watchJourneyPosts(
      {bool publishedOnly = true}) async* {
    yield _journeys.where((j) => !publishedOnly || j.published).toList();
    yield* _jCtrl.stream.map(
        (list) => list.where((j) => !publishedOnly || j.published).toList());
  }

  @override
  Stream<List<ReferenceResource>> watchReferenceResources(
      {bool publishedOnly = true}) async* {
    yield _resources.where((r) => !publishedOnly || r.published).toList();
    yield* _rCtrl.stream.map(
        (list) => list.where((r) => !publishedOnly || r.published).toList());
  }

  @override
  Future<String> createJourneyPost(Map<String, dynamic> data) async {
    final id = 'j_${_journeys.length + 1}';
    _journeys.add(
      JourneyPost(
        id: id,
        title: (data['title'] ?? '').toString(),
        subtitle: (data['subtitle'] ?? '').toString(),
        content: (data['content'] ?? '').toString(),
        category: (data['category'] ?? '').toString(),
        readTime: (data['readTime'] ?? '').toString(),
        author: (data['author'] ?? '').toString(),
        published: data['is_published'] == true,
      ),
    );
    _jCtrl.add(List<JourneyPost>.from(_journeys));
    return id;
  }

  @override
  Future<void> updateJourneyPost(
      String postId, Map<String, dynamic> data) async {}

  @override
  Future<void> deleteJourneyPost(String postId) async {
    _journeys.removeWhere((j) => j.id == postId);
    _jCtrl.add(List<JourneyPost>.from(_journeys));
  }

  @override
  Future<String> createReferenceResource(Map<String, dynamic> data) async {
    final id = 'r_${_resources.length + 1}';
    _resources.add(
      ReferenceResource(
        id: id,
        title: (data['title'] ?? '').toString(),
        description: (data['description'] ?? '').toString(),
        category: (data['category'] ?? '').toString(),
        fileName: (data['fileName'] ?? '').toString(),
        downloadUrl: (data['downloadUrl'] ?? '').toString(),
        published: data['isPublished'] == true,
      ),
    );
    _rCtrl.add(List<ReferenceResource>.from(_resources));
    return id;
  }

  @override
  Future<void> updateReferenceResource(
      String resourceId, Map<String, dynamic> data) async {}

  @override
  Future<void> deleteReferenceResource(String resourceId) async {
    _resources.removeWhere((r) => r.id == resourceId);
    _rCtrl.add(List<ReferenceResource>.from(_resources));
  }
}

class _FakeActivityLogs implements AdminActivityLogRepository {
  _FakeActivityLogs(this.entries);
  final List<AdminActivityLogEntry> entries;

  @override
  Stream<List<AdminActivityLogEntry>> watchActivityLogs({int limit = 100}) =>
      Stream.value(entries);
}

class _NoopGateway implements FunctionsGateway {
  @override
  Future<Map<String, dynamic>> call(String functionName,
          {Map<String, dynamic>? parameters}) async =>
      const {};
}

ScholarBirdDependencies _buildDeps({
  AuthRepository? auth,
  UserRepository? users,
  ScholarshipRepository? scholarships,
  ApplicationRepository? applications,
  CommunityRepository? community,
  ModerationRepository? moderation,
  MentorRepository? mentors,
  NotificationRepository? notifications,
  UserDocumentRepository? documents,
  SubscriptionRepository? subscription,
  AiRepository? ai,
  AdminActivityLogRepository? activityLogs,
  ScholarshipThumbnailResolver? thumbnailResolver,
}) {
  return ScholarBirdDependencies(
    config: const AppConfig(target: AppPlatformTarget.web),
    authRepository: auth ??
        _StatefulAuth(
          initialUser: const AuthSessionUser(
            uid: 'u_web',
            email: 'web@scholarbird.app',
            displayName: 'Web Student',
            emailVerified: true,
          ),
        ),
    userRepository: users ??
        _MutableUsers(
          const UserProfile(
            uid: 'u_web',
            name: 'Web Student',
            email: 'web@scholarbird.app',
            country: 'Bangladesh',
          ),
        ),
    scholarshipRepository: scholarships ?? _RichScholarships(),
    applicationRepository: applications ?? _NoopApps(),
    subscriptionRepository: subscription ?? _NoopSub(),
    communityRepository: community ?? _NoopCommunity(),
    mentorRepository: mentors ?? _NoopMentors(),
    aiRepository: ai ?? _NoopAi(),
    moderationRepository: moderation ?? _NoopMod(),
    knowledgeRepository: _NoopKnowledge(),
    functionsGateway: _NoopGateway(),
    notificationRepository: notifications,
    documentRepository: documents,
    activityLogRepository: activityLogs,
    thumbnailResolver: thumbnailResolver,
  );
}

Widget _wrapWeb(ScholarBirdDependencies deps, Widget child) {
  final sub = SubscriptionController(
    authRepository: deps.authRepository,
    subscriptionRepository: deps.subscriptionRepository,
  );
  return ScholarBirdScope(
    dependencies: deps,
    child: SubscriptionScope(
      controller: sub,
      child: MaterialApp(
        theme: ScholarBirdTheme.light(),
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets(
      'Web Edit Profile validates inputs, saves preferences & unlocks AI readiness',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final users = _MutableUsers(
      const UserProfile(
        uid: 'u_web',
        name: '',
        email: 'web@scholarbird.app',
      ),
    );
    final deps = _buildDeps(users: users);

    await tester.pumpWidget(_wrapWeb(deps, const WebEditProfileView()));
    await tester.pumpAndSettle();

    // Form validation blocks blank full name
    final verticalScroll = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final saveButton = find.text('Save Profile & Preferences');
    await tester.scrollUntilVisible(
      saveButton,
      300,
      scrollable: verticalScroll,
    );
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'Full Name *'),
      -300,
      scrollable: verticalScroll,
    );
    expect(find.text('Enter your full name.'), findsOneWidget);
    expect(users.lastUpdatedFields, isNull);

    // Fill required name, select degree & Germany chip, validate CGPA bounds
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Full Name *'), 'Ada Lovelace');
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'CGPA (e.g. 3.75)'),
      250,
      scrollable: verticalScroll,
    );
    await tester.enterText(
        find.widgetWithText(TextFormField, 'CGPA (e.g. 3.75)'), '6.5');
    await tester.scrollUntilVisible(
      saveButton,
      300,
      scrollable: verticalScroll,
    );
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Enter CGPA between 0 and 5.0'),
      -250,
      scrollable: verticalScroll,
    );
    expect(find.text('Enter CGPA between 0 and 5.0'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'CGPA (e.g. 3.75)'), '3.92');
    await tester.drag(verticalScroll, const Offset(0, 260));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masters').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.widgetWithText(FilterChip, 'Germany'),
      250,
      scrollable: verticalScroll,
    );
    await tester.tap(find.widgetWithText(FilterChip, 'Germany'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      saveButton,
      300,
      scrollable: verticalScroll,
    );
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    final updated = await users.fetchProfile('u_web');
    expect(updated?.name, 'Ada Lovelace');
    expect(updated?.degree, 'Masters');
    expect(updated?.preferredStudyCountries, contains('Germany'));
    expect(updated?.hasEnoughInformation, isTrue);
  });

  testWidgets(
      'Web Notifications bell & inbox handle unread badge, mark-read, empty & error states',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Error state
    final failDeps =
        _buildDeps(notifications: _FakeNotifications(shouldFail: true));
    await tester.pumpWidget(_wrapWeb(failDeps, const WebNotificationsView()));
    await tester.pumpAndSettle();
    expect(find.text('Could not load notifications.'), findsOneWidget);

    // 2. Empty state
    final emptyDeps = _buildDeps(notifications: _FakeNotifications());
    await tester.pumpWidget(_wrapWeb(emptyDeps, const WebNotificationsView()));
    await tester.pumpAndSettle();
    expect(find.text('No Notifications Yet'), findsOneWidget);

    // 3. Audience filtering + mark-as-read via WebApp bell
    final notifs = _FakeNotifications(items: const [
      AppNotification(
        id: 'n1',
        title: 'DAAD Deadline Reminder',
        body: 'Submit documents before October 15.',
        status: 'sent',
        audienceType: 'all',
      ),
      AppNotification(
        id: 'n2',
        title: 'Pro Exclusive Webinar',
        body: 'Hidden from free accounts.',
        status: 'sent',
        audienceType: 'premium',
      ),
    ]);
    final liveDeps = _buildDeps(notifications: notifs);

    await tester.pumpWidget(ScholarBirdWebApp(dependencies: liveDeps));
    await tester.pumpAndSettle();
    expect(find.byTooltip('1 unread notifications'), findsOneWidget);

    await tester.tap(find.byTooltip('1 unread notifications'));
    await tester.pumpAndSettle();
    expect(find.text('DAAD Deadline Reminder'), findsOneWidget);
    expect(find.text('Pro Exclusive Webinar'), findsNothing);
    expect(find.text('New'), findsOneWidget);

    await tester.tap(find.text('DAAD Deadline Reminder'));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsNothing);
  });

  testWidgets(
      'Web Documents Vault uploads via Supabase repository & deletes with confirmation',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final docsRepo = _FakeDocuments();
    final deps = _buildDeps(documents: docsRepo);

    await tester.pumpWidget(
      _wrapWeb(
        deps,
        WebDocumentsView(
          filePicker: () async => WebPickedFile(
            fileName: 'passport_scan.pdf',
            bytes: Uint8List.fromList([1, 2, 3, 4]),
            contentType: 'application/pdf',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Passport'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Upload').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('passport_scan.pdf'), findsOneWidget);
    expect(find.byTooltip('View signed document'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete document'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.textContaining('passport_scan.pdf'), findsNothing);
  });

  testWidgets(
      'Web Scholarship Discovery supports Funding filter, Sort order & /saved route behind auth gate',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Auth gate blocks unauthenticated visit to /saved
    final signedOutDeps = _buildDeps(auth: _StatefulAuth(initialUser: null));
    await tester.pumpWidget(
      ScholarBirdWebApp(
        dependencies: signedOutDeps,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Student'), findsOneWidget);

    // 2. Signed-in Web filters by Funding & clears empty search
    final deps = _buildDeps();
    await tester.pumpWidget(ScholarBirdWebApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();
    expect(find.text('Zeta Global Grant'), findsOneWidget);
    expect(find.text('Alpha DAAD STEM Award'), findsOneWidget);

    await tester.tap(
      find.ancestor(
        of: find.text('Funding'),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fully Funded').last);
    await tester.pumpAndSettle();

    expect(find.text('Alpha DAAD STEM Award'), findsOneWidget);
    expect(find.text('Zeta Global Grant'), findsNothing);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Zeta Global Grant'), findsOneWidget);
  });

  testWidgets(
      'Web Password Reset validates email & surfaces AuthFailure error cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final deps = _buildDeps(
      auth: _StatefulAuth(initialUser: null, throwResetError: true),
    );
    await tester.pumpWidget(ScholarBirdWebApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Student'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Email address'),
      'missing@scholarbird.app',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Send'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not send password reset email:'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Web Profile displays unverified email banner with Resend and Refresh verification flow',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final auth = _StatefulAuth(
      initialUser: const AuthSessionUser(
        uid: 'u_web',
        email: 'unverified@scholarbird.app',
        displayName: 'Unverified Student',
        emailVerified: false,
      ),
    );
    final deps = _buildDeps(auth: auth);

    await tester.pumpWidget(ScholarBirdWebApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile & Resources'));
    await tester.pumpAndSettle();

    expect(find.text('Verify your email address'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Resend'));
    await tester.pumpAndSettle();
    expect(auth.verificationEmailsSent, 1);

    auth.verifyOnReload = true;
    await tester.tap(find.widgetWithText(OutlinedButton, 'I Verified'));
    await tester.pumpAndSettle();
    expect(find.text('Verify your email address'), findsNothing);
  });

  testWidgets(
      'Web Home dashboard matches Mobile App HomeContent sections on desktop (1280x800) and compact (390x844)',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        KeyedSubtree(
          key: ValueKey('web-home-${size.width}'),
          child: ScholarBirdWebApp(dependencies: _buildDeps()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ask AI'), findsOneWidget);
      expect(find.text('Unlock ScholarBird Pro'), findsOneWidget);
      expect(find.text('AI UPDATE'), findsOneWidget);
      expect(find.text('5 new matches'), findsOneWidget);
      expect(find.text('Applied'), findsWidgets);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Our Services'), findsOneWidget);
      expect(find.text('Mentoring'), findsOneWidget);
      expect(find.text('Reference Point'), findsOneWidget);
      expect(find.text('Build your application'), findsOneWidget);
      expect(find.text('Trending Scholarships'), findsOneWidget);
      expect(find.text('ScholarBird Community'), findsOneWidget);
    }
  });

  testWidgets(
      'Web top-left ScholarBird logo navigates back to Home from any tab (expanded, collapsed & compact)',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Desktop (1280x800): Expanded sidebar logo -> returns to Home from Scholarships
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('web-logo-desktop'),
        child: ScholarBirdWebApp(dependencies: _buildDeps()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();
    expect(find.text('Zeta Global Grant'), findsOneWidget);

    await tester.tap(find.byTooltip('Go to Home'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock ScholarBird Pro'), findsOneWidget);

    // 2. Desktop collapsed sidebar: top-left logo -> returns to Home from Scholarships
    await tester.tap(find.byTooltip('Collapse sidebar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expand sidebar'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Zeta Global Grant'), findsOneWidget);

    await tester.tap(find.byTooltip('Go to Home'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock ScholarBird Pro'), findsOneWidget);

    // 3. Compact (390x844): top-left AppBar logo -> returns to Home from Profile
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('web-logo-compact'),
        child: ScholarBirdWebApp(dependencies: _buildDeps()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile & Resources'));
    await tester.pumpAndSettle();
    expect(find.text('Profile & Resources'), findsOneWidget);

    await tester.tap(find.byTooltip('Go to Home'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock ScholarBird Pro'), findsOneWidget);
  });

  testWidgets(
      'FirestoreMappers & Profile view resolve Supabase profileImage and render UserProfileAvatar',
      (tester) async {
    const supabaseUrl =
        'https://unhqqupfesjhjzjioweg.supabase.co/storage/v1/object/public/profile-images/hadi-uid.jpg?t=123';
    final mappedCanonical = FirestoreMappers.userProfileFromMap('hadi-uid', {
      'name': 'Abdullah Hadi',
      'email': 'dmrconlineclass@gmail.com',
      'profileImage': supabaseUrl,
      'photoUrl': '',
    });
    expect(mappedCanonical.photoUrl, supabaseUrl);

    final mappedRelative = FirestoreMappers.userProfileFromMap('hadi-uid', {
      'profileImage': 'hadi-uid.jpg',
    });
    expect(
      mappedRelative.photoUrl,
      '${SupabaseConfig.url}/storage/v1/object/public/${SupabaseConfig.profileImagesBucket}/hadi-uid.jpg',
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final deps = _buildDeps(
      auth: _StatefulAuth(
        initialUser: const AuthSessionUser(
          uid: 'hadi-uid',
          email: 'dmrconlineclass@gmail.com',
          displayName: 'Abdullah Hadi',
          emailVerified: true,
        ),
      ),
      users: _MutableUsers(
        const UserProfile(
          uid: 'hadi-uid',
          name: 'Abdullah Hadi',
          email: 'dmrconlineclass@gmail.com',
          photoUrl: supabaseUrl,
        ),
      ),
    );
    await tester.pumpWidget(ScholarBirdWebApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile & Resources'));
    await tester.pumpAndSettle();

    final avatarImages = tester.widgetList<Image>(
      find.descendant(
        of: find.byType(StudentProfileView),
        matching: find.byType(Image),
      ),
    );
    expect(
      avatarImages.any(
        (img) =>
            img.image is NetworkImage &&
            (img.image as NetworkImage).url == supabaseUrl,
      ),
      isTrue,
    );
  });

  test('ScholarshipFilterService supports IELTS, minCGPA & maxBacklogs', () {
    const list = [
      Scholarship(
        id: 'a',
        title: 'Strict Award',
        country: 'UK',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2026-10-01',
        description: 'Requires high CGPA and IELTS',
        minCgpa: 3.7,
        maxBacklogs: 0,
        ieltsRequired: true,
      ),
      Scholarship(
        id: 'b',
        title: 'Flexible Award',
        country: 'Germany',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2026-11-01',
        description: 'Allows 2 backlogs and no IELTS',
        minCgpa: 2.8,
        maxBacklogs: 2,
        ieltsRequired: false,
      ),
    ];

    final filtered = ScholarshipFilterService.filter(
      scholarships: list,
      ieltsFilter: 'Not Required',
      maxMinCgpa: 3.0,
      maxBacklogsAllowed: 2,
    );
    expect(filtered.map((s) => s.id).toList(), ['b']);
  });

  testWidgets('OnboardingView renders 3 slides & completes cleanly',
      (tester) async {
    var finished = false;
    await tester.pumpWidget(
      _wrapWeb(
        _buildDeps(),
        OnboardingView(onFinished: () => finished = true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Discover Scholarships'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Track Applications'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Smart Filtering'), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
  });

  testWidgets('WebEditProfileView uploads and removes profile photo',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final users = _MutableUsers(
      const UserProfile(
        uid: 'u_web',
        name: 'Web Student',
        email: 'web@scholarbird.app',
      ),
    );
    await tester.pumpWidget(
      _wrapWeb(
        _buildDeps(users: users),
        WebEditProfileView(
          imagePicker: () async => WebPickedFile(
            fileName: 'avatar.jpg',
            bytes: Uint8List.fromList([1, 2, 3, 4]),
            contentType: 'image/jpeg',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Change Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Profile photo updated.'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove photo'));
    await tester.pumpAndSettle();
    expect(users.photoRemoved, isTrue);
  });

  testWidgets(
      'AdminConsoleView Notification Composer & Content tabs work seamlessly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final notifs = _FakeNotifications();
    await tester.pumpWidget(
      _wrapWeb(
        _buildDeps(notifications: notifs),
        AdminConsoleView(onSignedOut: () {}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notification Composer'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Title *'),
      'DAAD Window Open',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Message *'),
      'Apply before October 15.',
    );
    await tester.tap(find.text('Send Broadcast'));
    await tester.pumpAndSettle();
    expect(find.text('DAAD Window Open'), findsOneWidget);

    await tester.tap(find.text('Content & Mentors'));
    await tester.pumpAndSettle();
    expect(find.text('Mentors, Resources & Journeys'), findsOneWidget);
  });

  testWidgets(
      'Floating ScholarBird Bird Assistant opens AI Chat popup on desktop & compact',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final proSub = _ConfigurableSub(
      info: SubscriptionInfo(
        status: 'premium',
        plan: 'pro_monthly',
        expiry: DateTime.now().add(const Duration(days: 30)),
      ),
    );

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('bird-desktop'),
        child: ScholarBirdWebApp(
          dependencies: _buildDeps(subscription: proSub),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      File('apps/web/assets/images/bird_ai.webp').existsSync(),
      isTrue,
    );
    expect(
      File('apps/web/assets/images/bird_ai.png').existsSync(),
      isTrue,
    );
    expect(find.byTooltip('Ask ScholarBird AI'), findsOneWidget);
    final birdImages = tester
        .widgetList<Image>(
          find.descendant(
            of: find.byTooltip('Ask ScholarBird AI'),
            matching: find.byType(Image),
          ),
        )
        .where(
          (img) =>
              img.image is AssetImage &&
              (img.image as AssetImage)
                  .assetName
                  .endsWith('assets/images/bird_ai.webp'),
        );
    expect(birdImages, isNotEmpty);

    await tester.tap(find.byTooltip('Ask ScholarBird AI'));
    await tester.pumpAndSettle();
    expect(find.text('ScholarBird AI Chat'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Ask ScholarBird AI…'),
      'Which EU scholarships waive IELTS?',
    );
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.text('ok'), findsOneWidget);

    // Compact layout & reduced-motion preservation
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          disableAnimations: true,
        ),
        child: KeyedSubtree(
          key: const ValueKey<String>('bird-compact'),
          child: ScholarBirdWebApp(
            dependencies: _buildDeps(subscription: proSub),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ask ScholarBird AI'), findsOneWidget);
    final compactBirdImages = tester
        .widgetList<Image>(
          find.descendant(
            of: find.byTooltip('Ask ScholarBird AI'),
            matching: find.byType(Image),
          ),
        )
        .where(
          (img) =>
              img.image is AssetImage &&
              (img.image as AssetImage)
                  .assetName
                  .endsWith('assets/images/bird_ai.png'),
        );
    expect(compactBirdImages, isNotEmpty);
    await tester.tap(find.byTooltip('Ask ScholarBird AI'));
    await tester.pumpAndSettle();
    expect(find.text('ScholarBird AI Chat'), findsOneWidget);
  });

  testWidgets(
      'Wide Web renders left-aligned content, taller goFLY sponsor card, and lower patrolling bird',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    expect(File('apps/web/assets/images/gofly_sponsor.jpg').existsSync(), isTrue);
    expect(File('assets/images/gofly_sponsor.jpg').existsSync(), isFalse);

    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('sponsor-rail-1920'),
        child: ScholarBirdWebApp(dependencies: _buildDeps()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SPONSORED'), findsOneWidget);
    expect(find.text('goFLY'), findsOneWidget);
    expect(find.text('goFLY Limited · Travel Partner'), findsOneWidget);
    expect(find.text('Visit goflybd.com'), findsOneWidget);
    expect(find.byTooltip('Visit goflybd.com'), findsOneWidget);
    expect(find.byTooltip('Ask ScholarBird AI'), findsOneWidget);

    final greetingRect =
        tester.getRect(find.text('Find scholarships that fit you.'));
    final sponsorRect = tester.getRect(find.byTooltip('Visit goflybd.com'));
    final birdRect = tester.getRect(find.byTooltip('Ask ScholarBird AI'));

    // Main content shifts left near sidebar instead of centering with huge left gap.
    expect(greetingRect.left, lessThan(320));
    expect(greetingRect.right, lessThanOrEqualTo(sponsorRect.left));

    // Taller sponsor card (> 520px on 1080p) leaves bottom space with bird positioned low.
    expect(sponsorRect.height, greaterThan(520));
    expect(sponsorRect.bottom, lessThan(birdRect.top));
    final spaceMidY = (sponsorRect.bottom + (1080 - 16)) / 2;
    expect(birdRect.center.dy, greaterThan(spaceMidY));

    // Compact web viewport hides the desktop sponsor rail cleanly.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('sponsor-rail-compact'),
        child: ScholarBirdWebApp(dependencies: _buildDeps()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Visit goflybd.com'), findsNothing);
    expect(find.byTooltip('Ask ScholarBird AI'), findsOneWidget);

    // Patrol flight moves bird horizontally right and back left on wide web.
    WebShellScreen.debugForceBirdPatrol = true;
    addTearDown(() => WebShellScreen.debugForceBirdPatrol = null);
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('sponsor-rail-patrol'),
        child: ScholarBirdWebApp(dependencies: _buildDeps()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final xStart = tester.getRect(find.byTooltip('Ask ScholarBird AI')).center.dx;
    await tester.pump(const Duration(milliseconds: 1200));
    final xRight = tester.getRect(find.byTooltip('Ask ScholarBird AI')).center.dx;
    expect(xRight, greaterThan(xStart + 20));
    final flipWhileMovingRight = tester.widget<Transform>(
      find
          .ancestor(
            of: find.byTooltip('Ask ScholarBird AI'),
            matching: find.byType(Transform),
          )
          .first,
    );
    expect(flipWhileMovingRight.transform.storage[0], greaterThan(0));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 1600));
    final xReturnLeft =
        tester.getRect(find.byTooltip('Ask ScholarBird AI')).center.dx;
    expect(xReturnLeft, lessThan(xRight - 20));
    final flipWhileMovingLeft = tester.widget<Transform>(
      find
          .ancestor(
            of: find.byTooltip('Ask ScholarBird AI'),
            matching: find.byType(Transform),
          )
          .first,
    );
    expect(flipWhileMovingLeft.transform.storage[0], lessThan(0));
  });

  testWidgets(
      'WebAppScholarshipCard renders top-half banner, larger title, and preserves theme & fields',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final scale in const [1.0, 1.4]) {
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(1440, 900),
            textScaler: TextScaler.linear(scale),
          ),
          child: KeyedSubtree(
            key: ValueKey<String>('card-redesign-$scale'),
            child: ScholarBirdWebApp(dependencies: _buildDeps()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Scholarships').first);
      await tester.pumpAndSettle();

      final cardFinder = find.byType(WebAppScholarshipCard).first;
      expect(cardFinder, findsOneWidget);
      final cardRect = tester.getRect(cardFinder);
      final bannerClipFinder = find
          .descendant(
            of: cardFinder,
            matching: find.byType(ClipRRect),
          )
          .first;
      final bannerRect = tester.getRect(bannerClipFinder);
      expect((bannerRect.width - cardRect.width).abs(), lessThanOrEqualTo(2));
      expect(bannerRect.height, greaterThanOrEqualTo(136));

      final titleFinder = find.descendant(
        of: cardFinder,
        matching: find.text('Zeta Global Grant'),
      );
      expect(titleFinder, findsOneWidget);
      final titleRect = tester.getRect(titleFinder);
      expect(bannerRect.bottom, lessThanOrEqualTo(titleRect.top));

      final titleStyle = tester.widget<Text>(titleFinder).style!;
      expect(titleStyle.fontSize, 17.5);
      expect(titleStyle.color, WebAppVisuals.textPrimary);

      final countryFinder = find.descendant(
        of: cardFinder,
        matching: find.text('UK'),
      );
      final deadlineFinder = find.descendant(
        of: cardFinder,
        matching: find.text('Deadline: 2026-12-01'),
      );
      expect(countryFinder, findsOneWidget);
      expect(deadlineFinder, findsOneWidget);
      expect(
        tester.widget<Text>(countryFinder).style?.color,
        WebAppVisuals.textSecondary,
      );
      expect(
        tester.widget<Text>(deadlineFinder).style?.color,
        WebAppVisuals.textMuted,
      );
      expect(
        find.descendant(
          of: cardFinder,
          matching: find.byTooltip('Save scholarship'),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets(
      'Web Applications tab renders rich large picture cards with checklist progress on wide and compact viewports',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final appsRepo = _NoopApps(
      items: [
        ScholarshipApplication(
          id: 'app_1',
          userId: 'u_web',
          scholarshipId: 's2',
          scholarshipTitle: 'Erasmus Mundus Scholarship',
          country: 'Europe',
          degree: 'Master',
          status: ApplicationStatus.submitted,
          rawStatus: 'submitted',
          appliedAt: DateTime(2026, 12, 6),
          checklist: const <String, bool>{
            'passport': true,
            'cv': true,
            'sop': true,
          },
        ),
      ],
    );

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('apps-wide'),
        child: ScholarBirdWebApp(dependencies: _buildDeps(applications: appsRepo)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Applications').first);
    await tester.pumpAndSettle();

    expect(find.byType(DataTable), findsNothing);
    expect(find.text('My Applications'), findsOneWidget);
    expect(find.text('1 Application'), findsOneWidget);
    expect(find.text('Erasmus Mundus Scholarship'), findsOneWidget);
    expect(find.text('Europe'), findsOneWidget);
    expect(find.text('Master'), findsOneWidget);
    expect(find.text('Submitted'), findsOneWidget);
    expect(find.text('Dec 6, 2026'), findsOneWidget);
    expect(find.text('Checklist · 3 / 7 completed'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Checklist'));
    await tester.pumpAndSettle();
    expect(find.text('Application Status'), findsOneWidget);
    expect(find.text('Valid Passport'), findsOneWidget);

    // Compact layout with 1.4x font scale renders cleanly without overflow.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          textScaler: TextScaler.linear(1.4),
        ),
        child: KeyedSubtree(
          key: const ValueKey<String>('apps-compact'),
          child: _wrapWeb(
            _buildDeps(applications: appsRepo),
            const Scaffold(body: ApplicationsListView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Erasmus Mundus Scholarship'), findsOneWidget);
    expect(find.text('Checklist · 3 / 7 completed'), findsOneWidget);
  });

  testWidgets(
      'Mentors listing & MentorDetailView resolve Supabase mentor photos and render rich profile UI',
      (tester) async {
    const armanPhoto =
        'https://unhqqupfesjhjzjioweg.supabase.co/storage/v1/object/public/mentor-images/mentors-marketplace/arman.jpg';
    expect(
      FirestoreMappers.resolveMentorPhotoUrl({'profilePhoto': armanPhoto}),
      armanPhoto,
    );
    expect(
      FirestoreMappers.resolveMentorPhotoUrl({
        'image': 'mentors-marketplace/arman.jpg',
      }),
      '${SupabaseConfig.url}/storage/v1/object/public/${SupabaseConfig.mentorImagesBucket}/mentors-marketplace/arman.jpg',
    );

    final mentorsRepo = _NoopMentors(
      initialMentors: const [
        MentorProfile(
          id: 'arman_id',
          name: 'Arman Hossain',
          profilePhoto: armanPhoto,
          designation: 'Graduate Research Mentor',
          university: 'PSTU',
          country: 'Bangladesh',
          education: ['B.Sc. in Computer Science, PSTU'],
          expertise: ['SOP Review', 'DAAD & Erasmus'],
          yearsExperience: 4,
          languages: ['English', 'Bangla'],
          bio: 'A motivated person who always stay positive',
          whatsapp: '+8801700000000',
          email: 'arman@scholarbird.app',
          hourlyPrice: 200,
          packagePrice: 1500,
          currency: 'BDT',
          rating: 4.9,
          totalReviews: 12,
          successRate: 94,
          studentsHelped: 45,
          responseTime: 'Within 2 hrs',
          availability: 'Weekends & Evenings',
          verified: true,
          premiumOnly: true,
          testimonials: [
            MentorTestimonial(
              authorName: 'Nadia Rahman',
              comment: 'Very clear feedback on my Erasmus SOP.',
              rating: 5,
            ),
          ],
        ),
      ],
    );

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('mentors-wide'),
        child: ScholarBirdWebApp(dependencies: _buildDeps(mentors: mentorsRepo)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mentors').first);
    await tester.pumpAndSettle();

    expect(find.text('Find your mentor'), findsOneWidget);
    expect(find.text('Reference Point'), findsOneWidget);
    expect(find.text('Arman Hossain'), findsOneWidget);
    final listingImages = tester.widgetList<Image>(
      find.descendant(
        of: find.byType(MentorMarketplaceView),
        matching: find.byType(Image),
      ),
    );
    expect(
      listingImages.any(
        (img) =>
            img.image is NetworkImage &&
            (img.image as NetworkImage).url == armanPhoto,
      ),
      isTrue,
    );

    await tester.tap(find.text('Arman Hossain'));
    await tester.pumpAndSettle();

    expect(find.text('About Mentor'), findsOneWidget);
    expect(find.text('Academic Background'), findsOneWidget);
    expect(find.text('Areas of Expertise'), findsOneWidget);
    expect(find.text('Available Packages'), findsOneWidget);
    expect(find.text('WhatsApp'), findsWidgets);
    expect(find.text('Email'), findsWidgets);
    expect(find.text('Chat on WhatsApp'), findsOneWidget);
    expect(find.text('94%'), findsOneWidget);
    expect(find.text('45+'), findsOneWidget);
    expect(find.text('Nadia Rahman'), findsOneWidget);

    final detailImages = tester.widgetList<Image>(
      find.descendant(
        of: find.byType(MentorDetailView),
        matching: find.byType(Image),
      ),
    );
    expect(
      detailImages.any(
        (img) =>
            img.image is NetworkImage &&
            (img.image as NetworkImage).url == armanPhoto,
      ),
      isTrue,
    );

    // Wide layout places big portrait on the right of full details column.
    final aboutRect = tester.getRect(find.text('About Mentor'));
    final bigPhotoRect = tester.getRect(
      find.descendant(
        of: find.byType(MentorDetailView),
        matching: find.byType(Image),
      ).first,
    );
    expect(bigPhotoRect.width, greaterThanOrEqualTo(350));
    expect(bigPhotoRect.height, greaterThanOrEqualTo(400));
    expect(bigPhotoRect.left, greaterThan(aboutRect.right));

    // Compact profile viewport with 1.4x font scale renders cleanly without overflow.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          textScaler: TextScaler.linear(1.4),
        ),
        child: KeyedSubtree(
          key: const ValueKey<String>('mentor-detail-compact'),
          child: _wrapWeb(
            _buildDeps(mentors: mentorsRepo),
            MentorDetailView(
              mentor: (await mentorsRepo.watchMentors().first).first,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('About Mentor'), findsOneWidget);
    expect(find.text('Available Packages'), findsOneWidget);
  });

  testWidgets(
      'Reference Point on Web renders search, department filters, faculty cards, and actions',
      (tester) async {
    final mentorsRepo = _NoopMentors(
      facultyReferences: const <Mentor>[
        Mentor(
          id: 'oth-001',
          name: 'Dr. Asif Mahmud',
          designation: 'Professor',
          department: MentorDepartment.others,
          university: 'University of Dhaka',
          researchInterests: ['Applied Mathematics', 'Numerical Analysis'],
          bio: 'Builds numerical models for epidemiology and climate studies.',
          email: 'asif.mahmud@du.ac.bd',
          phone: '+880-2-9661900 Ext. 4156',
          officeRoom: 'Math 312',
          availableDays: ['Sun', 'Thu'],
          availableTime: '1:00 PM – 3:00 PM',
        ),
        Mentor(
          id: 'cs-001',
          name: 'Dr. Ayesha Rahman',
          designation: 'Professor',
          department: MentorDepartment.computerScience,
          university: 'North South University',
          researchInterests: ['Machine Learning', 'NLP'],
          bio: 'Leads the Language Intelligence Lab focused on low-resource NLP.',
          email: 'ayesha.rahman@northsouth.edu',
          phone: '+880-2-55668200 Ext. 2145',
          officeRoom: 'NAC 512',
          availableDays: ['Sun', 'Tue'],
          availableTime: '11:00 AM – 1:00 PM',
        ),
      ],
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<String>('reference-point-wide'),
        child: _wrapWeb(
          _buildDeps(mentors: mentorsRepo),
          const FacultyReferencePointView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reference Point'), findsOneWidget);
    expect(find.text('Dr. Asif Mahmud'), findsOneWidget);
    expect(find.text('Dr. Ayesha Rahman'), findsOneWidget);
    expect(find.text('DM'), findsOneWidget);
    expect(find.text('DR'), findsOneWidget);
    expect(find.text('Email'), findsWidgets);
    expect(find.text('Call'), findsWidgets);
    expect(find.text('Copy'), findsWidgets);

    // Department filter chip filters cleanly to Computer Science only.
    await tester.tap(find.text('Computer Science'));
    await tester.pumpAndSettle();

    expect(find.text('Dr. Ayesha Rahman'), findsOneWidget);
    expect(find.text('Dr. Asif Mahmud'), findsNothing);
  });

  testWidgets('AdminConsoleView Users tab grants Pro membership cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final users = _MutableUsers(
      const UserProfile(
        uid: 'hadi-uid',
        name: 'Abdullah Hadi',
        email: 'dmrconlineclass@gmail.com',
      ),
    );
    await tester.pumpWidget(
      _wrapWeb(
        _buildDeps(users: users),
        AdminConsoleView(onSignedOut: () {}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Users').first);
    await tester.pumpAndSettle();
    expect(find.text('dmrconlineclass@gmail.com'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);

    await tester.tap(find.byTooltip('Manage user'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grant Pro Membership'));
    await tester.pumpAndSettle();

    expect(users.lastUpdatedFields?['subscriptionStatus'], 'premium');
    expect(users.lastUpdatedFields?['premium'], isTrue);
    expect(find.text('Pro'), findsOneWidget);
  });

  testWidgets(
      'AdminConsoleView Content CRUD (Mentor, Resource, Journey), Activity Logs & System Settings work',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final deps = _buildDeps(
      activityLogs: _FakeActivityLogs([
        AdminActivityLogEntry(
          id: 'log_1',
          action: 'grantPremiumDemo',
          actor: 'admin@scholarbird.app',
          target: 'hadi-uid',
          createdAt: DateTime(2026, 12, 5),
        ),
      ]),
    );
    await tester
        .pumpWidget(_wrapWeb(deps, AdminConsoleView(onSignedOut: () {})));
    await tester.pumpAndSettle();

    // 1. System Health & Settings tab
    await tester.tap(find.text('System Health'));
    await tester.pumpAndSettle();
    expect(find.text('System Health & Settings'), findsOneWidget);
    expect(find.text('Live Collection Counters'), findsOneWidget);

    // 2. Content & Mentors CRUD tab
    await tester.tap(find.text('Content & Mentors'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Mentor'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Mentor Name *'),
      'Dr. Karim',
    );
    await tester.tap(find.text('Save Mentor'));
    await tester.pumpAndSettle();
    expect(find.text('Dr. Karim'), findsOneWidget);

    await tester.tap(find.text('Add Resource'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Title *'),
      'MIT SOP Sample',
    );
    await tester.tap(find.text('Save Resource'));
    await tester.pumpAndSettle();
    expect(find.text('MIT SOP Sample'), findsOneWidget);

    await tester.tap(find.text('Add Story'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Title *'),
      'Chevening 2027 Guide',
    );
    await tester.tap(find.text('Save Story'));
    await tester.pumpAndSettle();
    expect(find.text('Chevening 2027 Guide'), findsOneWidget);

    // 3. Activity Logs tab
    await tester.tap(find.text('Activity Logs'));
    await tester.pumpAndSettle();
    expect(find.text('grantPremiumDemo'), findsOneWidget);
  });

  testWidgets(
      'StudentProfileView auto-renders cross-platform EmailVerificationBanner when unverified',
      (tester) async {
    final auth = _StatefulAuth(
      initialUser: const AuthSessionUser(
        uid: 'u_mob',
        email: 'mobile@scholarbird.app',
        displayName: 'Mobile Student',
        emailVerified: false,
      ),
    );
    await tester.pumpWidget(
      _wrapWeb(
        _buildDeps(auth: auth),
        Scaffold(body: StudentProfileView(onSignedOut: () {})),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verify your email address'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Resend'));
    await tester.pumpAndSettle();
    expect(auth.verificationEmailsSent, 1);

    auth.verifyOnReload = true;
    await tester.tap(find.widgetWithText(OutlinedButton, 'I Verified'));
    await tester.pumpAndSettle();
    expect(find.text('Verify your email address'), findsNothing);
  });

  test('ScholarshipFlyerParser extracts JSON and notice tables accurately', () {
    const sampleNotice = '''
High Commission of New Zealand Scholarships 2027 (Fully Funded)
University: University of Auckland, University of Otago, Victoria University
Degree Level: Bachelor's, Postgraduate Diploma, Master's, PhD
Scholarship Coverage: Fully Funded
Award Country: New Zealand
Last Date: Varies
Eligibility Criteria: Meet university academic and English language requirements.
Popular Program Areas: Information Technology, Engineering, Business
apply link: study.abgram.in
''';
    final heuristic =
        ScholarshipFlyerParser.parseNoticeTextHeuristic(sampleNotice);
    expect(heuristic.title,
        contains('High Commission of New Zealand Scholarships 2027'));
    expect(heuristic.university, contains('University of Auckland'));
    expect(heuristic.country, 'New Zealand');
    expect(heuristic.degree, contains('PhD'));
    expect(heuristic.funding, 'Fully Funded');
    expect(heuristic.deadline, 'Varies');
    expect(heuristic.field, contains('Information Technology'));
    expect(heuristic.officialUrl, 'https://study.abgram.in');

    final fromJson = ScholarshipFlyerParser.parseGeminiResponse('''
```json
{
  "title": "High Commission of New Zealand Scholarships 2027",
  "university": "University of Auckland, University of Otago",
  "country": "New Zealand",
  "degree": "Bachelor's, Master's, PhD",
  "field": "IT, Engineering, Agriculture",
  "funding": "Fully Funded",
  "amount": "Full Tuition + Stipend",
  "deadline": "2027-05-31",
  "officialUrl": "study.abgram.in",
  "eligibility": ["Citizens of partner countries"],
  "benefits": ["Tuition fees"],
  "documents": ["Transcript"],
  "minCgpa": 3.25,
  "ieltsRequired": true,
  "researchRequired": false,
  "description": "Supports students from partner countries in New Zealand."
}
```
''');
    expect(fromJson.title, 'High Commission of New Zealand Scholarships 2027');
    expect(fromJson.officialUrl, 'https://study.abgram.in');
    expect(fromJson.minCgpa, 3.25);
    expect(fromJson.ieltsRequired, isTrue);
  });

  testWidgets(
      'Web Admin & Moderator Scholarships tabs render rich left-pic cards, AI Camera flyer scan, and preserve mobile UI',
      (tester) async {
    final pngBytes = Uint8List.fromList(const <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ]);
    final visionAi = _FakeMultimodalAi('''
{
  "title": "High Commission of New Zealand Scholarships 2027",
  "university": "University of Auckland, University of Otago",
  "country": "New Zealand",
  "degree": "Bachelor's, Master's, PhD",
  "field": "IT, Engineering, Business",
  "funding": "Fully Funded",
  "amount": "Full Tuition + Living Allowance",
  "deadline": "2027-06-30",
  "officialUrl": "study.abgram.in",
  "eligibility": ["Partner country citizen"],
  "benefits": ["Tuition + Flights"],
  "documents": ["Passport", "Transcript"],
  "minCgpa": 3.0,
  "ieltsRequired": true,
  "researchRequired": false,
  "description": "Official High Commission of New Zealand Scholarships 2027 programme."
}
''');
    final repo = _MutableAdminScholarships(const <Scholarship>[
      Scholarship(
        id: 'sch_existing',
        title: 'Romania Gov Grant',
        university: 'University of Bucharest',
        country: 'Romania',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2027-04-30',
        field: 'Engineering',
        description: 'Romanian Ministry grant.',
      ),
    ]);

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Web Admin Panel -> Scholarships tab shows rich cards + wide AI Camera Add dialog.
    await tester.pumpWidget(
      ScholarshipMediaCaptureScope(
        captureFromCamera: (_) async => PickedScholarshipMedia(
          fileName: 'nz_flyer.png',
          bytes: pngBytes,
          mimeType: 'image/png',
        ),
        pickFromGallery: (_) async => PickedScholarshipMedia(
          fileName: 'nz_campus.png',
          bytes: pngBytes,
          mimeType: 'image/png',
        ),
        child: _wrapWeb(
          _buildDeps(scholarships: repo, ai: visionAi),
          AdminConsoleView(onSignedOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();

    expect(find.text('Scholarships Catalogue'), findsOneWidget);
    expect(find.text('Country: Romania'), findsOneWidget);
    expect(find.text('Degree: Master'), findsOneWidget);
    expect(find.text('Funded: Fully Funded'), findsOneWidget);
    expect(find.text('Deadline: 2027-04-30'), findsOneWidget);

    await tester.tap(find.text('Add Scholarship'));
    await tester.pumpAndSettle();

    // Dialog should use wide studio dimensions (> 900px width) on 1440px screen.
    final dialogRect = tester.getRect(find.byType(WebScholarshipEditorDialog));
    expect(dialogRect.width, greaterThan(900));

    // Tap AI Camera Scan in the dialog header -> scans photo via Vision AI -> fills fields cleanly.
    await tester.tap(
      find.descendant(
        of: find.byType(WebScholarshipEditorDialog),
        matching: find.text('AI Camera Scan'),
      ),
    );
    await tester.pumpAndSettle();
    expect(visionAi.imageCallCount, 1);
    expect(
      find.text('High Commission of New Zealand Scholarships 2027'),
      findsOneWidget,
    );

    await tester.tap(find.text('Save & Publish'));
    await tester.pumpAndSettle();
    expect(repo.createdPayloads.length, 1);
    expect(repo.createdPayloads.first['funding'], 'Fully Funded');
    expect(repo.createdPayloads.first['fundingType'], 'Fully Funded');
    expect(repo.createdPayloads.first['country'], 'New Zealand');
    expect(repo.createdPayloads.first['deadline'], '2027-06-30');
    expect(repo.createdPayloads.first['isHidden'], isFalse);

    // 2. Web Moderator Panel -> includes Scholarships tab and obeys Firestore update allowlist.
    final modAuth = _StatefulAuth(
      initialUser: const AuthSessionUser(
        uid: 'u_mod',
        email: 'mod@scholarbird.app',
        displayName: 'Maya Mod',
        emailVerified: true,
      ),
    );
    final modUsers = _MutableUsers(
      const UserProfile(
        uid: 'u_mod',
        name: 'Maya Mod',
        email: 'mod@scholarbird.app',
        role: UserRole.moderator,
      ),
    );
    await tester.pumpWidget(
      ScholarshipMediaCaptureScope(
        captureFromCamera: (_) async => null,
        pickFromGallery: (_) async => null,
        child: _wrapWeb(
          _buildDeps(
            auth: modAuth,
            users: modUsers,
            scholarships: repo,
            ai: visionAi,
          ),
          ModeratorWorkspaceView(onSignedOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();
    expect(find.text('Moderator · Scholarships Management'), findsOneWidget);
    expect(find.byTooltip('Delete Scholarship'), findsNothing);

    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & Publish'));
    await tester.pumpAndSettle();

    expect(repo.updatedPayloads.length, 1);
    final modUpdate = repo.updatedPayloads.first;
    expect(modUpdate.containsKey('funding'), isTrue);
    expect(modUpdate.containsKey('fundingType'), isTrue);
    expect(modUpdate.containsKey('university'), isFalse);
    expect(modUpdate.containsKey('imageUrl'), isFalse);
    expect(modUpdate.containsKey('officialUrl'), isFalse);
    expect(modUpdate.containsKey('featured'), isFalse);

    // 3. Mobile Moderator Workspace stays untouched (no Scholarships tab).
    tester.view.physicalSize = const Size(390, 844);
    final mobileDeps = ScholarBirdDependencies(
      config: const AppConfig(target: AppPlatformTarget.mobile),
      authRepository: _StatefulAuth(
        initialUser: const AuthSessionUser(
          uid: 'u_mob',
          email: 'modmob@scholarbird.app',
          displayName: 'Mod',
          emailVerified: true,
        ),
      ),
      userRepository: _MutableUsers(
        const UserProfile(
          uid: 'u_mob',
          name: 'Mod',
          role: UserRole.moderator,
        ),
      ),
      scholarshipRepository: repo,
      applicationRepository: _NoopApps(),
      subscriptionRepository: _NoopSub(),
      communityRepository: _NoopCommunity(),
      mentorRepository: _NoopMentors(),
      aiRepository: visionAi,
      moderationRepository: _NoopMod(),
      knowledgeRepository: _NoopKnowledge(),
      functionsGateway: _NoopGateway(),
    );
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: mobileDeps,
        child: MaterialApp(
          theme: ScholarBirdTheme.light(),
          home: ModeratorWorkspaceView(onSignedOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Scholarships'), findsNothing);
  });

  test('ApplicationStatus parses waiting variants & mappers read profileSnapshot',
      () {
    expect(ApplicationStatus.fromRaw('waiting'), ApplicationStatus.underReview);
    expect(
        ApplicationStatus.fromRaw('waitlisted'), ApplicationStatus.underReview);
    expect(ApplicationStatus.fromRaw('applied'), ApplicationStatus.submitted);
    expect(ApplicationStatus.fromRaw('approved'), ApplicationStatus.accepted);

    final mapped = FirestoreMappers.applicationFromMap('u1_sch1', {
      'userId': 'u1',
      'scholarshipId': 'sch1',
      'scholarshipTitle': 'NZ High Commission',
      'university': 'University of Auckland',
      'status': 'waiting',
      'profileSnapshot': {
        'name': 'Tasnim Rahman',
        'email': 'tasnim@example.edu',
        'profileImage': 'u1.jpg',
      },
      'documentsSnapshot': {'cv': {}, 'transcript': {}},
    });
    expect(mapped.status, ApplicationStatus.underReview);
    expect(mapped.applicantName, 'Tasnim Rahman');
    expect(mapped.applicantEmail, 'tasnim@example.edu');
    expect(mapped.university, 'University of Auckland');
    expect(mapped.applicantPhotoUrl, contains('/profile-images/u1.jpg'));
    expect(mapped.documentCount, 2);
  });

  testWidgets(
      'Web Admin switches cleanly from Scholarships -> Applications (Applied/Waiting/Approved/Rejected) -> Users (left pic + right basic details) while preserving Mobile UI',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final scholarshipsRepo = _MutableAdminScholarships(const <Scholarship>[
      Scholarship(
        id: 'sch_1',
        title: 'Romania Gov Grant',
        university: 'University of Bucharest',
        country: 'Romania',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2027-04-30',
        description: 'Fully funded masters.',
      ),
    ]);

    final usersRepo = _MultiUsers(const <UserProfile>[
      UserProfile(
        uid: 'u_1',
        name: 'Ayesha Siddika',
        email: 'ayesha@nsu.edu',
        phone: '+8801711000001',
        country: 'Bangladesh',
        nationality: 'Bangladeshi',
        university: 'North South University',
        degree: 'BSc Computer Science',
        cgpa: 3.88,
        graduationYear: '2026',
        subscriptionStatus: 'premium',
      ),
      UserProfile(
        uid: 'u_2',
        name: 'Tariqul Islam',
        email: 'tariqul@buet.ac.bd',
        phone: '+8801811000002',
        country: 'Bangladesh',
        university: 'BUET',
        degree: 'BSc EEE',
        cgpa: 3.74,
        subscriptionStatus: 'free',
      ),
    ]);

    final appsRepo = _MutableAdminApplications(<ScholarshipApplication>[
      ScholarshipApplication(
        id: 'app_1',
        userId: 'u_1',
        scholarshipId: 'sch_1',
        scholarshipTitle: 'Romania Gov Grant',
        country: 'Romania',
        degree: 'Master',
        status: ApplicationStatus.submitted,
        rawStatus: 'submitted',
        appliedAt: DateTime(2027, 1, 15),
        documentCount: 3,
      ),
      ScholarshipApplication(
        id: 'app_2',
        userId: 'u_2',
        scholarshipId: 'sch_1',
        scholarshipTitle: 'Romania Gov Grant',
        country: 'Romania',
        degree: 'Master',
        status: ApplicationStatus.underReview,
        rawStatus: 'waiting',
        appliedAt: DateTime(2027, 1, 16),
        documentCount: 2,
      ),
    ]);

    final webDeps = ScholarBirdDependencies(
      config: const AppConfig(target: AppPlatformTarget.web),
      authRepository: _StatefulAuth(),
      userRepository: usersRepo,
      scholarshipRepository: scholarshipsRepo,
      applicationRepository: appsRepo,
      subscriptionRepository: _NoopSub(),
      communityRepository: _NoopCommunity(),
      mentorRepository: _NoopMentors(),
      aiRepository: _NoopAi(),
      moderationRepository: _NoopMod(),
      knowledgeRepository: _NoopKnowledge(),
      functionsGateway: _NoopGateway(),
    );

    await tester.pumpWidget(
      _wrapWeb(webDeps, AdminConsoleView(onSignedOut: () {})),
    );
    await tester.pumpAndSettle();

    // Visit Scholarships first (reproduces navigation sequence that got stuck).
    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();
    expect(find.text('Scholarships Catalogue'), findsOneWidget);

    // Switch to Applications -> Scholarships Catalogue MUST be gone!
    await tester.tap(find.text('Applications').first);
    await tester.pumpAndSettle();
    expect(find.text('Scholarships Catalogue'), findsNothing);
    expect(find.text('Applications Pipeline'), findsOneWidget);
    expect(find.text('Ayesha Siddika'), findsOneWidget);
    expect(find.text('Tariqul Islam'), findsOneWidget);
    expect(find.text('1 Applied'), findsOneWidget);
    expect(find.text('1 Waiting'), findsOneWidget);
    expect(find.text('0 Approved'), findsOneWidget);
    expect(find.text('0 Rejected'), findsOneWidget);

    // Filter by Waiting -> only Tariqul remains visible.
    await tester.tap(find.text('Waiting (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Tariqul Islam'), findsOneWidget);
    expect(find.text('Ayesha Siddika'), findsNothing);

    // Approve Tariqul directly from the card.
    await tester.tap(find.text('Approved').first);
    await tester.pumpAndSettle();
    expect(appsRepo.statusUpdates.last['status'], 'accepted');
    expect(find.text('1 Approved'), findsOneWidget);

    // Switch to Users -> Scholarships Catalogue & Applications Pipeline MUST be gone!
    await tester.tap(find.text('Users').first);
    await tester.pumpAndSettle();
    expect(find.text('Scholarships Catalogue'), findsNothing);
    expect(find.text('Applications Pipeline'), findsNothing);
    expect(find.text('Users Directory'), findsOneWidget);

    // Left profile portraits + right basic details rendered cleanly.
    expect(find.byType(WebAdminPersonAvatar), findsNWidgets(2));
    expect(find.text('ayesha@nsu.edu'), findsOneWidget);
    expect(find.text('North South University'), findsOneWidget);
    expect(find.text('+8801711000001'), findsOneWidget);
    expect(find.text('BUET'), findsOneWidget);

    // Assert portrait sits left of details in card layout.
    final avatarRect = tester.getRect(find.byType(WebAdminPersonAvatar).first);
    final emailRect = tester.getRect(find.text('ayesha@nsu.edu'));
    expect(avatarRect.right, lessThan(emailRect.left));

    // Mobile Admin remains untouched (uses classic mobile/compact layout without Web cards).
    tester.view.physicalSize = const Size(390, 844);
    final mobileDeps = ScholarBirdDependencies(
      config: const AppConfig(target: AppPlatformTarget.mobile),
      authRepository: _StatefulAuth(),
      userRepository: usersRepo,
      scholarshipRepository: scholarshipsRepo,
      applicationRepository: appsRepo,
      subscriptionRepository: _NoopSub(),
      communityRepository: _NoopCommunity(),
      mentorRepository: _NoopMentors(),
      aiRepository: _NoopAi(),
      moderationRepository: _NoopMod(),
      knowledgeRepository: _NoopKnowledge(),
      functionsGateway: _NoopGateway(),
    );
    await tester.pumpWidget(
      ScholarBirdScope(
        dependencies: mobileDeps,
        child: MaterialApp(
          theme: ScholarBirdTheme.light(),
          home: AdminConsoleView(onSignedOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Users'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Users Directory'), findsNothing);
    expect(find.byType(WebAdminPersonAvatar), findsNothing);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Applications'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Applications Pipeline'), findsNothing);
  });

  testWidgets(
      'Web Moderator Panel renders Dashboard, Scholarships, Moderator Applications, Community, Reports, Profile, and enforces security boundaries & error states',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final modAppsRepo = _ModeratorAppsSpy([
      ScholarshipApplication(
        id: 'app_mod_1',
        userId: 'u_student_1',
        scholarshipId: 'sch_1',
        scholarshipTitle: 'DAAD Masters Fellowship',
        country: 'Germany',
        degree: 'Master',
        applicantName: 'Nadia Karim',
        applicantEmail: 'nadia@buet.ac.bd',
        status: ApplicationStatus.submitted,
        rawStatus: 'submitted',
        appliedAt: DateTime(2027, 2, 10),
        documentCount: 4,
      ),
    ]);
    final scholarshipsRepo = _MutableAdminScholarships(const <Scholarship>[
      Scholarship(
        id: 'sch_1',
        title: 'DAAD Masters Fellowship',
        country: 'Germany',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2027-05-01',
        description: 'Engineering award',
      ),
    ]);
    final modUserRepo = _ModScopedUserRepo(
      const UserProfile(
        uid: 'u_mod',
        name: 'Farhan Moderator',
        email: 'farhan.mod@scholarbird.app',
        country: 'Bangladesh',
        role: UserRole.moderator,
      ),
    );
    final modDeps = _buildDeps(
      auth: _StatefulAuth(
        initialUser: const AuthSessionUser(
          uid: 'u_mod',
          email: 'farhan.mod@scholarbird.app',
          displayName: 'Farhan Moderator',
          emailVerified: true,
        ),
      ),
      users: modUserRepo,
      scholarships: scholarshipsRepo,
      applications: modAppsRepo,
    );

    // 1. RoleAuthGate routes Moderator directly into Web Moderator Panel Dashboard.
    await tester.pumpWidget(
      _wrapWeb(
        modDeps,
        RoleAuthGate(
          studentHomeBuilder: (_) => const Text('Student Home'),
          onAuthenticated: (_, __) {},
          onSignedOut: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome back, Farhan Moderator'), findsOneWidget);
    expect(find.text('Pending Work Indicators'), findsOneWidget);
    expect(find.text('Quick Action Shortcuts'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Moderator Profile & Access Scope'),
      250,
      scrollable: find.descendant(
        of: find.byType(WebModeratorDashboardTab),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Moderator Profile & Access Scope'), findsOneWidget);
    expect(modUserRepo.watchAllUsersCalls, 0);

    // 2. Switch across all Web Moderator tabs safely.
    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();
    expect(find.text('Moderator · Scholarships Management'), findsOneWidget);
    expect(find.text('DAAD Masters Fellowship'), findsWidgets);

    await tester.tap(find.text('Applications').first);
    await tester.pumpAndSettle();
    expect(find.text('Applications Review Queue'), findsOneWidget);
    expect(find.text('Moderator Scope'), findsOneWidget);
    expect(find.text('Nadia Karim'), findsOneWidget);
    // Moderator must never read private user list or perform Admin final approval/rejection.
    expect(modUserRepo.watchAllUsersCalls, 0);
    expect(modAppsRepo.queueReadCalls, greaterThan(0));
    expect(find.widgetWithText(OutlinedButton, 'Approved'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Rejected'), findsNothing);

    await tester.tap(find.text('Waiting').first);
    await tester.pumpAndSettle();
    expect(modAppsRepo.reviewsSubmitted.length, 1);
    expect(modAppsRepo.reviewsSubmitted.first['status'], 'reviewing');
    expect(modAppsRepo.directStatusUpdates, 0);

    await tester.tap(find.text('Escalate to Admin').first);
    await tester.pumpAndSettle();
    expect(modAppsRepo.reviewsSubmitted.last['escalatedToAdmin'], isTrue);

    await tester.tap(find.text('Community Queue').first);
    await tester.pumpAndSettle();
    expect(find.text('Queue Clear'), findsOneWidget);

    await tester.tap(find.text('Content Reports').first);
    await tester.pumpAndSettle();
    expect(find.text('No Reports Pending'), findsOneWidget);

    await tester.tap(find.text('Profile').first);
    await tester.pumpAndSettle();
    expect(find.text('Authorization & Policy Scope'), findsOneWidget);
    expect(
      find.text('Restricted: Role Changes & Pro Billing'),
      findsOneWidget,
    );
    expect(find.text('Users Directory'), findsNothing);
    expect(find.text('Grant Pro Membership'), findsNothing);
    expect(find.text('Promote to Moderator'), findsNothing);
    expect(find.text('Suspend Account'), findsNothing);

    // 3. Unauthorized (student) account cannot access ModeratorWorkspaceView.
    final studentDeps = _buildDeps(
      auth: _StatefulAuth(
        initialUser: const AuthSessionUser(
          uid: 'u_student',
          email: 'student@scholarbird.app',
          displayName: 'Student User',
          emailVerified: true,
        ),
      ),
      users: _MutableUsers(
        const UserProfile(
          uid: 'u_student',
          name: 'Student User',
          email: 'student@scholarbird.app',
          role: UserRole.student,
        ),
      ),
    );
    await tester.pumpWidget(
      _wrapWeb(
        studentDeps,
        ModeratorWorkspaceView(onSignedOut: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Access Restricted'), findsOneWidget);
    expect(find.text('Moderator · Scholarships Management'), findsNothing);

    // 4. RoleAuthGate prevents student from reaching Moderator route & surfaces errors visibly.
    await tester.pumpWidget(
      _wrapWeb(
        studentDeps,
        RoleAuthGate(
          studentHomeBuilder: (_) => const Text('Student Portal'),
          onAuthenticated: (_, __) {},
          onSignedOut: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Student Portal'), findsOneWidget);
    expect(find.text('Welcome back, Farhan Moderator'), findsNothing);

    // 5. Permission / Firestore errors surface visible error UI instead of blank screen.
    final failingDeps = _buildDeps(
      auth: _StatefulAuth(
        initialUser: const AuthSessionUser(
          uid: 'u_mod',
          email: 'farhan.mod@scholarbird.app',
          displayName: 'Farhan Moderator',
          emailVerified: true,
        ),
      ),
      users: modUserRepo,
      scholarships: _ErrorScholarshipsRepo(),
      applications: _ErrorAppsRepo(),
      community: _ErrorCommunityRepo(),
      moderation: _ErrorModerationRepo(),
    );
    await tester.pumpWidget(
      _wrapWeb(
        failingDeps,
        ModeratorWorkspaceView(onSignedOut: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
          'Some Moderation Feeds Encountered Authorization / Load Errors'),
      findsOneWidget,
    );

    await tester.tap(find.text('Scholarships').first);
    await tester.pumpAndSettle();
    expect(find.text('Unable to Load Scholarships'), findsOneWidget);

    await tester.tap(find.text('Applications').first);
    await tester.pumpAndSettle();
    expect(find.text('Unable to Load Applications'), findsOneWidget);

    await tester.tap(find.text('Community Queue').first);
    await tester.pumpAndSettle();
    expect(find.text('Unable to Load Community Queue'), findsOneWidget);

    await tester.tap(find.text('Content Reports').first);
    await tester.pumpAndSettle();
    expect(find.text('Unable to Load Reports'), findsOneWidget);
  });

  testWidgets(
      'WebScholarshipEditorDialog Upload Card Pic auto-fills AI fields and attaches university webpage thumbnail',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _MutableAdminScholarships(const []);
    final fakeAi = _FakeMultimodalAi(
      '''
      {
        "title": "Swedish Institute Scholarships for Global Professionals",
        "university": "Uppsala University",
        "country": "Sweden",
        "degree": "Master",
        "field": "Sustainability, Data Science",
        "funding": "Fully Funded",
        "amount": "Full Tuition + SEK 12,000/mo",
        "deadline": "2026-02-26",
        "officialUrl": "https://si.se/en/apply/scholarships/swedish-institute/",
        "eligibility": ["Bachelors degree", "Work experience"],
        "benefits": ["Full tuition fee", "Monthly living allowance"],
        "documents": ["CV", "Motivation Letter"],
        "minCgpa": 3.25,
        "ieltsRequired": true,
        "researchRequired": false,
        "description": "Fully funded Master scholarship in Sweden."
      }
      ''',
    );
    final resolver = _FakeThumbnailResolver(
      'https://si.se/uploads/uppsala-campus-photo.jpg',
    );
    final deps = _buildDeps(
      scholarships: repo,
      ai: fakeAi,
      thumbnailResolver: resolver,
    );

    final tinyPng = Uint8List.fromList(<int>[
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
      0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4,
      0x89, 0x00, 0x00, 0x00, 0x0a, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
      0x42, 0x60, 0x82,
    ]);

    await tester.pumpWidget(
      ScholarshipMediaCaptureScope(
        captureFromCamera: (_) async => PickedScholarshipMedia(
          fileName: 'cam_flyer.png',
          bytes: tinyPng,
          mimeType: 'image/png',
        ),
        pickFromGallery: (_) async => PickedScholarshipMedia(
          fileName: 'si_flyer.png',
          bytes: tinyPng,
          mimeType: 'image/png',
        ),
        child: _wrapWeb(
          deps,
          Scaffold(
            body: Center(
              child: WebScholarshipEditorDialog(
                repo: repo,
                isModeratorMode: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tapping "Upload Card Pic" on blank dialog extracts fields via AI Vision
    // AND attaches the university thumbnail fetched from the extracted official link.
    await tester.tap(find.text('Upload Card Pic'));
    await tester.pumpAndSettle();

    expect(fakeAi.imageCallCount, equals(1));
    expect(resolver.calls.length, equals(1));
    expect(
      resolver.calls.first['officialUrl'],
      equals('https://si.se/en/apply/scholarships/swedish-institute/'),
    );
    expect(resolver.calls.first['university'], equals('Uppsala University'));

    expect(
      find.text('Swedish Institute Scholarships for Global Professionals'),
      findsOneWidget,
    );
    expect(find.text('Uppsala University'), findsOneWidget);
    expect(find.text('Sweden'), findsOneWidget);
    expect(
      find.text('https://si.se/uploads/uppsala-campus-photo.jpg'),
      findsOneWidget,
    );

    // Clicking "Save & Publish" persists extracted fields and webpage thumbnail.
    await tester.tap(find.text('Save & Publish'));
    await tester.pumpAndSettle();

    expect(repo.createdPayloads.length, equals(1));
    expect(
      repo.createdPayloads.first['title'],
      equals('Swedish Institute Scholarships for Global Professionals'),
    );
    expect(
      repo.createdPayloads.first['imageUrl'],
      equals('https://si.se/uploads/uppsala-campus-photo.jpg'),
    );
    expect(
      repo.createdPayloads.first['officialUrl'],
      equals('https://si.se/en/apply/scholarships/swedish-institute/'),
    );
  });

  testWidgets(
      'WebScholarshipEditorDialog Fetch Pic button resolves webpage thumbnail from typed Official Apply Link',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _MutableAdminScholarships(const []);
    final resolver = _FakeThumbnailResolver(
      'https://ox.ac.uk/sites/default/files/oxford-radcliffe-camera.jpg',
    );
    final deps = _buildDeps(
      scholarships: repo,
      thumbnailResolver: resolver,
    );

    await tester.pumpWidget(
      _wrapWeb(
        deps,
        Scaffold(
          body: Center(
            child: WebScholarshipEditorDialog(
              repo: repo,
              isModeratorMode: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Host University / Organization'),
      'University of Oxford',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Official Apply Link / Website URL'),
      'https://ox.ac.uk/clarendon',
    );
    await tester.tap(find.text('Fetch Pic'));
    await tester.pumpAndSettle();

    expect(resolver.calls.length, equals(1));
    expect(resolver.calls.first['officialUrl'], equals('https://ox.ac.uk/clarendon'));
    expect(
      find.text('https://ox.ac.uk/sites/default/files/oxford-radcliffe-camera.jpg'),
      findsOneWidget,
    );
  });

  test(
      'ScholarshipFilterService parses diverse deadlines and sorts by deadline, funding, country, university, featured, and newest',
      () {
    final ref = DateTime.utc(2026, 12, 10);
    expect(
      ScholarshipFilterService.parseDeadlineDate('2027-03-15',
          referenceDate: ref),
      DateTime.utc(2027, 3, 15),
    );
    expect(
      ScholarshipFilterService.parseDeadlineDate('May 15', referenceDate: ref),
      DateTime.utc(2027, 5, 15),
    );
    expect(
      ScholarshipFilterService.parseDeadlineDate('December 15',
          referenceDate: ref),
      DateTime.utc(2026, 12, 15),
    );
    expect(
      ScholarshipFilterService.parseDeadlineDate('Open / Varies',
          referenceDate: ref),
      isNull,
    );

    final items = <Scholarship>[
      Scholarship(
        id: 's_romania',
        title: 'Romanian Government Scholarship',
        university: 'Various Romanian Universities',
        country: 'Romania',
        degree: 'Master',
        funding: 'Funding Unspecified',
        deadline: '2027-04-30',
        description: 'Romania govt scholarship',
        createdAt: DateTime.utc(2026, 1, 10),
      ),
      Scholarship(
        id: 's_carrier',
        title: 'Willis H. Carrier Scholarship',
        university: 'ASHRAE',
        country: 'United States',
        degree: 'Bachelor',
        funding: '\$10,000',
        deadline: 'December 15',
        description: 'US engineering',
        featured: true,
        createdAt: DateTime.utc(2026, 5, 1),
      ),
      Scholarship(
        id: 's_tartu',
        title: 'University of Tartu Scholarship',
        university: 'University of Tartu',
        country: 'Estonia',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2027-03-15',
        description: 'Estonia scholarship',
        createdAt: DateTime.utc(2026, 3, 1),
      ),
      const Scholarship(
        id: 's_varies',
        title: 'Aardvark Rolling Fellowship',
        university: 'Boston College',
        country: 'United States',
        degree: 'PhD',
        funding: 'Partial Funding',
        deadline: 'Open / Varies',
        description: 'Rolling fellowship',
      ),
    ];

    final bySoonest = ScholarshipFilterService.sort(
      items,
      sortBy: ScholarshipSortOption.deadlineSoonest,
      referenceDate: ref,
    );
    expect(
      bySoonest.map((s) => s.id).toList(),
      equals(['s_carrier', 's_tartu', 's_romania', 's_varies']),
    );

    final byLatest = ScholarshipFilterService.sort(
      items,
      sortBy: ScholarshipSortOption.deadlineLatest,
      referenceDate: ref,
    );
    expect(
      byLatest.map((s) => s.id).toList(),
      equals(['s_romania', 's_tartu', 's_carrier', 's_varies']),
    );

    final byFunding = ScholarshipFilterService.sort(
      items,
      sortBy: ScholarshipSortOption.fundingPriority,
      referenceDate: ref,
    );
    expect(byFunding.first.id, equals('s_tartu'));
    expect(byFunding[1].id, equals('s_varies'));

    final byCountry = ScholarshipFilterService.sort(
      items,
      sortBy: ScholarshipSortOption.countryAsc,
    );
    expect(byCountry.first.id, equals('s_tartu'));
    expect(byCountry[1].id, equals('s_romania'));

    final byFeatured = ScholarshipFilterService.sort(
      items,
      sortBy: ScholarshipSortOption.featuredFirst,
      referenceDate: ref,
    );
    expect(byFeatured.first.id, equals('s_carrier'));

    final byNewest = ScholarshipFilterService.sort(
      items,
      sortBy: ScholarshipSortOption.newestFirst,
    );
    expect(byNewest.first.id, equals('s_carrier'));
  });

  testWidgets(
      'WebScholarshipsManagementTab Sort by dropdown reorders cards by deadline, funding, and country',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _MutableAdminScholarships(const <Scholarship>[
      Scholarship(
        id: '1',
        title: 'Beta Late Romania Grant',
        university: 'Bucharest Univ',
        country: 'Romania',
        degree: 'Master',
        funding: 'Funding Unspecified',
        deadline: '2027-04-30',
        description: 'Romania',
      ),
      Scholarship(
        id: '2',
        title: 'Alpha Earliest Tartu Grant',
        university: 'University of Tartu',
        country: 'Estonia',
        degree: 'Master',
        funding: 'Fully Funded',
        deadline: '2027-03-15',
        description: 'Tartu',
      ),
      Scholarship(
        id: '3',
        title: 'Gamma Varying Scholarship',
        university: 'Auckland Univ',
        country: 'Australia',
        degree: 'PhD',
        funding: 'Partial Funding',
        deadline: 'Varies',
        description: 'Australia',
      ),
    ]);

    final deps = _buildDeps(scholarships: repo);
    await tester.pumpWidget(
      _wrapWeb(
        deps,
        const Scaffold(
          body: WebScholarshipsManagementTab(isModeratorMode: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Sort by dropdown is visible in the toolbar.
    final sortFinder =
        find.byKey(const ValueKey('web_scholarships_sort_dropdown'));
    expect(sortFinder, findsOneWidget);

    // 1. Sort by Deadline (Soonest): Tartu (2027-03-15) appears before Romania (2027-04-30), and Varies last.
    await tester.tap(sortFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deadline (Soonest)').last);
    await tester.pumpAndSettle();

    final tartuY = tester.getTopLeft(find.text('Alpha Earliest Tartu Grant')).dy;
    final romaniaY = tester.getTopLeft(find.text('Beta Late Romania Grant')).dy;
    final variesY = tester.getTopLeft(find.text('Gamma Varying Scholarship')).dy;
    expect(tartuY, lessThan(romaniaY));
    expect(romaniaY, lessThan(variesY));

    // 2. Sort by Country (A–Z): Australia precedes Estonia and Romania.
    await tester.tap(sortFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Country (A–Z)').last);
    await tester.pumpAndSettle();

    final ausY = tester.getTopLeft(find.text('Gamma Varying Scholarship')).dy;
    final estY = tester.getTopLeft(find.text('Alpha Earliest Tartu Grant')).dy;
    final romY = tester.getTopLeft(find.text('Beta Late Romania Grant')).dy;
    expect(ausY, lessThan(estY));
    expect(estY, lessThan(romY));
  });
}

class _FakeThumbnailResolver implements ScholarshipThumbnailResolver {
  _FakeThumbnailResolver(this.imageUrl);
  final String imageUrl;
  final List<Map<String, String?>> calls = [];

  @override
  Future<ResolvedScholarshipThumbnail?> resolveThumbnail({
    String? officialUrl,
    String? university,
    String? country,
    String? title,
  }) async {
    calls.add({
      'officialUrl': officialUrl,
      'university': university,
      'country': country,
      'title': title,
    });
    return ResolvedScholarshipThumbnail(
      imageUrl: imageUrl,
      source: 'webpage',
      candidates: [imageUrl],
    );
  }
}

class _ModScopedUserRepo extends _MutableUsers {
  _ModScopedUserRepo(super.profile);
  int watchAllUsersCalls = 0;

  @override
  Stream<List<UserProfile>> watchAllUsers() {
    watchAllUsersCalls++;
    return super.watchAllUsers();
  }
}

class _ModeratorAppsSpy extends _MutableAdminApplications
    implements ModeratorApplicationReviewRepository {
  _ModeratorAppsSpy(super.initial);
  int queueReadCalls = 0;
  int directStatusUpdates = 0;
  final List<Map<String, Object?>> reviewsSubmitted = [];

  @override
  Stream<List<ScholarshipApplication>> watchModeratorReviewQueue() {
    queueReadCalls++;
    return watchAllApplications();
  }

  @override
  Future<void> updateStatus(String uid, String applicationId, String status,
      {String? adminNotes}) async {
    directStatusUpdates++;
    await super.updateStatus(uid, applicationId, status, adminNotes: adminNotes);
  }

  @override
  Future<bool> submitModeratorReview({
    required String applicationId,
    required String status,
    String? notes,
    String? moderationNote,
    bool escalatedToAdmin = false,
    String? escalationNote,
    String? applicantMessage,
  }) async {
    reviewsSubmitted.add({
      'applicationId': applicationId,
      'status': status,
      'moderationNote': moderationNote,
      'escalatedToAdmin': escalatedToAdmin,
      'escalationNote': escalationNote,
    });
    return true;
  }
}

class _ErrorScholarshipsRepo implements ScholarshipRepository {
  @override
  Future<void> deleteScholarship(String scholarshipId) async {}
  @override
  Future<Scholarship?> getById(String scholarshipId) async => null;
  @override
  Future<String> createScholarship(Map<String, dynamic> data) async => '';
  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {}
  @override
  Future<void> updateScholarship(
      String scholarshipId, Map<String, dynamic> data) async {}
  @override
  Stream<Set<String>> watchSavedIds(String uid) => Stream.value(const {});
  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) =>
      Stream<List<Scholarship>>.error('permission-denied');
}

class _ErrorAppsRepo implements ApplicationRepository {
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
      Stream<List<ScholarshipApplication>>.error('permission-denied');
  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) =>
      Stream.value(const []);
}

class _ErrorCommunityRepo extends _NoopCommunity {
  @override
  Stream<List<CommunityPost>> watchPendingPosts() =>
      Stream<List<CommunityPost>>.error('permission-denied');
}

class _ErrorModerationRepo extends _NoopMod {
  @override
  Stream<List<ContentReport>> watchReports() =>
      Stream<List<ContentReport>>.error('permission-denied');
}
