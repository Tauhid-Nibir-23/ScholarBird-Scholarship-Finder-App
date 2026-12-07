import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pure-Dart Firebase Auth + Cloud Firestore REST adapter used on **Linux**
/// where FlutterFire provides no native C++ plugin implementation.
///
/// Shares the exact same `scholarbird-6b7f3` project and persists tokens in
/// [SharedPreferences] so desktop Linux logins survive restarts. Note: Firestore
/// streams poll periodically over HTTPS on Linux rather than using gRPC
/// persistent sockets.
class LinuxFirebaseRestAdapter {
  LinuxFirebaseRestAdapter({
    required this.apiKey,
    this.projectId = AppConfig.defaultFirebaseProjectId,
    http.Client? httpClient,
    Duration pollInterval = const Duration(seconds: 6),
  })  : _httpClient = httpClient ?? http.Client(),
        _pollInterval = pollInterval;

  final String apiKey;
  final String projectId;
  final http.Client _httpClient;
  final Duration _pollInterval;

  static const _prefsKey = 'scholarbird_linux_auth_session';
  final _authController = StreamController<AuthSessionUser?>.broadcast();

  AuthSessionUser? _currentUser;
  String? _idToken;
  String? _refreshToken;
  DateTime? _expiresAt;

  AuthSessionUser? get currentUser => _currentUser;
  Stream<AuthSessionUser?> watchAuthState() async* {
    yield _currentUser;
    yield* _authController.stream;
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      _refreshToken = map['refreshToken']?.toString();
      _idToken = map['idToken']?.toString();
      _expiresAt = DateTime.tryParse(map['expiresAt']?.toString() ?? '');
      _currentUser = AuthSessionUser(
        uid: map['uid'].toString(),
        email: (map['email'] ?? '').toString(),
        displayName: (map['displayName'] ?? '').toString(),
        emailVerified: map['emailVerified'] == true,
      );
      _authController.add(_currentUser);
      await getIdToken();
    } catch (_) {
      await prefs.remove(_prefsKey);
    }
  }

  Future<AuthSessionUser> signIn({
    required String email,
    required String password,
  }) async {
    final uri = Uri.https(
      'identitytoolkit.googleapis.com',
      '/v1/accounts:signInWithPassword',
      {'key': apiKey},
    );
    final res = await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': password,
        'returnSecureToken': true,
      }),
    );
    return _handleAuthResponse(res);
  }

  Future<AuthSessionUser> signUp({
    required String email,
    required String password,
  }) async {
    final uri = Uri.https(
      'identitytoolkit.googleapis.com',
      '/v1/accounts:signUp',
      {'key': apiKey},
    );
    final res = await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': password,
        'returnSecureToken': true,
      }),
    );
    return _handleAuthResponse(res);
  }

  Future<void> signOut() async {
    _currentUser = null;
    _idToken = null;
    _refreshToken = null;
    _expiresAt = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    _authController.add(null);
  }

  Future<void> sendPasswordReset(String email) async {
    final uri = Uri.https(
      'identitytoolkit.googleapis.com',
      '/v1/accounts:sendOobCode',
      {'key': apiKey},
    );
    await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email}),
    );
  }

  Future<void> sendEmailVerification() async {
    final token = await getIdToken();
    if (token == null) return;
    final uri = Uri.https(
      'identitytoolkit.googleapis.com',
      '/v1/accounts:sendOobCode',
      {'key': apiKey},
    );
    await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'requestType': 'VERIFY_EMAIL', 'idToken': token}),
    );
  }

  Future<String?> getIdToken({bool forceRefresh = false}) async {
    if (_refreshToken == null) return null;
    final expired = _expiresAt == null ||
        DateTime.now()
            .isAfter(_expiresAt!.subtract(const Duration(minutes: 2)));
    if (!forceRefresh && !expired && _idToken != null) return _idToken;

    final uri = Uri.https(
      'securetoken.googleapis.com',
      '/v1/token',
      {'key': apiKey},
    );
    final res = await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body:
          'grant_type=refresh_token&refresh_token=${Uri.encodeComponent(_refreshToken!)}',
    );
    if (res.statusCode >= 400) return null;
    final body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    _idToken = body['id_token']?.toString();
    _refreshToken = body['refresh_token']?.toString() ?? _refreshToken;
    final sec = int.tryParse(body['expires_in']?.toString() ?? '3600') ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: sec));
    await _persist();
    return _idToken;
  }

  Future<AuthSessionUser> _handleAuthResponse(http.Response res) async {
    final body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    if (res.statusCode >= 400 || body.containsKey('error')) {
      final msg =
          (body['error']?['message'] ?? 'Authentication failed').toString();
      throw AuthFailure(msg);
    }
    _idToken = body['idToken']?.toString();
    _refreshToken = body['refreshToken']?.toString();
    final sec = int.tryParse(body['expiresIn']?.toString() ?? '3600') ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: sec));
    _currentUser = AuthSessionUser(
      uid: body['localId'].toString(),
      email: (body['email'] ?? '').toString(),
      displayName: (body['displayName'] ?? '').toString(),
      emailVerified: body['emailVerified'] == true,
    );
    await _persist();
    _authController.add(_currentUser);
    return _currentUser!;
  }

  Future<void> _persist() async {
    final user = _currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'uid': user.uid,
        'email': user.email,
        'displayName': user.displayName,
        'emailVerified': user.emailVerified,
        'idToken': _idToken,
        'refreshToken': _refreshToken,
        'expiresAt': _expiresAt?.toIso8601String(),
      }),
    );
  }

  /// Reads a Firestore document over REST.
  Future<Map<String, dynamic>?> getDocument(String docPath) async {
    final token = await getIdToken();
    final uri = Uri.https(
      'firestore.googleapis.com',
      '/v1/projects/$projectId/databases/(default)/documents/$docPath',
    );
    final res = await _httpClient.get(
      uri,
      headers: {
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) return null;
    if (res.statusCode >= 400) {
      throw NetworkFailure('Firestore REST read failed (${res.statusCode}).');
    }
    final decoded = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    final fields = decoded['fields'];
    if (fields is! Map) return <String, dynamic>{};
    return _decodeFields(Map<String, dynamic>.from(fields));
  }

  /// Lists documents in a Firestore collection over REST with a bounded [pageSize].
  Future<List<MapEntry<String, Map<String, dynamic>>>> listCollection(
    String collectionPath, {
    int pageSize = 200,
  }) async {
    final token = await getIdToken();
    final uri = Uri.https(
      'firestore.googleapis.com',
      '/v1/projects/$projectId/databases/(default)/documents/$collectionPath',
      {'pageSize': pageSize.clamp(1, 250).toString()},
    );
    final res = await _httpClient.get(
      uri,
      headers: {
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) return const [];
    if (res.statusCode >= 400) {
      throw NetworkFailure('Firestore REST list failed (${res.statusCode}).');
    }
    final decoded = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    final docs = decoded['documents'];
    if (docs is! List) return const [];
    return docs.whereType<Map>().map((rawDoc) {
      final doc = Map<String, dynamic>.from(rawDoc);
      final name = (doc['name'] ?? '').toString();
      final id = name.split('/').last;
      final fields = doc['fields'] is Map
          ? _decodeFields(Map<String, dynamic>.from(doc['fields'] as Map))
          : <String, dynamic>{};
      return MapEntry(id, fields);
    }).toList();
  }

  Future<List<MapEntry<String, Map<String, dynamic>>>> queryCollection(
    String collectionPath, {
    int limit = 200,
  }) =>
      listCollection(collectionPath, pageSize: limit);

  Stream<List<MapEntry<String, Map<String, dynamic>>>> watchCollection(
    String collectionPath, {
    int pageSize = 200,
  }) {
    late final StreamController<List<MapEntry<String, Map<String, dynamic>>>>
        controller;
    var active = true;
    controller = StreamController<List<MapEntry<String, Map<String, dynamic>>>>(
      onListen: () async {
        while (active && !controller.isClosed) {
          try {
            final entries =
                await listCollection(collectionPath, pageSize: pageSize);
            if (active && !controller.isClosed) {
              controller.add(entries);
            }
          } catch (err, st) {
            if (active && !controller.isClosed) {
              controller.addError(err, st);
            }
          }
          if (!active || controller.isClosed) break;
          await Future<void>.delayed(_pollInterval);
        }
      },
      onCancel: () {
        active = false;
      },
    );
    return controller.stream;
  }

  Stream<Map<String, dynamic>?> watchDocument(String docPath) async* {
    while (true) {
      yield await getDocument(docPath);
      await Future<void>.delayed(_pollInterval);
    }
  }

  static Map<String, dynamic> _decodeFields(Map<String, dynamic> fields) {
    final out = <String, dynamic>{};
    fields.forEach((key, val) {
      if (val is Map) {
        out[key] = _decodeValue(Map<String, dynamic>.from(val));
      }
    });
    return out;
  }

  static dynamic _decodeValue(Map<String, dynamic> v) {
    if (v.containsKey('stringValue')) return v['stringValue'];
    if (v.containsKey('booleanValue')) return v['booleanValue'];
    if (v.containsKey('integerValue')) {
      return int.tryParse(v['integerValue'].toString()) ?? 0;
    }
    if (v.containsKey('doubleValue')) {
      return (v['doubleValue'] as num).toDouble();
    }
    if (v.containsKey('timestampValue')) {
      return DateTime.tryParse(v['timestampValue'].toString());
    }
    if (v.containsKey('nullValue')) return null;
    if (v.containsKey('arrayValue')) {
      final vals = v['arrayValue']?['values'];
      if (vals is List) {
        return vals
            .whereType<Map>()
            .map((e) => _decodeValue(Map<String, dynamic>.from(e)))
            .toList();
      }
      return const [];
    }
    if (v.containsKey('mapValue')) {
      final f = v['mapValue']?['fields'];
      if (f is Map) return _decodeFields(Map<String, dynamic>.from(f));
      return <String, dynamic>{};
    }
    return null;
  }
}
