/// Thin wrapper around the moderator / admin Cloud Functions defined in
/// `functions/index.js`. Centralizes the [FirebaseFunctions] instance, region
/// and call signatures so the moderator management surface and admin app
/// don't each reinvent the same plumbing.
///
/// All calls are `HttpsCallable` invocations through Firebase Auth — the
/// Cloud Function side enforces the moderator / admin role gate via custom
/// claims and `users/{uid}.role` fallback. Suspended moderators are denied
/// automatically by the server.
library;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

class AdminCloudFunctions {
  AdminCloudFunctions._();

  static final AdminCloudFunctions instance = AdminCloudFunctions._();

  /// Cloud Functions deploy region. Matches the default `firebase-functions`
  /// v2 deploy target.
  static const String _region = 'us-central1';

  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: _region);

  /// Calls a Cloud Function by [name] with optional [parameters]. Returns the
  /// raw decoded payload (typically `{ ok: true, ... }`) or rethrows a
  /// `FirebaseFunctionsException` when the server rejects the call.
  Future<Map<String, dynamic>> call(
    String name, {
    Map<String, dynamic>? parameters,
  }) async {
    final callable = _functions.httpsCallable(name);
    try {
      final response = await callable.call<Map<String, dynamic>>(
        parameters ?? const <String, dynamic>{},
      );
      final data = response.data;
      return data;
    } on FirebaseFunctionsException catch (error) {
      if (kDebugMode) {
        debugPrint(
          '[AdminCloudFunctions] $name failed: '
          '${error.code} ${error.message}',
        );
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Application verification
  // ---------------------------------------------------------------------------

  Future<bool> verifyApplication({
    required String applicationId,
    required String status,
    String? notes,
    String? applicantMessage,
    String? scholarshipTitle,
    String? moderationNote,
    Map<String, Map<String, String>>? moderatorDocs,
    bool? escalatedToAdmin,
    String? escalationNote,
  }) async {
    final result = await call('verifyApplication', parameters: {
      'applicationId': applicationId,
      'status': status,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      if (applicantMessage != null && applicantMessage.isNotEmpty)
        'applicantMessage': applicantMessage,
      if (scholarshipTitle != null && scholarshipTitle.isNotEmpty)
        'scholarshipTitle': scholarshipTitle,
      if (moderationNote != null && moderationNote.isNotEmpty)
        'moderationNote': moderationNote,
      if (moderatorDocs != null && moderatorDocs.isNotEmpty)
        'moderatorDocs': moderatorDocs,
      if (escalatedToAdmin == true) 'escalatedToAdmin': true,
      if (escalationNote != null && escalationNote.isNotEmpty)
        'escalationNote': escalationNote,
    });
    return result['ok'] == true;
  }

  Future<bool> verifyDocument({
    required String userId,
    required String documentId,
    required String status,
    String? note,
  }) async {
    final result = await call('verifyDocument', parameters: {
      'userId': userId,
      'documentId': documentId,
      'status': status,
      if (note != null && note.isNotEmpty) 'note': note,
    });
    return result['ok'] == true;
  }

  Future<bool> setUserRole({
    required String userId,
    required String targetRole,
    String? reason,
  }) async {
    final result = await call('setUserRole', parameters: {
      'userId': userId,
      'targetRole': targetRole,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
    return result['ok'] == true;
  }

  Future<bool> suspendUser({
    required String userId,
    String? reason,
  }) async {
    final result = await call('suspendUser', parameters: {
      'userId': userId,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
    return result['ok'] == true;
  }

  Future<bool> reinstateUser({required String userId}) async {
    final result = await call('reinstateUser', parameters: {
      'userId': userId,
    });
    return result['ok'] == true;
  }

  /// Mints a short-lived signed download URL for viewing an applicant's private
  /// document in Supabase Storage.
  Future<String?> getDocumentSignedDownloadUrl({
    required String ownerUid,
    required String documentType,
  }) async {
    final result = await call('getDocumentSignedDownloadUrl', parameters: {
      'ownerUid': ownerUid,
      'documentType': documentType,
    });
    final signed = result['signedUrl']?.toString().trim();
    return (signed == null || signed.isEmpty) ? null : signed;
  }

  // ---------------------------------------------------------------------------
  // Admin snapshot helper
  // ---------------------------------------------------------------------------

  /// Fetches a deduplicated snapshot of every scholarship application in
  /// the system. Bypasses Firestore rule limitations (collectionGroup +
  /// recursive `get()` and `/users` LIST + recursive `get()`) by running
  /// the read on the Admin SDK inside a Cloud Function. Returns the raw
  /// `{ id, data, source, ownerUid }` entries from `adminListApplications`
  /// so the caller can map them into `QueryDocumentSnapshot`s.
  Future<List<Map<String, dynamic>>> listAllApplications() async {
    final result = await call('adminListApplications');
    final raw = result['applications'];
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Moderator-initiated application submission (apply on behalf of applicant)
  // ---------------------------------------------------------------------------

  /// Calls the `moderatorApplyForApplicant` Cloud Function so a moderator or
  /// admin can submit a scholarship application on behalf of a user. The
  /// privileged write happens under the Admin SDK; the moderator just needs
  /// to provide the applicant's uid and the scholarship id.
  ///
  /// Returns the `{ applicationId, created, submittedByModerator }` payload
  /// from the Cloud Function. When `created` is `false` an application with
  /// that id already existed and the caller should not re-attempt.
  Future<Map<String, dynamic>> moderatorApplyForApplicant({
    required String applicantUid,
    required String scholarshipId,
  }) async {
    final result = await call('moderatorApplyForApplicant', parameters: {
      'applicantUid': applicantUid,
      'scholarshipId': scholarshipId,
    });
    return result;
  }
}
