import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../datasources/linux_rest_backend.dart';
import '../mappers/firestore_mappers.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    LinuxFirebaseRestAdapter? linuxAdapter,
  })  : _auth = auth,
        _firestore = firestore,
        _linuxAdapter = linuxAdapter;

  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;
  final LinuxFirebaseRestAdapter? _linuxAdapter;

  bool get _isLinux => !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static AuthSessionUser? _fromFirebaseUser(User? user) {
    if (user == null) return null;
    return AuthSessionUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName ?? '',
      emailVerified: user.emailVerified,
      photoUrl: user.photoURL ?? '',
    );
  }

  @override
  AuthSessionUser? get currentUser => _isLinux
      ? _linuxAdapter?.currentUser
      : _fromFirebaseUser(_firebaseAuth.currentUser);

  @override
  Stream<AuthSessionUser?> watchAuthState() {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter.watchAuthState();
    }
    return _firebaseAuth.authStateChanges().map(_fromFirebaseUser);
  }

  @override
  Future<AuthSessionUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter.signIn(email: email, password: password);
    }
    final cred = await _firebaseAuth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = _fromFirebaseUser(cred.user);
    if (user == null) {
      throw const AuthFailure('Unable to resolve signed-in user.');
    }
    return user;
  }

  @override
  Future<AuthSessionUser> signUpStudent({
    required String name,
    required String email,
    required String password,
    required String department,
    required String degree,
  }) async {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter.signUp(email: email, password: password);
    }
    final cred = await _firebaseAuth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user!;
    // Public signup always assigns base `'user'` role only.
    await _db.collection(kCollectionUsers).doc(user.uid).set(<String, dynamic>{
      'name': name.trim(),
      'email': email.trim(),
      'role': UserRole.student.value,
      'department': department,
      'degree': degree,
      'education': degree,
      'cgpa': 0,
      'country': '',
      'skills': <String>[],
      'subscriptionStatus': 'free',
      'subscriptionExpiry': null,
      'freeApplicationsLeft': 3,
      'createdAt': Timestamp.now(),
    });
    await user.updateDisplayName(name.trim());
    return _fromFirebaseUser(user)!;
  }

  @override
  Future<void> signOut() async {
    if (_isLinux && _linuxAdapter != null) {
      await _linuxAdapter.signOut();
      return;
    }
    await _firebaseAuth.signOut();
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (_isLinux && _linuxAdapter != null) {
      await _linuxAdapter.sendPasswordReset(email.trim());
      return;
    }
    await _firebaseAuth.sendPasswordResetEmail(email: email.trim());
  }

  @override
  Future<void> sendEmailVerification() async {
    if (_isLinux && _linuxAdapter != null) {
      await _linuxAdapter.sendEmailVerification();
      return;
    }
    await _firebaseAuth.currentUser?.sendEmailVerification();
  }

  @override
  Future<AuthSessionUser?> reloadCurrentUser() async {
    if (_isLinux) return _linuxAdapter?.currentUser;
    await _firebaseAuth.currentUser?.reload();
    return _fromFirebaseUser(_firebaseAuth.currentUser);
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter.getIdToken(forceRefresh: forceRefresh);
    }
    return _firebaseAuth.currentUser?.getIdToken(forceRefresh);
  }
}

class FirebaseUserRepository implements UserRepository, ProfilePhotoRepository {
  FirebaseUserRepository({
    FunctionsGateway? functionsGateway,
    FirebaseFirestore? firestore,
    LinuxFirebaseRestAdapter? linuxAdapter,
    SupabaseClient? supabase,
  })  : _functionsGateway = functionsGateway,
        _firestore = firestore,
        _linuxAdapter = linuxAdapter,
        _supabase = supabase;

  final FunctionsGateway? _functionsGateway;
  final FirebaseFirestore? _firestore;
  final LinuxFirebaseRestAdapter? _linuxAdapter;
  final SupabaseClient? _supabase;

