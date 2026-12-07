/// Streams the current moderator's role claim from `users/{uid}`.
/// 
/// Mirrors the pattern used by [AdminAccessGate] but is keyed on the
/// `moderator` role instead of `admin`. Kept deliberately tiny so the
/// ModeratorPanel can compose it without pulling in the rest of the
/// admin layer.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ModeratorAuthService {
  ModeratorAuthService._();
  static final ModeratorAuthService instance = ModeratorAuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Live stream of the current moderator's role. Yields `null` when
  /// signed out, [ModeratorRole.denied] when the signed-in user is not
  /// a moderator, [ModeratorRole.moderator] otherwise.
  Stream<ModeratorRole> watchRole() {
    final user = _auth.currentUser;
    if (user == null) {
      // Auth state may still be loading. Re-emit when it resolves.
      return _auth.authStateChanges().asyncMap<ModeratorRole>(_resolve);
    }
    return _auth.authStateChanges().asyncMap<ModeratorRole>(_resolve);
  }

  Future<ModeratorRole> _resolve(User? user) async {
    if (user == null) return ModeratorRole.signedOut;
    final snap = await _db.collection('users').doc(user.uid).get();
    final data = snap.data();
    if (data == null) return ModeratorRole.denied;
    if (data['suspended'] == true) return ModeratorRole.denied;
    final role = data['role']?.toString();
    if (role == 'moderator') return ModeratorRole.moderator;
    return ModeratorRole.denied;
  }

  /// One-shot lookup used by tests and tooling.
  Future<ModeratorRole> currentRole() => _resolve(_auth.currentUser);
}

enum ModeratorRole { signedOut, denied, moderator }