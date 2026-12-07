/// Service backing the admin-side Moderator Management surface.
///
/// Reads the `users` collection and exposes a small, focused set of
/// write helpers for managing moderator accounts. The model is:
//
//   - `role: 'moderator'` is the canonical signal. Set or cleared
///     by the helpers below. `'admin'` and `'user'` are the other
///     valid values (kept compatible with the existing schema).
//   - `isModerator: bool` is mirrored for fast Firestore filters.
//   - `suspended: bool` mirrors the suspension flag already used by
//     `UsersPage` so a moderator can be temporarily disabled without
//     losing the role assignment.
//   - `roleUpdatedAt`, `suspendedAt`, `moderatorSince` carry audit
///     timestamps written via `FieldValue.serverTimestamp()`.
//
/// All privileged writes are routed through the Cloud Functions
/// `setUserRole` / `suspendUser` / `reinstateUser` so the audit log
/// captures every change with the actor's uid. The client-side path
/// is kept as a fallback for environments where the function hasn't
/// been deployed yet (e.g. local Firestore emulator without the
/// functions emulator running).
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../services/admin_cloud_functions.dart';
import '../../services/user_role.dart';

/// Lightweight view-model for a moderator row.
class ModeratorRow {
  const ModeratorRow({
    required this.id,
    required this.data,
  });

  final String id;
  final Map<String, dynamic> data;

  String get displayName =>
      (data['name']?.toString().trim().isNotEmpty ?? false)
          ? data['name'].toString()
          : (data['displayName']?.toString().trim().isNotEmpty ?? false)
              ? data['displayName'].toString()
              : (data['email']?.toString() ?? 'Moderator');

  String get email => data['email']?.toString() ?? '';

  bool get suspended => data['suspended'] == true;

  DateTime? get lastLogin {
    final raw = data['lastLogin'];
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    return null;
  }

  DateTime? get moderatorSince {
    final raw = data['moderatorSince'];
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    return null;
  }
}

/// Filter / sort options for the moderator list.
enum ModeratorSort { newest, name, lastLogin }
enum ModeratorStatusFilter { all, active, suspended }

class ModeratorManagementService {
  ModeratorManagementService._();
  static final ModeratorManagementService instance =
      ModeratorManagementService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final AdminCloudFunctions _functions = AdminCloudFunctions.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  /// Runs [function] and falls back to [fallback] if the Cloud Function
  /// returns `unavailable` / `not-found` / `internal`. This keeps the
  /// admin tools working against a local Firestore emulator that has no
  /// functions emulator attached.
  Future<void> _withFallback(
    Future<void> Function() function,
    Future<void> Function() fallback,
  ) async {
    try {
      await function();
    } on Object catch (error) {
      if (!_isDeploymentError(error)) rethrow;
      await fallback();
    }
  }

  bool _isDeploymentError(Object error) {
    final type = error.runtimeType.toString();
    final message = error.toString();
    if (type == 'FirebaseFunctionsException') {
      return message.contains('not-found') ||
          message.contains('unavailable') ||
          message.contains('internal');
    }
    return false;
  }

  /// Streams all moderator accounts. The `isModerator` mirror field
  /// keeps the filter fast even as the collection grows.
  Stream<List<ModeratorRow>> watchModerators() {
    return _users
        .where('isModerator', isEqualTo: true)
        .snapshots()
        .map(
          (snap) => [
            for (final d in snap.docs)
              ModeratorRow(id: d.id, data: d.data()),
          ],
        );
  }

  /// Promote an existing user to moderator. Resolves the user by
  /// Firebase Auth email via the admin SDK flow: the caller must
  /// already be authenticated as an admin.
  ///
  /// Returns the resolved user's uid, or `null` if no matching
  /// account could be found. Throws on Firestore errors.
  Future<String?> addModeratorByEmail(String email) async {
    final trimmed = email.trim().toLowerCase();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(email, 'email', 'Email is required');
    }

    final query = await _users
        .where('email', isEqualTo: trimmed)
        .limit(1)
        .get();
    final doc = query.docs.isEmpty ? null : query.docs.first;
    if (doc == null) return null;
    await _applyRole(doc.id, UserRole.moderator);
    return doc.id;
  }

  /// Remove moderator privileges from a user. Demotes them back to
  /// `user`. Their previous role is not preserved.
  Future<void> demoteToUser(String uid) async {
    await _applyRole(uid, UserRole.student);
  }

  /// Promote a user to admin. Provided for completeness — admins
  /// are typically created via the auth flow, but this is useful
  /// for fixing accounts that were demoted by mistake.
  Future<void> promoteToAdmin(String uid) async {
    await _applyRole(uid, UserRole.admin);
  }

  /// Suspend a moderator account. Suspended moderators cannot take
  /// any new moderation actions; their existing data is preserved.
  Future<void> suspend(String uid, {String? reason}) async {
    await _withFallback(
      () async {
        await _functions.suspendUser(userId: uid, reason: reason);
      },
      () => _applySuspension(uid, suspend: true, reason: reason),
    );
  }

  /// Reinstate a previously-suspended moderator account.
  Future<void> reinstate(String uid) async {
    await _withFallback(
      () async {
        await _functions.reinstateUser(userId: uid);
      },
      () => _applySuspension(uid, suspend: false),
    );
  }

  /// Centralizes the role update + mirror writes so all entry
  /// points stay consistent. Routes through the `setUserRole` Cloud
  /// Function when available; falls back to the direct Firestore write
  /// in offline / non-deployed environments.
  Future<void> _applyRole(String uid, UserRole role) async {
    await _withFallback(
      () async {
        await _functions.setUserRole(
          userId: uid,
          targetRole: role.value,
        );
      },
      () => _applyRoleDirect(uid, role),
    );
  }

  Future<void> _applyRoleDirect(String uid, UserRole role) async {
    final isModerator = role == UserRole.moderator;
    final isAdmin = role == UserRole.admin;
    await _users.doc(uid).update({
      'role': role.value,
      'isModerator': isModerator,
      'isAdmin': isAdmin,
      'roleUpdatedAt': FieldValue.serverTimestamp(),
      'roleUpdatedBy': _auth.currentUser?.uid,
      if (isModerator) 'moderatorSince': FieldValue.serverTimestamp(),
      if (!isModerator) 'moderatorSince': FieldValue.delete(),
    });
  }

  Future<void> _applySuspension(
    String uid, {
    required bool suspend,
    String? reason,
  }) async {
    if (suspend) {
      await _users.doc(uid).update({
        'suspended': true,
        'suspendedAt': FieldValue.serverTimestamp(),
        'suspendedReason': reason,
        'suspendedBy': _auth.currentUser?.uid,
      });
    } else {
      await _users.doc(uid).update({
        'suspended': false,
        'suspendedAt': FieldValue.delete(),
        'suspendedReason': FieldValue.delete(),
        'suspendedBy': FieldValue.delete(),
        'reinstatedAt': FieldValue.serverTimestamp(),
        'reinstatedBy': _auth.currentUser?.uid,
      });
    }
  }
}