  bool get _isLinux => !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  SupabaseClient get _storage => _supabase ?? Supabase.instance.client;

  @override
  Stream<UserProfile?> watchProfile(String uid) {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter.watchDocument('$kCollectionUsers/$uid').map(
            (data) => data == null
                ? null
                : FirestoreMappers.userProfileFromMap(uid, data),
          );
    }
    return _db.collection(kCollectionUsers).doc(uid).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return FirestoreMappers.userProfileFromMap(doc.id, data);
    });
  }

  @override
  Future<UserProfile?> fetchProfile(String uid) async {
    if (_isLinux && _linuxAdapter != null) {
      final data = await _linuxAdapter.getDocument('$kCollectionUsers/$uid');
      return data == null
          ? null
          : FirestoreMappers.userProfileFromMap(uid, data);
    }
    final doc = await _db.collection(kCollectionUsers).doc(uid).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return FirestoreMappers.userProfileFromMap(doc.id, data);
  }

  @override
  Future<UserRole> resolveRole(String uid) async {
    final profile = await fetchProfile(uid);
    return profile?.role ?? UserRole.student;
  }

  @override
  Future<void> updateProfile(String uid, Map<String, dynamic> fields) async {
    await _db
        .collection(kCollectionUsers)
        .doc(uid)
        .set(fields, SetOptions(merge: true));
  }

  @override
  Stream<List<UserProfile>> watchAllUsers() {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter.watchCollection(kCollectionUsers).map(
            (docs) => docs
                .map((e) => FirestoreMappers.userProfileFromMap(e.key, e.value))
                .toList(),
          );
    }
    return _db.collection(kCollectionUsers).limit(250).snapshots().map(
          (snap) => snap.docs
              .map((d) => FirestoreMappers.userProfileFromMap(d.id, d.data()))
              .toList(),
        );
  }

  @override
  Future<void> setRole(String uid, UserRole role) async {
    final gw = _functionsGateway;
    if (gw == null) {
      throw const ConfigurationFailure('FunctionsGateway not configured.');
    }
    await gw.call('setUserRole', parameters: {
      'userId': uid,
      'targetRole': role.value,
      'role': role.value,
    });
  }

  @override
  Future<void> setSuspended(String uid, bool suspended,
      {String? reason}) async {
    final gw = _functionsGateway;
    if (gw == null) {
      throw const ConfigurationFailure('FunctionsGateway not configured.');
    }
    await gw.call(
      suspended ? 'suspendUser' : 'reinstateUser',
      parameters: {
        'userId': uid,
        if (suspended && reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
  }

  @override
  Future<String> uploadProfilePhoto({
    required String uid,
    required List<int> bytes,
    String contentType = 'image/jpeg',
  }) async {
    const maxBytes = 5 * 1024 * 1024;
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const ValidationFailure('Profile image must be under 5 MB.');
    }
    final path = '$uid.jpg';
    await _storage.storage
        .from(SupabaseConfig.profileImagesBucket)
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    final baseUrl = _storage.storage
        .from(SupabaseConfig.profileImagesBucket)
        .getPublicUrl(path);
    final busted = '$baseUrl?t=${DateTime.now().millisecondsSinceEpoch}';
    await updateProfile(uid, <String, dynamic>{
      'profileImage': busted,
      'photoUrl': busted,
    });
    return busted;
  }

  @override
  Future<void> removeProfilePhoto(String uid) async {
    try {
      await _storage.storage
          .from(SupabaseConfig.profileImagesBucket)
          .remove(<String>['$uid.jpg']);
    } on StorageException catch (e) {
      if (e.statusCode != '404' &&
          !e.message.toLowerCase().contains('not found')) {
        rethrow;
      }
    }
    await updateProfile(uid, <String, dynamic>{
      'profileImage': null,
      'photoUrl': null,
    });
  }
}
