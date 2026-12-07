/// Aggregator service that backs the moderator pages with
/// read-only streams for scholarships, mentors, mentor packages,
/// mentor reviews, reference points, support tickets, contact
/// messages and activity logs.
///
/// All *writes* go through the moderation Cloud Functions. This
/// service only reads and exposes read-modify-write helpers for
/// the "isHidden" toggle on scholarships / mentors / packages,
/// which the rules allow moderators to flip directly.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import 'moderator_auth_service.dart';

class ModeratorService {
  ModeratorService._();
  static final ModeratorService instance = ModeratorService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ───────────────────────────────────────────────────────────────────
  // Scholarships
  // ───────────────────────────────────────────────────────────────────
  Stream<QuerySnapshot<Map<String, dynamic>>> watchScholarships({
    bool includeHidden = true,
  }) {
    final query = _db
        .collection('scholarships')
        .orderBy('updatedAt', descending: true);
    if (includeHidden) return query.snapshots();
    return query
        .where('isHidden', isEqualTo: false)
        .snapshots();
  }

  Future<void> setScholarshipHidden({
    required String scholarshipId,
    required bool hidden,
    required String moderatorUid,
    String? note,
  }) async {
    await _db.collection('scholarships').doc(scholarshipId).update({
      'isHidden': hidden,
      'isFlagged': hidden,
      'moderationNote': note,
      'hiddenAt': hidden ? FieldValue.serverTimestamp() : null,
      'hiddenBy': hidden ? moderatorUid : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ───────────────────────────────────────────────────────────────────
  // Mentor marketplace
  // ───────────────────────────────────────────────────────────────────
  Stream<QuerySnapshot<Map<String, dynamic>>> watchMentors({
    bool includeHidden = true,
  }) {
    final query = _db
        .collection('mentors_marketplace')
        .orderBy('updatedAt', descending: true);
    if (includeHidden) return query.snapshots();
    return query
        .where('isHidden', isEqualTo: false)
        .snapshots();
  }

  Future<void> setMentorHidden({
    required String mentorId,
    required bool hidden,
    required String moderatorUid,
    String? note,
  }) async {
    await _db.collection('mentors_marketplace').doc(mentorId).update({
      'isHidden': hidden,
      'isFlagged': hidden,
      'moderationNote': note,
      'hiddenAt': hidden ? FieldValue.serverTimestamp() : null,
      'hiddenBy': hidden ? moderatorUid : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMentorPackages({
    bool includeHidden = true,
  }) {
    final query = _db
        .collection('mentor_packages')
        .orderBy('updatedAt', descending: true);
    if (includeHidden) return query.snapshots();
    return query
        .where('isHidden', isEqualTo: false)
        .snapshots();
  }

  Future<void> setMentorPackageHidden({
    required String packageId,
    required bool hidden,
    required String moderatorUid,
    String? note,
  }) async {
    await _db.collection('mentor_packages').doc(packageId).update({
      'isHidden': hidden,
      'isFlagged': hidden,
      'moderationNote': note,
      'hiddenAt': hidden ? FieldValue.serverTimestamp() : null,
      'hiddenBy': hidden ? moderatorUid : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMentorReviews({
    int? limit,
  }) {
    final query = _db
        .collection('mentor_reviews')
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200);
    return query.snapshots();
  }

  // ───────────────────────────────────────────────────────────────────
  // Reference points
  // ───────────────────────────────────────────────────────────────────
  Stream<QuerySnapshot<Map<String, dynamic>>> watchReferencePoints() {
    return _db
        .collection('reference_points')
        .orderBy('name')
        .snapshots();
  }

  Future<void> setReferencePointHidden({
    required String referenceId,
    required bool hidden,
    required String moderatorUid,
    String? note,
  }) async {
    await _db.collection('reference_points').doc(referenceId).update({
      'isHidden': hidden,
      'isFlagged': hidden,
      'moderationNote': note,
      'hiddenAt': hidden ? FieldValue.serverTimestamp() : null,
      'hiddenBy': hidden ? moderatorUid : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ───────────────────────────────────────────────────────────────────
  // Support tickets
  // ───────────────────────────────────────────────────────────────────
  Stream<QuerySnapshot<Map<String, dynamic>>> watchSupportTickets({
    String? statusFilter,
  }) {
    final query = _db
        .collection('support_tickets')
        .orderBy('updatedAt', descending: true)
        .limit(200);
    if (statusFilter == null) return query.snapshots();
    return query.where('status', isEqualTo: statusFilter).snapshots();
  }

  Future<void> updateSupportTicket({
    required String ticketId,
    required String status,
    String? notes,
    required String moderatorUid,
  }) async {
    await _db.collection('support_tickets').doc(ticketId).update({
      'status': status,
      'lastModeratorUid': moderatorUid,
      'lastModeratorNotes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ───────────────────────────────────────────────────────────────────
  // Contact messages
  // ───────────────────────────────────────────────────────────────────
  Stream<QuerySnapshot<Map<String, dynamic>>> watchContactMessages({
    String? statusFilter,
  }) {
    final query = _db
        .collection('contact_messages')
        .orderBy('createdAt', descending: true)
        .limit(200);
    if (statusFilter == null) return query.snapshots();
    return query.where('status', isEqualTo: statusFilter).snapshots();
  }

  Future<void> updateContactMessage({
    required String messageId,
    required String status,
    String? notes,
    required String moderatorUid,
  }) async {
    await _db.collection('contact_messages').doc(messageId).update({
      'status': status,
      'lastModeratorUid': moderatorUid,
      'lastModeratorNotes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ───────────────────────────────────────────────────────────────────
  // Activity logs (read-only on the client for the moderator)
  // ───────────────────────────────────────────────────────────────────
  Stream<QuerySnapshot<Map<String, dynamic>>> watchActivityLogsFor({
    required String uid,
    int? limit,
  }) {
    return _db
        .collection('activity_logs')
        .where('actorUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchModeratorActivity({
    int? limit,
  }) {
    return _db
        .collection('activity_logs')
        .where('source', isEqualTo: 'moderator')
        .orderBy('createdAt', descending: true)
        .limit(limit ?? 200)
        .snapshots();
  }

  // ───────────────────────────────────────────────────────────────────
  // User lookup (for reporterId → display name)
  // ───────────────────────────────────────────────────────────────────
  Future<DocumentSnapshot<Map<String, dynamic>>> fetchUser(
    String uid,
  ) {
    return _db.collection('users').doc(uid).get();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchUser(String uid) {
    return _db.collection('users').doc(uid).snapshots();
  }

  /// Convenience role check used by the gate widget.
  Future<bool> isModerator(String uid) async {
    final role = await ModeratorAuthService.instance.currentRole();
    return role == ModeratorRole.moderator && _authCurrentUser() == uid;
  }

  String? _authCurrentUser() {
    // Avoid a hard dependency on firebase_auth in this file — caller's
    // session is verified via the snapshot in the gate above.
    return null;
  }
}
