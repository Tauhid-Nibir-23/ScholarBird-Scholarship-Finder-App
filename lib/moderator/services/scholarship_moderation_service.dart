// Service backing the moderator-side scholarship moderation page.
//
// Reads the `scholarships` collection and exposes a small set of
// write helpers that respect the moderator's restricted field set:
//   - hide/show via the `isHidden` toggle
//   - write a moderation note (visible to admins)
//   - flag a scholarship that requires admin verification
//
// Admin-only fields (adminVerified, verifiedBy, verifiedAt) are NOT
// writable from here — admins handle those via their own console.

library;

import 'package:cloud_firestore/cloud_firestore.dart';

class ScholarshipModerationRow {
  const ScholarshipModerationRow({
    required this.id,
    required this.title,
    required this.provider,
    required this.country,
    required this.level,
    required this.deadline,
    required this.amount,
    required this.isHidden,
    required this.isFlagged,
    required this.adminVerified,
    required this.moderationNote,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String provider;
  final String country;
  final String level;
  final DateTime? deadline;
  final String amount;
  final bool isHidden;
  final bool isFlagged;
  final bool adminVerified;
  final String moderationNote;
  final DateTime? updatedAt;

  factory ScholarshipModerationRow.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> d = doc.data() ?? <String, dynamic>{};
    final dynamic rawDeadline = d['deadline'];
    DateTime? parsedDeadline;
    if (rawDeadline is Timestamp) parsedDeadline = rawDeadline.toDate();
    final dynamic rawUpdated = d['updatedAt'];
    DateTime? parsedUpdated;
    if (rawUpdated is Timestamp) parsedUpdated = rawUpdated.toDate();
    return ScholarshipModerationRow(
      id: doc.id,
      title: (d['title'] ?? 'Untitled') as String,
      provider: (d['provider'] ?? '—') as String,
      country: (d['country'] ?? '—') as String,
      level: (d['level'] ?? '—') as String,
      deadline: parsedDeadline,
      amount: (d['amount'] ?? '—') as String,
      isHidden: d['isHidden'] == true,
      isFlagged: d['isFlagged'] == true,
      adminVerified: d['adminVerified'] == true,
      moderationNote: (d['moderationNote'] ?? '') as String,
      updatedAt: parsedUpdated,
    );
  }

  bool get requiresAdminGate => isFlagged || !adminVerified;
}

enum ScholarshipVisibilityFilter { all, liveOnly, hiddenOnly, needsAdmin }

extension ScholarshipVisibilityFilterX on ScholarshipVisibilityFilter {
  String get label {
    switch (this) {
      case ScholarshipVisibilityFilter.all:
        return 'All';
      case ScholarshipVisibilityFilter.liveOnly:
        return 'Live';
      case ScholarshipVisibilityFilter.hiddenOnly:
        return 'Hidden';
      case ScholarshipVisibilityFilter.needsAdmin:
        return 'Needs admin';
    }
  }
}

class ScholarshipModerationService {
  ScholarshipModerationService._();
  static final ScholarshipModerationService instance =
      ScholarshipModerationService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<ScholarshipModerationRow>> watch({
    ScholarshipVisibilityFilter filter = ScholarshipVisibilityFilter.all,
    String query = '',
  }) {
    Stream<QuerySnapshot<Map<String, dynamic>>> stream = _db
        .collection('scholarships')
        .orderBy('updatedAt', descending: true)
        .snapshots();

    return stream.map((QuerySnapshot<Map<String, dynamic>> snap) {
      final String needle = query.trim().toLowerCase();
      return snap.docs
          .map(ScholarshipModerationRow.fromDoc)
          .where((ScholarshipModerationRow row) {
        switch (filter) {
          case ScholarshipVisibilityFilter.all:
            break;
          case ScholarshipVisibilityFilter.liveOnly:
            if (row.isHidden) return false;
            break;
          case ScholarshipVisibilityFilter.hiddenOnly:
            if (!row.isHidden) return false;
            break;
          case ScholarshipVisibilityFilter.needsAdmin:
            if (!row.requiresAdminGate) return false;
            break;
        }
        if (needle.isEmpty) return true;
        return row.title.toLowerCase().contains(needle) ||
            row.provider.toLowerCase().contains(needle) ||
            row.country.toLowerCase().contains(needle);
      }).toList();
    });
  }

  Future<void> setHidden({
    required String scholarshipId,
    required bool hidden,
    required String moderatorUid,
    String? note,
  }) async {
    await _db.collection('scholarships').doc(scholarshipId).update({
      'isHidden': hidden,
      'isFlagged': hidden ? true : false,
      'moderationNote': note,
      'hiddenAt': hidden ? FieldValue.serverTimestamp() : null,
      'hiddenBy': hidden ? moderatorUid : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setModerationNote({
    required String scholarshipId,
    required String note,
  }) async {
    await _db.collection('scholarships').doc(scholarshipId).update({
      'moderationNote': note,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> requestAdminVerification({
    required String scholarshipId,
    required String note,
    required String moderatorUid,
  }) async {
    await _db.collection('scholarships').doc(scholarshipId).update({
      'isFlagged': true,
      'moderationNote': note,
      'adminVerificationRequestedAt': FieldValue.serverTimestamp(),
      'adminVerificationRequestedBy': moderatorUid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Live stream of activity log entries related to this scholarship.
  /// Moderators can read their own activity logs (`actorUid == uid`)
  /// per the Firestore rules; we use it here to surface a lightweight
  /// "who did what" history inside the View Details dialog.
  Stream<List<Map<String, dynamic>>> watchActivityLog({
    required String scholarshipId,
    int limit = 20,
  }) {
    return _db
        .collection('activity_logs')
        .where('targetId', isEqualTo: scholarshipId)
        .where('targetCollection', isEqualTo: 'scholarships')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return <String, dynamic>{
                'id': d.id,
                ...data,
              };
            }).toList());
  }

  /// Fetches the raw scholarship doc. Used by the View Details dialog
  /// and the Edit flow so we don't have to re-derive fields from
  /// [ScholarshipModerationRow].
  Future<DocumentSnapshot<Map<String, dynamic>>> fetchDoc(
      String scholarshipId) {
    return _db.collection('scholarships').doc(scholarshipId).get();
  }
}