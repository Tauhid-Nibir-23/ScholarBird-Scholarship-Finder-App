import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

/// Mappers translating Firestore/REST maps cleanly into pure domain entities.
class FirestoreMappers {
  const FirestoreMappers._();

  static DateTime? parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is Timestamp) return raw.toDate();
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  static List<String> stringList(dynamic raw) {
    if (raw is Iterable) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const <String>[];
  }

  static double asDouble(dynamic raw, [double fallback = 0]) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw) ?? fallback;
    return fallback;
  }

  static int asInt(dynamic raw, [int fallback = 0]) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }

  static Scholarship scholarshipFromMap(String id, Map<String, dynamic> data) {
    final rawCgpa = data['minCgpa'] ?? data['minCGPA'];
    final rawBacklogs = data['maxBacklogs'];
    final resolvedBanner = _resolveScholarshipBannerUrl(data);
    return Scholarship(
      id: id,
      title: (data['title'] ?? '').toString(),
      university: (data['university'] ?? data['institution'] ?? '').toString(),
      country: (data['country'] ?? '').toString(),
      degree: (data['degree'] ?? data['level'] ?? '').toString(),
      funding: (data['funding'] ?? data['fundingType'] ?? '').toString(),
      deadline: (data['deadline'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      field: (data['field'] ?? data['subject'] ?? '').toString(),
      amount: (data['amount'] ?? '').toString(),
      minCgpa: rawCgpa == null ? null : asDouble(rawCgpa),
      maxBacklogs: rawBacklogs == null ? null : asInt(rawBacklogs),
      ieltsRequired: data['ieltsRequired'] == true,
      englishMediumAccepted: data['englishMediumAccepted'] == true,
      researchRequired: data['researchRequired'] == true,
      eligibility: stringList(data['eligibility']),
      benefits: stringList(data['benefits']),
      documents: stringList(data['documents']),
      imageUrl: resolvedBanner,
      officialUrl: (data['officialUrl'] ??
              data['link'] ??
              data['sourceUrl'] ??
              data['url'] ??
              '')
          .toString(),
      isHidden: data['isHidden'] == true,
      featured: data['isFeatured'] == true || data['featured'] == true,
      createdAt: parseDate(data['createdAt']),
    );
  }

  static String _resolveScholarshipBannerUrl(Map<String, dynamic> data) =>
      _resolveBucketPhotoUrl(
        data,
        keys: const <String>[
          'imageUrl',
          'image',
          'bannerUrl',
          'universityImage',
        ],
        bucket: SupabaseConfig.scholarshipBannersBucket,
      );

  static String _resolveBucketPhotoUrl(
    Map<String, dynamic> data, {
    required List<String> keys,
    required String bucket,
  }) {
    for (final key in keys) {
      final raw = data[key];
      if (raw == null) continue;
      final value = raw.toString().trim();
      if (value.isEmpty || value == 'null') continue;
      if (value.startsWith('http://') ||
          value.startsWith('https://') ||
          value.startsWith('data:')) {
        return value;
      }
      var path = value.replaceFirst(RegExp(r'^/+'), '');
      final bucketPrefix = '$bucket/';
      if (path.startsWith(bucketPrefix)) {
        path = path.substring(bucketPrefix.length);
      }
      if (path.isNotEmpty) {
        return '${SupabaseConfig.url}/storage/v1/object/public/$bucket/$path';
      }
    }
    return '';
  }

  static String _resolveProfilePhotoUrl(Map<String, dynamic> data) =>
      _resolveBucketPhotoUrl(
        data,
        keys: const <String>[
          'profileImage',
          'photoUrl',
          'photoURL',
          'profileImageUrl',
          'avatarUrl',
          'profilePhoto',
          'image',
        ],
        bucket: SupabaseConfig.profileImagesBucket,
      );

  /// Resolves a mentor portrait URL across legacy/new Firestore keys and
  /// Supabase `mentor-images` storage paths.
  static String resolveMentorPhotoUrl(Map<String, dynamic> data) =>
      _resolveBucketPhotoUrl(
        data,
        keys: const <String>[
          'profilePhoto',
          'photoUrl',
          'photoURL',
          'profileImage',
          'profileImageUrl',
          'avatarUrl',
          'image',
        ],
        bucket: SupabaseConfig.mentorImagesBucket,
      );

  static UserProfile userProfileFromMap(String uid, Map<String, dynamic> data) {
    return UserProfile(
      uid: uid,
      name: (data['name'] ?? data['displayName'] ?? '').toString(),
      email: (data['email'] ?? '').toString(),
      phone: (data['phone'] ?? '').toString(),
      country: (data['country'] ?? '').toString(),
      nationality: (data['nationality'] ?? '').toString(),
      dateOfBirth: (data['dateOfBirth'] ?? '').toString(),
      gender: (data['gender'] ?? '').toString(),
      degree: (data['degree'] ?? data['currentEducation'] ?? '').toString(),
      cgpa: asDouble(data['cgpa']),
      university: (data['university'] ?? '').toString(),
      graduationYear: (data['graduationYear'] ?? '').toString(),
      skills: stringList(data['skills']),
      preferredStudyCountries: stringList(data['preferredStudyCountries']),
      academicBackground: (data['academicBackground'] ?? '').toString(),
      role: UserRole.fromString(
        data['role']?.toString(),
        isAdminFlag: data['isAdmin'] == true,
      ),
      photoUrl: _resolveProfilePhotoUrl(data),
      subscriptionStatus:
          (data['subscriptionStatus'] ?? 'free').toString().trim(),
      subscriptionExpiry: parseDate(data['subscriptionExpiry']),
      freeApplicationsLeft: asInt(data['freeApplicationsLeft'], 3),
      isBanned: data['isBanned'] == true,
      suspended: data['suspended'] == true,
    );
  }

  static SubscriptionInfo subscriptionFromMap(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) {
      return const SubscriptionInfo(status: 'free');
    }
    return SubscriptionInfo(
      status: (data['subscriptionStatus'] ?? 'free').toString().trim(),
      plan: data['subscriptionPlan']?.toString(),
      start: parseDate(data['subscriptionStart']),
      expiry: parseDate(data['subscriptionExpiry']),
      gateway: data['paymentGateway']?.toString(),
      transactionId: data['lastTransactionId']?.toString(),
    );
  }

  static ScholarshipApplication applicationFromMap(
    String id,
    Map<String, dynamic> data,
  ) {
    final rawChecklist = data['checklist'];
    final checklist = <String, bool>{};
    if (rawChecklist is Map) {
      rawChecklist.forEach((k, v) {
        checklist[k.toString()] = v == true;
      });
    }
    final rawProfileSnap = data['profileSnapshot'];
    final profileSnap = rawProfileSnap is Map
        ? rawProfileSnap.map((k, v) => MapEntry(k.toString(), v))
        : const <String, dynamic>{};
    final rawDocsSnap = data['documentsSnapshot'];
    final docsSnapCount = rawDocsSnap is Map ? rawDocsSnap.length : 0;
    final rawStatus = (data['status'] ?? 'pending').toString();
    final applicantName = (data['applicantName'] ??
            data['userName'] ??
            profileSnap['name'] ??
            profileSnap['displayName'] ??
            '')
        .toString()
        .trim();
    final applicantEmail = (data['applicantEmail'] ??
            data['userEmail'] ??
            profileSnap['email'] ??
            '')
        .toString()
        .trim();
    final directApplicantPhoto = _resolveProfilePhotoUrl(<String, dynamic>{
      'photoUrl': data['applicantPhotoUrl'] ?? data['userPhotoUrl'] ?? '',
      'profileImage': data['applicantProfileImage'] ?? '',
    });
    final applicantPhotoUrl = directApplicantPhoto.isNotEmpty
        ? directApplicantPhoto
        : _resolveProfilePhotoUrl(profileSnap);
    return ScholarshipApplication(
      id: id,
      userId: (data['userId'] ?? '').toString(),
      scholarshipId: (data['scholarshipId'] ?? '').toString(),
      scholarshipTitle:
          (data['scholarshipTitle'] ?? data['title'] ?? '').toString(),
      country: (data['country'] ?? '').toString(),
      degree: (data['degree'] ?? '').toString(),
      university: (data['university'] ?? data['institution'] ?? '').toString(),
      imageUrl: _resolveScholarshipBannerUrl(data),
      applicantName: applicantName,
      applicantEmail: applicantEmail,
      applicantPhotoUrl: applicantPhotoUrl,
      status: ApplicationStatus.fromRaw(rawStatus),
      rawStatus: rawStatus,
      appliedAt: parseDate(ApplicationStatus.pickAppliedTimestamp(data)),
      currentStep: asInt(data['currentStep']),
      checklist: checklist,
      adminNotes: (data['adminNotes'] ?? data['notes'] ?? '').toString(),
      moderationNote: (data['moderationNote'] ?? '').toString(),
      escalatedToAdmin: data['escalatedToAdmin'] == true,
      documentCount: asInt(data['documentCount'], docsSnapCount),
    );
  }

  static ContentReport contentReportFromMap(
    String id,
    Map<String, dynamic> data,
  ) {
    return ContentReport(
      id: id,
      reporterId: (data['reporterId'] ?? '').toString(),
      contentType: ReportContentType.fromId(data['contentType']?.toString()),
      contentId: data['contentId']?.toString(),
      reason: ReportReason.fromId(data['reason']?.toString()),
      description: (data['description'] ?? '').toString(),
      createdAt: parseDate(data['createdAt']),
      status: ReportStatus.fromId(data['status']?.toString()),
      priority: ReportPriority.fromId(data['priority']?.toString()),
      assignedTo: data['assignedTo']?.toString(),
      moderatorNotes: (data['moderatorNotes'] ?? '').toString(),
      resolution: data['resolution'] == null
          ? null
          : ReportResolution.fromId(data['resolution']?.toString()),
      resolvedAt: parseDate(data['resolvedAt']),
      resolvedBy: data['resolvedBy']?.toString(),
      referredToAdmin: data['referredToAdmin'] == true,
      referredAt: parseDate(data['referredAt']),
      updatedAt: parseDate(data['updatedAt']),
    );
  }
}
