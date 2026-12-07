import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

/// Cross-platform Cloud Functions gateway.
///
/// Uses the native `cloud_functions` plugin on Android, iOS, Web, and macOS,
/// and switches automatically to the authenticated Firebase v2 `onCall` HTTPS
/// wire protocol (`{"data": ...}`) on Windows and Linux where `cloud_functions`
/// has no native implementation.
class CrossPlatformFunctionsGateway implements FunctionsGateway {
  CrossPlatformFunctionsGateway({
    FirebaseFunctions? functions,
    http.Client? httpClient,
    String projectId = AppConfig.defaultFirebaseProjectId,
    String region = AppConfig.defaultFunctionsRegion,
    Future<String?> Function()? idTokenProvider,
    Duration timeout = const Duration(seconds: 30),
  })  : _functions = functions,
        _httpClient = httpClient,
        _projectId = projectId,
        _region = region,
        _idTokenProvider = idTokenProvider,
        _timeout = timeout;

  final FirebaseFunctions? _functions;
  final http.Client? _httpClient;
  final String _projectId;
  final String _region;
  final Future<String?> Function()? _idTokenProvider;
  final Duration _timeout;

  static bool get usesRestFallback =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  @override
  Future<Map<String, dynamic>> call(
    String functionName, {
    Map<String, dynamic>? parameters,
  }) async {
    if (!usesRestFallback) {
      final callable =
          (_functions ?? FirebaseFunctions.instanceFor(region: _region))
              .httpsCallable(
        functionName,
        options: HttpsCallableOptions(timeout: _timeout),
      );
      final response = await callable
          .call<Map<String, dynamic>>(parameters ?? const <String, dynamic>{})
          .timeout(_timeout);
      return response.data;
    }

    return _callViaHttpsWireProtocol(
      functionName,
      parameters: parameters ?? const <String, dynamic>{},
    );
  }

  Future<Map<String, dynamic>> _callViaHttpsWireProtocol(
    String functionName, {
    required Map<String, dynamic> parameters,
  }) async {
    final token = await (_idTokenProvider != null
        ? _idTokenProvider()
        : FirebaseAuth.instance.currentUser?.getIdToken());
    if (token == null || token.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'unauthenticated',
        message: 'Please sign in before calling $functionName.',
      );
    }

    final uri = Uri.https(
      '$_region-$_projectId.cloudfunctions.net',
      '/$functionName',
    );
    final client = _httpClient ?? http.Client();
    final ownsClient = _httpClient == null;
    try {
      final response = await client
          .post(
            uri,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(<String, dynamic>{'data': parameters}),
          )
          .timeout(_timeout);

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const NetworkFailure('Unexpected Cloud Function response.');
      }

      if (response.statusCode >= 400 || decoded.containsKey('error')) {
        final err = decoded['error'];
        final status = err is Map
            ? (err['status'] ?? 'internal').toString().toLowerCase()
            : 'internal';
        final msg = err is Map
            ? (err['message'] ?? 'Function call failed').toString()
            : 'HTTP ${response.statusCode}';
        throw FirebaseFunctionsException(
          code: status.replaceAll('_', '-'),
          message: msg,
        );
      }

      final result = decoded['result'];
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      }
      return <String, dynamic>{'result': result};
    } finally {
      if (ownsClient) client.close();
    }
  }
}
