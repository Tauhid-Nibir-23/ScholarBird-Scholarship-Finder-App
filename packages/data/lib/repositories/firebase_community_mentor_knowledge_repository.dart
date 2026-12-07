import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../data/bundled_faculty_references.dart';
import '../mappers/firestore_mappers.dart';

class FirebaseCommunityRepository implements CommunityRepository {
  FirebaseCommunityRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<CommunityPost>> watchApprovedPosts({String? channelId}) {
    return _db
        .collection(kCollectionCommunityPosts)
        .where('status', isEqualTo: 'approved')
        .limit(60)
        .snapshots()
        .map((snap) {
      final items = snap.docs
          .map((d) => _postFromMap(d.id, d.data()))
          .where((p) =>
              !p.isHidden &&
              (channelId == null ||
                  channelId == 'all' ||
                  p.channelId == channelId))
          .toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(1970))
            .compareTo(a.createdAt ?? DateTime(1970)));
      return items;
    });
  }

  @override
  Stream<List<CommunityPost>> watchPendingPosts() {
    return _db
        .collection(kCollectionCommunityPosts)
        .where('status', isEqualTo: 'pending')
        .limit(100)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => _postFromMap(d.id, d.data())).toList()
              ..sort((a, b) => (b.createdAt ?? DateTime(1970))
                  .compareTo(a.createdAt ?? DateTime(1970))));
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
    final isStaff = authorRole == 'admin' || authorRole == 'moderator';
    final doc = await _db.collection(kCollectionCommunityPosts).add({
      'createdBy': authorId,
      'authorId': authorId,
      'authorName': authorName,
      'authorRole': authorRole,
      'title': title.trim(),
      'content': body.trim(),
      'body': body.trim(),
      'channelId': channelId,
      'channelName': channelId,
      'status': isStaff ? 'approved' : 'pending',
      'likes': 0,
      'comments': 0,
      'likedBy': <String>[],
      'isHidden': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  @override
  Future<void> updatePost(
    String postId, {
    required String title,
    required String body,
  }) async {
    await _db.collection(kCollectionCommunityPosts).doc(postId).update({
      'title': title.trim(),
      'content': body.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deletePost(String postId) async {
    await _db.collection(kCollectionCommunityPosts).doc(postId).delete();
  }

  @override
  Future<void> toggleLike(String postId, String uid) async {
    final ref = _db.collection(kCollectionCommunityPosts).doc(postId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data() ?? const <String, dynamic>{};
      final likedBy = List<String>.from(
        (data['likedBy'] as List?)?.map((e) => e.toString()) ?? const [],
      );
      if (likedBy.contains(uid)) {
        likedBy.remove(uid);
      } else {
        likedBy.add(uid);
      }
      tx.update(ref, {'likedBy': likedBy, 'likes': likedBy.length});
    });
  }

  @override
  Stream<List<CommunityComment>> watchComments(String postId) {
    return _db
        .collection(kCollectionCommunityPosts)
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: false)
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return CommunityComment(
                id: d.id,
                postId: postId,
                authorId:
                    (data['createdBy'] ?? data['authorId'] ?? '').toString(),
                authorName: (data['authorName'] ?? 'Student').toString(),
                body: (data['content'] ?? data['body'] ?? data['text'] ?? '')
                    .toString(),
                createdAt: FirestoreMappers.parseDate(data['createdAt']),
              );
            }).toList());
  }

  @override
  Future<void> addComment({
    required String postId,
    required String authorId,
    required String authorName,
    required String body,
    String authorRole = 'student',
  }) async {
    final postRef = _db.collection(kCollectionCommunityPosts).doc(postId);
    await postRef.collection('comments').add({
      'createdBy': authorId,
      'authorName': authorName,
      'authorRole': authorRole,
      'content': body.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    await postRef.update({'comments': FieldValue.increment(1)});
  }

  @override
  Future<void> moderatePost(
    String postId, {
    required bool approve,
    String? rejectionReason,
  }) async {
    await _db.collection(kCollectionCommunityPosts).doc(postId).update({
      'status': approve ? 'approved' : 'rejected',
      if (!approve && rejectionReason != null)
        'rejectionReason': rejectionReason,
      'moderatedAt': FieldValue.serverTimestamp(),
    });
  }

  CommunityPost _postFromMap(String id, Map<String, dynamic> data) {
    return CommunityPost(
      id: id,
      authorId: (data['createdBy'] ?? data['authorId'] ?? '').toString(),
      authorName: (data['authorName'] ?? 'ScholarBird Member').toString(),
      title: (data['title'] ?? '').toString(),
      body: (data['content'] ?? data['body'] ?? '').toString(),
      channelId: (data['channelId'] ?? 'general').toString(),
      channelName: (data['channelName'] ?? 'General').toString(),
      status: CommunityPostStatus.fromString(data['status']?.toString()),
      authorPhotoUrl: (data['authorPhotoUrl'] ?? '').toString(),
      likesCount: FirestoreMappers.asInt(data['likes'] ?? data['likesCount']),
      commentsCount:
          FirestoreMappers.asInt(data['comments'] ?? data['commentsCount']),
      likedBy: FirestoreMappers.stringList(data['likedBy']),
      isHidden: data['isHidden'] == true,
      rejectionReason: (data['rejectionReason'] ?? '').toString(),
      createdAt: FirestoreMappers.parseDate(data['createdAt']),
    );
  }
}

class FirebaseMentorRepository
    implements MentorRepository, AdminMentorCrudRepository {
  FirebaseMentorRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<MentorProfile>> watchMentors({bool includeDisabled = false}) {
    return _db
        .collection(kCollectionMentorsMarketplace)
        .limit(100)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((d) => _profileFromMap(d.id, d.data()))
          .where((m) => includeDisabled || !m.disabled)
          .toList();
    });
  }

  @override
  Future<List<MentorPackage>> fetchPackages(String mentorId) async {
    final snap = await _db
        .collection(kCollectionMentorPackages)
        .where('mentorId', isEqualTo: mentorId)
        .get();
    return snap.docs.map((d) {
      final data = d.data();
      return MentorPackage(
        id: d.id,
        mentorId: (data['mentorId'] ?? mentorId).toString(),
        name: (data['name'] ?? '').toString(),
        description: (data['description'] ?? '').toString(),
        price: FirestoreMappers.asDouble(data['price']),
        durationMinutes: FirestoreMappers.asInt(data['durationMinutes']),
        currency: (data['currency'] ?? 'USD').toString(),
        highlight: data['highlight'] == true,
      );
    }).toList();
  }

  @override
  Stream<List<MentorBooking>> watchUserBookings(String uid) {
    return _db
        .collection(kCollectionMentorBookings)
        .where('userId', isEqualTo: uid)
        .limit(60)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return MentorBooking(
                id: d.id,
                mentorId: (data['mentorId'] ?? '').toString(),
                userId: (data['userId'] ?? uid).toString(),
                packageId: (data['packageId'] ?? '').toString(),
                packageName: (data['packageName'] ?? '').toString(),
                price: FirestoreMappers.asDouble(data['price']),
                currency: (data['currency'] ?? 'USD').toString(),
                status:
                    MentorBookingStatus.fromString(data['status']?.toString()),
                createdAt: FirestoreMappers.parseDate(data['createdAt']) ??
                    DateTime.now(),
                scheduledFor: FirestoreMappers.parseDate(data['scheduledFor']),
                notes: (data['notes'] ?? '').toString(),
                mentorName: (data['mentorName'] ?? '').toString(),
                userName: (data['userName'] ?? '').toString(),
                durationMinutes:
                    FirestoreMappers.asInt(data['durationMinutes']),
                commissionRate: FirestoreMappers.asDouble(
                  data['commissionRate'],
                  MentorCommissionCalculator.defaultCommissionRate,
                ),
                platformFee: FirestoreMappers.asDouble(data['platformFee']),
                mentorPayout: FirestoreMappers.asDouble(data['mentorPayout']),
              );
            }).toList());
  }

  @override
  Future<String> createBooking(MentorBooking booking) async {
    final breakdown = MentorCommissionCalculator.calculate(
      grossAmount: booking.price,
      commissionRate: booking.commissionRate,
    );
    final ref = await _db.collection(kCollectionMentorBookings).add({
      'mentorId': booking.mentorId,
      'userId': booking.userId,
      'packageId': booking.packageId,
      'packageName': booking.packageName,
      'price': booking.price,
      'currency': booking.currency,
      'status': booking.status.value,
      'mentorName': booking.mentorName,
      'userName': booking.userName,
      'durationMinutes': booking.durationMinutes,
      'commissionRate': breakdown.commissionRate,
      'platformFee': breakdown.platformFee,
      'mentorPayout': breakdown.mentorPayout,
      'notes': booking.notes,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> updateBookingStatus(
    String bookingId,
    MentorBookingStatus status,
  ) async {
    await _db.collection(kCollectionMentorBookings).doc(bookingId).update({
      'status': status.value,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<MentorReview>> watchReviews(String mentorId) {
    return _db
        .collection(kCollectionMentorReviews)
        .where('mentorId', isEqualTo: mentorId)
        .limit(60)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return MentorReview(
                id: d.id,
                mentorId: (data['mentorId'] ?? mentorId).toString(),
                userId: (data['userId'] ?? '').toString(),
                userName: (data['userName'] ?? 'Student').toString(),
                rating: FirestoreMappers.asDouble(data['rating']),
                review: (data['review'] ?? '').toString(),
                date:
                    FirestoreMappers.parseDate(data['date']) ?? DateTime.now(),
                bookingId: (data['bookingId'] ?? '').toString(),
                country: (data['country'] ?? '').toString(),
              );
            }).toList());
  }

  @override
  Future<List<Mentor>> fetchFacultyReferences() async {
    final byId = <String, Mentor>{};
    final hiddenIds = <String>{};
    try {
      final snap = await _db.collection(kCollectionReferencePoints).get();
      for (final d in snap.docs) {
        final data = d.data();
        if (data['isHidden'] == true || data['disabled'] == true) {
          hiddenIds.add(d.id);
          continue;
        }
        final resolvedPhoto = FirestoreMappers.resolveMentorPhotoUrl(data);
        byId[d.id] = Mentor(
          id: d.id,
          name: (data['name'] ?? '').toString(),
          designation: (data['designation'] ?? '').toString(),
          department:
              MentorDepartment.fromString(data['department']?.toString()),
          university: (data['university'] ?? '').toString(),
          researchInterests:
              FirestoreMappers.stringList(data['researchInterests']),
          bio: (data['bio'] ?? '').toString(),
          email: (data['email'] ?? '').toString(),
          photoUrl: resolvedPhoto.isEmpty ? null : resolvedPhoto,
          phone: data['phone']?.toString(),
          officeRoom: data['officeRoom']?.toString(),
          availableDays: FirestoreMappers.stringList(data['availableDays']),
          availableTime: data['availableTime']?.toString(),
        );
      }
    } catch (_) {
      // Fall back to bundled reference contacts when offline or unseeded.
    }
    final merged = <Mentor>[
      for (final m in kBundledFacultyReferences)
        if (!byId.containsKey(m.id) && !hiddenIds.contains(m.id)) m,
      ...byId.values,
    ];
    merged.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return merged;
  }

  MentorProfile _profileFromMap(String id, Map<String, dynamic> map) {
    final resolvedPhoto = FirestoreMappers.resolveMentorPhotoUrl(map);
    final rawTestimonials = map['testimonials'];
    final testimonials = <MentorTestimonial>[];
    if (rawTestimonials is List) {
      for (final item in rawTestimonials) {
        if (item is Map) {
          testimonials.add(
            MentorTestimonial(
              authorName: (item['authorName'] ?? item['author'] ?? '').toString(),
              comment: (item['comment'] ?? item['quote'] ?? '').toString(),
              rating: FirestoreMappers.asDouble(item['rating'], 5),
              dateLabel: (item['dateLabel'] ?? item['country'] ?? '').toString(),
            ),
          );
        }
      }
    }
    return MentorProfile(
      id: id,
      name: (map['name'] ?? '').toString(),
      profilePhoto: resolvedPhoto.isEmpty ? null : resolvedPhoto,
      designation: (map['designation'] ?? '').toString(),
      university: (map['university'] ?? '').toString(),
      country: (map['country'] ?? '').toString(),
      education: FirestoreMappers.stringList(map['education']),
      expertise: FirestoreMappers.stringList(map['expertise']),
      yearsExperience: FirestoreMappers.asInt(map['yearsExperience']),
      languages: FirestoreMappers.stringList(map['languages']),
      bio: (map['bio'] ?? '').toString(),
      whatsapp: (map['whatsapp'] ?? '').toString(),
      email: (map['email'] ?? '').toString(),
      hourlyPrice: FirestoreMappers.asDouble(map['hourlyPrice']),
      packagePrice: FirestoreMappers.asDouble(map['packagePrice']),
      currency: (map['currency'] ?? 'USD').toString(),
      rating: FirestoreMappers.asDouble(map['rating']),
      totalReviews: FirestoreMappers.asInt(map['totalReviews']),
      successRate: FirestoreMappers.asInt(map['successRate']),
      studentsHelped: FirestoreMappers.asInt(map['studentsHelped']),
      responseTime: (map['responseTime'] ?? '').toString(),
      availability: (map['availability'] ?? '').toString(),
      featured: map['featured'] == true,
      verified: map['verified'] == true,
      premiumOnly: map['premiumOnly'] == true,
      testimonials: testimonials,
      disabled: map['disabled'] == true,
    );
  }

  @override
  Future<String> createMentor(Map<String, dynamic> data) async {
    final payload = <String, dynamic>{
      ...data,
      'isHidden': data['isHidden'] ?? false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final ref =
        await _db.collection(kCollectionMentorsMarketplace).add(payload);
    return ref.id;
  }

  @override
  Future<void> updateMentor(String mentorId, Map<String, dynamic> data) async {
    await _db.collection(kCollectionMentorsMarketplace).doc(mentorId).update({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteMentor(String mentorId) async {
    await _db.collection(kCollectionMentorsMarketplace).doc(mentorId).delete();
  }
}

class FirebaseModerationRepository implements ModerationRepository {
  FirebaseModerationRepository({
    required FunctionsGateway functionsGateway,
    FirebaseFirestore? firestore,
  })  : _functionsGateway = functionsGateway,
        _firestore = firestore;

  final FunctionsGateway _functionsGateway;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<ContentReport>> watchReports() {
    return _db.collection(kCollectionContentReports).limit(100).snapshots().map(
        (snap) => snap.docs
            .map((d) => FirestoreMappers.contentReportFromMap(d.id, d.data()))
            .toList());
  }

  @override
  Future<String> submitReport({
    required ReportContentType contentType,
    String? contentId,
    required ReportReason reason,
    required String description,
  }) async {
    final res = await _functionsGateway.call(
      'submitContentReport',
      parameters: {
        'contentType': contentType.id,
        if (contentId != null && contentId.isNotEmpty) 'contentId': contentId,
        'reason': reason.id,
        'description': description.trim(),
      },
    );
    return (res['reportId'] ?? '').toString();
  }

  @override
  Future<void> applyModerationAction({
    required ContentReport report,
    required ModerationAction action,
  }) async {
    ModerationActionRunner.validate(report: report, action: action);
    await _functionsGateway.call(
      'moderationApplyAction',
      parameters: {
        'reportId': report.id,
        'targetStatus': action.targetStatus.id,
        if (action.resolution != null) 'resolution': action.resolution!.id,
        if (action.priority != null) 'priority': action.priority!.id,
        if (action.notes != null) 'notes': action.notes,
        'assignToSelf': action.assignToSelf,
      },
    );
  }
}

class FirebaseKnowledgeRepository
    implements KnowledgeRepository, AdminKnowledgeCrudRepository {
  FirebaseKnowledgeRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<JourneyPost>> watchJourneyPosts({bool publishedOnly = true}) {
    final Query<Map<String, dynamic>> query = (publishedOnly
            ? _db
                .collection(kCollectionJourneyPosts)
                .where('is_published', isEqualTo: true)
            : _db.collection(kCollectionJourneyPosts))
        .limit(100);
    return query.snapshots().map((snap) {
      return snap.docs.map((d) {
        final data = d.data();
        return JourneyPost(
          id: d.id,
          title: (data['title'] ?? '').toString(),
          subtitle: (data['subtitle'] ?? '').toString(),
          content: (data['content'] ?? '').toString(),
          category: (data['category'] ?? 'General').toString(),
          readTime: (data['readTime'] ?? '3 min read').toString(),
          author: (data['author'] ?? 'ScholarBird Team').toString(),
          authorRole: (data['authorRole'] ?? '').toString(),
          coverImageUrl: (data['coverImageUrl'] ?? '').toString(),
          tags: FirestoreMappers.stringList(data['tags']),
          published: data['is_published'] == true || data['published'] == true,
          featured: data['featured'] == true,
          createdAt: FirestoreMappers.parseDate(data['createdAt']),
        );
      }).toList();
    });
  }

  @override
  Stream<List<ReferenceResource>> watchReferenceResources({
    bool publishedOnly = true,
  }) {
    final Query<Map<String, dynamic>> query = (publishedOnly
            ? _db
                .collection(kCollectionReferenceResources)
                .where('isPublished', isEqualTo: true)
            : _db.collection(kCollectionReferenceResources))
        .limit(100);
    return query.snapshots().map((snap) {
      return snap.docs.map((d) {
        final data = d.data();
        return ReferenceResource(
          id: d.id,
          title: (data['title'] ?? '').toString(),
          description: (data['description'] ?? '').toString(),
          category: (data['category'] ?? 'Guide').toString(),
          fileName: (data['fileName'] ?? '').toString(),
          downloadUrl: (data['downloadUrl'] ?? '').toString(),
          fileSizeBytes: FirestoreMappers.asInt(data['fileSizeBytes']),
          mimeType: (data['mimeType'] ?? 'application/pdf').toString(),
          country: (data['country'] ?? '').toString(),
          degree: (data['degree'] ?? '').toString(),
          featured: data['featured'] == true,
          published: data['isPublished'] == true || data['published'] != false,
          createdAt: FirestoreMappers.parseDate(data['createdAt']),
        );
      }).toList();
    });
  }

  @override
  Stream<List<ReferenceContact>> watchAcademicReferences(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('references')
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return ReferenceContact(
                id: d.id,
                fullName: (data['fullName'] ?? '').toString(),
                designation: (data['designation'] ?? '').toString(),
                department: (data['department'] ?? '').toString(),
                university: (data['university'] ?? '').toString(),
                email: (data['email'] ?? '').toString(),
                phone: (data['phone'] ?? '').toString(),
                relationship: RelationshipType.tryFromId(
                    data['relationship']?.toString()),
                customRelationship: data['customRelationship']?.toString(),
              );
            }).toList());
  }

  @override
  Future<String> createReferenceResource(Map<String, dynamic> data) async {
    final ref = await _db.collection(kCollectionReferenceResources).add({
      ...data,
      'downloadCount': data['downloadCount'] ?? 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> updateReferenceResource(
    String resourceId,
    Map<String, dynamic> data,
  ) async {
    await _db.collection(kCollectionReferenceResources).doc(resourceId).update({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteReferenceResource(String resourceId) async {
    await _db
        .collection(kCollectionReferenceResources)
        .doc(resourceId)
        .delete();
  }

  @override
  Future<String> createJourneyPost(Map<String, dynamic> data) async {
    final ref = await _db.collection(kCollectionJourneyPosts).add({
      ...data,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> updateJourneyPost(
    String postId,
    Map<String, dynamic> data,
  ) async {
    await _db.collection(kCollectionJourneyPosts).doc(postId).update({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteJourneyPost(String postId) async {
    await _db.collection(kCollectionJourneyPosts).doc(postId).delete();
  }
}

/// Streams read-only Cloud Functions audit entries from `activity_logs`.
class FirebaseAdminActivityLogRepository implements AdminActivityLogRepository {
  FirebaseAdminActivityLogRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<AdminActivityLogEntry>> watchActivityLogs({int limit = 100}) {
    return _db
        .collection(kCollectionActivityLogs)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final entries = snap.docs.map((doc) {
        final data = doc.data();
        return AdminActivityLogEntry(
          id: doc.id,
          action: (data['action'] ?? 'Unknown action').toString(),
          actor: (data['actor'] ??
                  data['adminEmail'] ??
                  data['actorUid'] ??
                  'System')
              .toString(),
          target: (data['targetId'] ?? data['target'] ?? '').toString(),
          details: (data['details'] ?? data['reason'] ?? '').toString(),
          createdAt: FirestoreMappers.parseDate(data['createdAt']),
        );
      }).toList()
        ..sort((a, b) {
          final da = a.createdAt;
          final db = b.createdAt;
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
      return entries;
    });
  }
}
