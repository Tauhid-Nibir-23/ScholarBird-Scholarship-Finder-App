import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

/// Session-level telemetry tracked for AI Advisor & AI Hub monitoring.
class AiUsageMetrics {
  const AiUsageMetrics({
    this.totalRequests = 0,
    this.successfulRequests = 0,
    this.failedRequests = 0,
    this.lastLatencyMs,
    this.lastModel,
  });

  final int totalRequests;
  final int successfulRequests;
  final int failedRequests;
  final int? lastLatencyMs;
  final String? lastModel;
}

/// Callback returning the currently authenticated user's Firebase ID token.
typedef AiIdTokenProvider = Future<String?> Function({bool forceRefresh});

/// Repository routing Gemini Developer API requests through the configured
/// Cloudflare Workers HTTPS proxy (`GEMINI_PROXY_URL`) using the user's
/// verified Firebase ID token, preserving local-dev support and failing closed
/// in unconfigured release builds without falling back to client-side keys.
class CloudAiRepository
    implements AiRepository, MultimodalAiRepository, SystemPromptAiRepository {
  CloudAiRepository({
    FunctionsGateway? functionsGateway,
    GenerativeModel? testModel,
    NetworkStatusMonitor? networkMonitor,
    http.Client? httpClient,
    String? geminiProxyUrl,
    String? geminiModel,
    AiIdTokenProvider? idTokenProvider,
    bool? releaseModeOverrideForTesting,
    bool? debugLocalhostWebOverrideForTesting,
    this.requestTimeout = const Duration(seconds: 45),
  })  : _testModel = testModel,
        _networkMonitor = networkMonitor ?? NetworkStatusMonitor.shared,
        _httpClient = httpClient,
        _geminiProxyUrl = geminiProxyUrl,
        _geminiModel = geminiModel,
        _idTokenProvider = idTokenProvider,
        _releaseModeOverrideForTesting = releaseModeOverrideForTesting,
        _debugLocalhostWebOverrideForTesting =
            debugLocalhostWebOverrideForTesting;

  final GenerativeModel? _testModel;
  final NetworkStatusMonitor _networkMonitor;
  final http.Client? _httpClient;
  final String? _geminiProxyUrl;
  final String? _geminiModel;
  final AiIdTokenProvider? _idTokenProvider;
  final bool? _releaseModeOverrideForTesting;
  final bool? _debugLocalhostWebOverrideForTesting;
  final Duration requestTimeout;

  http.Client? _ownedHttpClient;

  static const String _envAppEnv = String.fromEnvironment('APP_ENV');
  static const String _envGeminiProxyUrl =
      String.fromEnvironment('GEMINI_PROXY_URL');
  static const String _envGeminiModel = String.fromEnvironment('GEMINI_MODEL');
  static const String _devGeminiApiKey =
      String.fromEnvironment('GEMINI_API_KEY');
  static const String _devGoogleApiKey =
      String.fromEnvironment('GOOGLE_API_KEY');

  static const String _defaultPrimaryModel = 'gemini-3.5-flash-lite';
  static const List<String> _defaultModelCandidates = <String>[
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-3.5-flash',
    'gemini-3.8-flash',
  ];

  int _totalRequests = 0;
  int _successfulRequests = 0;
  int _failedRequests = 0;
  int? _lastLatencyMs;
  String? _lastModel;

  static final Uri _defaultLocalDebugProxyUri =
      Uri.parse('http://127.0.0.1:8787');

  bool get _isReleaseMode => _releaseModeOverrideForTesting ?? kReleaseMode;

  bool get _isDebugLocalhostWeb =>
      _debugLocalhostWebOverrideForTesting ??
      (!_isReleaseMode &&
          kIsWeb &&
          _rawProxyUrl.isEmpty &&
          _resolveDevApiKey() == null &&
          (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1'));

  bool _isLocalProxyUnreachable(Object error) {
    final msg = error.toString().toLowerCase();
    return error is TimeoutException ||
        error is http.ClientException ||
        msg.contains('socketexception') ||
        msg.contains('connection refused') ||
        msg.contains('failed host lookup') ||
        msg.contains('xmlhttprequest error') ||
        msg.contains('failed to fetch');
  }

  http.Client get _client =>
      _httpClient ?? (_ownedHttpClient ??= http.Client());

  String get _rawProxyUrl => (_geminiProxyUrl ?? _envGeminiProxyUrl).trim();

  String get _configuredModel => (_geminiModel ?? _envGeminiModel).trim();

  Uri? _resolveProxyUri({bool throwOnInvalid = true}) {
    final raw = _rawProxyUrl;
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasAuthority || uri.host.trim().isEmpty) {
      if (throwOnInvalid) {
        throw const AppException(
          'Invalid GEMINI_PROXY_URL configuration. Verify the proxy HTTPS endpoint URL.',
        );
      }
      return null;
    }
    final isHttps = uri.scheme == 'https';
    final appEnvLower = _envAppEnv.trim().toLowerCase();
    final isExplicitLocalDevEnv = appEnvLower == 'development';
    final isLocalDevHttp = (!_isReleaseMode || isExplicitLocalDevEnv) &&
        uri.scheme == 'http' &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1');
    if (!isHttps && !isLocalDevHttp) {
      if (throwOnInvalid) {
        throw const AppException(
          'GEMINI_PROXY_URL must use HTTPS in production builds.',
        );
      }
      return null;
    }
    return uri;
  }

  String? _resolveDevApiKey() {
    if (kReleaseMode) return null;
    if (_isReleaseMode) return null;
    final key =
        (_devGeminiApiKey.isNotEmpty ? _devGeminiApiKey : _devGoogleApiKey)
            .trim();
    if (key.isEmpty || key == 'YOUR_KEY') return null;
    return key;
  }

  List<String> _devModelList() {
    final override = _configuredModel;
    if (override.isEmpty) return _defaultModelCandidates;
    return <String>{override, ..._defaultModelCandidates}.toList();
  }

  /// Returns true only when [error] specifically indicates a retired,
  /// missing, or unsupported model rather than auth, quota, billing, or 5xx.
  @visibleForTesting
  static bool isModelCompatibilityError(Object error) {
    final msg = error.toString().toLowerCase();
    // Never fall back across models on auth, permission, quota, billing, or rate limits.
    if (msg.contains('401') ||
        msg.contains('403') ||
        msg.contains('429') ||
        msg.contains('unauthorized') ||
        msg.contains('permission') ||
        msg.contains('api key') ||
        msg.contains('quota') ||
        msg.contains('rate limit') ||
        msg.contains('resource exhausted') ||
        msg.contains('billing')) {
      return false;
    }
    return msg.contains('404') ||
        msg.contains('is not found') ||
        msg.contains('model not found') ||
        msg.contains('no longer available') ||
        msg.contains('not supported for') ||
        msg.contains('unsupported model') ||
        msg.contains('unknown model') ||
        msg.contains('deprecated');
  }

  AiUsageMetrics get usageMetrics => AiUsageMetrics(
        totalRequests: _totalRequests,
        successfulRequests: _successfulRequests,
        failedRequests: _failedRequests,
        lastLatencyMs: _lastLatencyMs,
        lastModel: _lastModel,
      );

  @override
  Future<bool> isConfigured() async {
    if (_testModel != null) return true;
    if (_rawProxyUrl.isNotEmpty) {
      return _resolveProxyUri(throwOnInvalid: false) != null;
    }
    if (_resolveDevApiKey() != null) return true;
    if (_isDebugLocalhostWeb) {
      try {
        final req = http.Request('OPTIONS', _defaultLocalDebugProxyUri);
        final res = await _client.send(req).timeout(const Duration(seconds: 2));
        await res.stream.drain<void>().catchError((_) {});
        return res.statusCode < 400;
      } catch (_) {
        return false;
      }
    }
    // Never probe nonexistent Firebase Cloud Functions (`aiGenerate`) on Spark.
    return false;
  }

  /// Queries the configured Cloudflare Worker proxy (`action: status`) using
  /// the signed-in user's Firebase ID token to verify server secret readiness.
  Future<bool> checkRemoteHealth() async {
    final proxyUri = _resolveProxyUri(throwOnInvalid: false);
    if (proxyUri == null) return false;
    try {
      final response = await _withSingle401Retry<http.Response>(
        send: (idToken) => _client
            .post(
              proxyUri,
              headers: <String, String>{
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $idToken',
              },
              body: jsonEncode(const <String, dynamic>{'action': 'status'}),
            )
            .timeout(const Duration(seconds: 8)),
        statusCodeOf: (r) => r.statusCode,
      );
      if (response.statusCode != 200) return false;
      final decoded = _decodeJsonMap(response.body);
      return decoded?['configured'] == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<ScholarshipRecommendation>> recommendScholarships(
    UserProfile profile,
    List<Scholarship> scholarships,
  ) async {
    if (scholarships.isEmpty) return const <ScholarshipRecommendation>[];
    // Cap candidate list to 60 entries to keep prompt size, latency, and cost bounded.
    final candidates = scholarships.take(60).toList();
    final prompt = '''
You are ScholarBird's scholarship advisor. Select the top five matching entries only from SCHOLARSHIPS.

APPLICANT PROFILE:
${jsonEncode({
          'degree': profile.degree,
          'cgpa': profile.cgpa,
          'country': profile.country,
          'skills': profile.skills,
          'preferredStudyCountries': profile.preferredStudyCountries,
          'academicBackground': profile.academicBackground,
        })}

SCHOLARSHIPS:
${jsonEncode(candidates.map((s) => s.toAiPromptMap()).toList())}

Return JSON only: an array of at most five objects with scholarshipName, matchProbability, and reason.
''';
    final raw = await _generate(prompt, responseMimeType: 'application/json');
    final cleaned = raw
        .trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final decoded = jsonDecode(cleaned);
    if (decoded is! List) {
      throw const AppException(
          'Gemini returned an invalid recommendation list.');
    }
    return decoded
        .whereType<Map>()
        .map((e) =>
            ScholarshipRecommendation.fromJson(Map<String, dynamic>.from(e)))
        .where((r) =>
            r.scholarshipName.isNotEmpty &&
            r.matchProbability.isNotEmpty &&
            r.reason.isNotEmpty)
        .take(5)
        .toList();
  }

  @override
  Future<String> generateRaw(String prompt) => _generate(prompt);

  @override
  Future<String> generateRawWithSystem(
    String prompt, {
    String? systemInstruction,
  }) =>
      _generate(prompt, systemInstruction: systemInstruction);

  @override
  Future<String> generateFromImage({
    required String prompt,
    required List<int> imageBytes,
    String mimeType = 'image/jpeg',
    String? responseMimeType,
  }) {
    if (imageBytes.isEmpty) {
      throw const ValidationFailure('Notice image cannot be empty.');
    }
    return _generate(
      prompt,
      imageBytes: imageBytes,
      imageMimeType: mimeType,
      responseMimeType: responseMimeType,
    );
  }

  @override
  Stream<String> generateRawStream(String prompt) =>
      generateRawStreamWithSystem(prompt);

  @override
  Stream<String> generateRawStreamWithSystem(
    String prompt, {
    String? systemInstruction,
  }) async* {
    _totalRequests++;
    final sw = Stopwatch()..start();
    try {
      if (_testModel != null) {
        final effectivePrompt = (systemInstruction ?? '').trim().isEmpty
            ? prompt
            : '$systemInstruction\n\n$prompt';
        await for (final chunk in _testModel
            .generateContentStream([Content.text(effectivePrompt)])) {
          final t = chunk.text;
          if (t != null && t.isNotEmpty) yield t;
        }
        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _lastModel = 'test-model';
        return;
      }

      if (_rawProxyUrl.isNotEmpty) {
        final proxyUri = _resolveProxyUri()!;
        yield* _streamViaProxy(
          proxyUri,
          prompt,
          sw: sw,
          systemInstruction: systemInstruction,
        );
        return;
      }

      final devKey = _resolveDevApiKey();
      if (devKey != null) {
        final effectivePrompt = (systemInstruction ?? '').trim().isEmpty
            ? prompt
            : '$systemInstruction\n\n$prompt';
        yield* _streamWithDevKey(devKey, effectivePrompt, sw: sw);
        return;
      }

      if (_isDebugLocalhostWeb) {
        try {
          yield* _streamViaProxy(
            _defaultLocalDebugProxyUri,
            prompt,
            sw: sw,
            systemInstruction: systemInstruction,
          );
          return;
        } catch (err) {
          if (!_isLocalProxyUnreachable(err)) rethrow;
        }
      }

      throw const AppException(
        'ScholarBird AI proxy is not configured (GEMINI_PROXY_URL is missing). Configure the Cloudflare Worker proxy (`--dart-define=GEMINI_PROXY_URL=<worker-url>`) to enable AI features.',
      );
    } catch (err) {
      sw.stop();
      _failedRequests++;
      _lastLatencyMs = sw.elapsedMilliseconds;
      if (RetryHelper.isTransientError(err)) {
        _networkMonitor.markOffline(err);
      }
      rethrow;
    }
  }

  Future<String> _generate(
    String prompt, {
    String? systemInstruction,
    List<int>? imageBytes,
    String? imageMimeType,
    String? responseMimeType,
  }) async {
    _totalRequests++;
    final sw = Stopwatch()..start();
    final hasImage = imageBytes != null && imageBytes.isNotEmpty;
    final rawMime = (imageMimeType ?? '').trim();
    final resolvedMime = rawMime.isEmpty ? 'image/jpeg' : rawMime;
    try {
      if (_testModel != null) {
        final effectivePrompt = (systemInstruction ?? '').trim().isEmpty
            ? prompt
            : '$systemInstruction\n\n$prompt';
        final content = hasImage
            ? Content.multi(<Part>[
                TextPart(effectivePrompt),
                DataPart(resolvedMime, Uint8List.fromList(imageBytes)),
              ])
            : Content.text(effectivePrompt);
        final response = await _testModel.generateContent([content]);
        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _lastModel = 'test-model';
        return response.text ?? '';
      }

      if (_rawProxyUrl.isNotEmpty) {
        final proxyUri = _resolveProxyUri()!;
        return await _generateViaProxy(
          proxyUri,
          prompt,
          sw: sw,
          systemInstruction: systemInstruction,
          imageBytes: imageBytes,
          imageMimeType: resolvedMime,
          responseMimeType: responseMimeType,
        );
      }

      final devKey = _resolveDevApiKey();
      if (devKey != null) {
        final effectivePrompt = (systemInstruction ?? '').trim().isEmpty
            ? prompt
            : '$systemInstruction\n\n$prompt';
        return await _generateWithDevKey(
          devKey,
          effectivePrompt,
          sw: sw,
          imageBytes: imageBytes,
          imageMimeType: resolvedMime,
          responseMimeType: responseMimeType,
        );
      }

      if (_isDebugLocalhostWeb) {
        try {
          return await _generateViaProxy(
            _defaultLocalDebugProxyUri,
            prompt,
            sw: sw,
            systemInstruction: systemInstruction,
            imageBytes: imageBytes,
            imageMimeType: resolvedMime,
            responseMimeType: responseMimeType,
          );
        } catch (err) {
          if (!_isLocalProxyUnreachable(err)) rethrow;
        }
      }

      throw const AppException(
        'ScholarBird AI proxy is not configured (GEMINI_PROXY_URL is missing). Configure the Cloudflare Worker proxy (`--dart-define=GEMINI_PROXY_URL=<worker-url>`) to enable AI features.',
      );
    } catch (err) {
      sw.stop();
      _failedRequests++;
      _lastLatencyMs = sw.elapsedMilliseconds;
      if (RetryHelper.isTransientError(err)) {
        _networkMonitor.markOffline(err);
      }
      rethrow;
    }
  }

  Future<String> _requireIdToken({bool forceRefresh = false}) async {
    final token =
        (await _idTokenProvider?.call(forceRefresh: forceRefresh))?.trim() ??
            '';
    if (token.isEmpty) {
      throw const AppException(
        'Sign in to your ScholarBird account to use ScholarBird AI.',
      );
    }
    return token;
  }

  Future<T> _withSingle401Retry<T>({
    required Future<T> Function(String idToken) send,
    required int Function(T response) statusCodeOf,
    Future<void> Function(T response)? onBeforeRetry,
  }) async {
    var response = await send(await _requireIdToken(forceRefresh: false));
    // Retry at most once on HTTP 401 via forced Firebase ID token refresh;
    // never retry on 403, 429, 5xx, or upstream Gemini errors.
    if (statusCodeOf(response) == 401 && _idTokenProvider != null) {
      await onBeforeRetry?.call(response);
      response = await send(await _requireIdToken(forceRefresh: true));
    }
    return response;
  }

  bool _isRetryableTransportError(Object err) =>
      err is! AppException &&
      (err is TimeoutException || err is http.ClientException);

  Future<String> _generateViaProxy(
    Uri proxyUri,
    String prompt, {
    required Stopwatch sw,
    String? systemInstruction,
    List<int>? imageBytes,
    String imageMimeType = 'image/jpeg',
    String? responseMimeType,
  }) async {
    final trimmedSystem = (systemInstruction ?? '').trim();
    final bodyJson = jsonEncode(<String, dynamic>{
      'prompt': prompt,
      'stream': false,
      if (trimmedSystem.isNotEmpty) 'systemInstruction': trimmedSystem,
      if (_configuredModel.isNotEmpty) 'model': _configuredModel,
      if (responseMimeType != null) 'responseMimeType': responseMimeType,
      if (imageBytes != null && imageBytes.isNotEmpty) ...<String, dynamic>{
        'imageBase64': base64Encode(imageBytes),
        'imageMimeType': imageMimeType,
      },
    });

    const maxAttempts = 2;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final response = await _withSingle401Retry<http.Response>(
          send: (idToken) => _client
              .post(
                proxyUri,
                headers: <String, String>{
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $idToken',
                },
                body: bodyJson,
              )
              .timeout(requestTimeout),
          statusCodeOf: (r) => r.statusCode,
        );

        if (response.statusCode != 200) {
          throw _mapProxyHttpError(response.statusCode, response.body);
        }

        final decoded = _decodeJsonMap(response.body);
        final text = decoded?['text']?.toString() ?? '';
        if (text.trim().isEmpty) {
          throw const AppException('Gemini returned an empty response.');
        }

        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = (decoded?['latencyMs'] is num)
            ? (decoded!['latencyMs'] as num).toInt()
            : sw.elapsedMilliseconds;
        _lastModel = decoded?['model']?.toString() ??
            (_configuredModel.isNotEmpty
                ? _configuredModel
                : _defaultPrimaryModel);
        _networkMonitor.markOnline();
        return text;
      } catch (err) {
        if (attempt + 1 < maxAttempts && _isRetryableTransportError(err)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        rethrow;
      }
    }
    throw const AppException('Gemini request failed.');
  }

  Stream<String> _streamViaProxy(
    Uri proxyUri,
    String prompt, {
    required Stopwatch sw,
    String? systemInstruction,
  }) async* {
    final trimmedSystem = (systemInstruction ?? '').trim();
    final requestBody = jsonEncode(<String, dynamic>{
      'prompt': prompt,
      'stream': true,
      if (trimmedSystem.isNotEmpty) 'systemInstruction': trimmedSystem,
      if (_configuredModel.isNotEmpty) 'model': _configuredModel,
    });

    const maxAttempts = 2;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      var emittedAny = false;
      try {
        final streamed = await _withSingle401Retry<http.StreamedResponse>(
          send: (idToken) {
            final request = http.Request('POST', proxyUri)
              ..headers.addAll(<String, String>{
                'Content-Type': 'application/json',
                'Accept': 'text/event-stream',
                'Authorization': 'Bearer $idToken',
              })
              ..body = requestBody;
            return _client.send(request).timeout(requestTimeout);
          },
          statusCodeOf: (r) => r.statusCode,
          // Drain rejected 401 response before retrying so SSE output never duplicates.
          onBeforeRetry: (r) => r.stream.drain<void>().catchError((_) {}),
        );

        if (streamed.statusCode != 200) {
          final errBody = await streamed.stream.bytesToString();
          throw _mapProxyHttpError(streamed.statusCode, errBody);
        }

        final contentType =
            (streamed.headers['content-type'] ?? '').toLowerCase();
        if (!contentType.contains('text/event-stream')) {
          final rawBody = await streamed.stream.bytesToString();
          final decoded = _decodeJsonMap(rawBody);
          final text = decoded?['text']?.toString() ?? '';
          if (text.trim().isEmpty) {
            throw const AppException('Gemini returned an empty response.');
          }
          sw.stop();
          _successfulRequests++;
          _lastLatencyMs = sw.elapsedMilliseconds;
          _lastModel = decoded?['model']?.toString() ?? _defaultPrimaryModel;
          _networkMonitor.markOnline();
          yield text;
          return;
        }

        var seenDone = false;
        await for (final line in streamed.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          if (seenDone) continue;
          final trimmed = line.trim();
          if (trimmed.isEmpty || !trimmed.startsWith('data:')) continue;
          final data = trimmed.substring(5).trim();
          if (data.isEmpty) continue;
          if (data == '[DONE]') {
            seenDone = true;
            continue;
          }

          final decoded = _decodeJsonMap(data);
          if (decoded == null) continue;
          final streamErr = decoded['error']?.toString().trim() ?? '';
          if (streamErr.isNotEmpty) {
            throw AppException(streamErr);
          }
          final model = decoded['model']?.toString().trim();
          if (model != null && model.isNotEmpty) {
            _lastModel = model;
          }
          final chunkText =
              decoded['text']?.toString() ?? decoded['delta']?.toString() ?? '';
          if (chunkText.isNotEmpty) {
            emittedAny = true;
            yield chunkText;
          }
        }

        if (!emittedAny) {
          throw const AppException('Gemini returned an empty stream.');
        }

        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _lastModel ??= _configuredModel.isNotEmpty
            ? _configuredModel
            : _defaultPrimaryModel;
        _networkMonitor.markOnline();
        return;
      } catch (err) {
        if (!emittedAny &&
            attempt + 1 < maxAttempts &&
            _isRetryableTransportError(err)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        rethrow;
      }
    }
  }

  Map<String, dynamic>? _decodeJsonMap(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  AppException _mapProxyHttpError(int statusCode, String rawBody) {
    final decoded = _decodeJsonMap(rawBody);
    final serverMessage = decoded?['error']?.toString().trim() ?? '';
    switch (statusCode) {
      case 400:
        return AppException(
          serverMessage.isNotEmpty
              ? serverMessage
              : 'The AI request was rejected as invalid.',
        );
      case 401:
        return AppException(
          serverMessage.isNotEmpty
              ? serverMessage
              : 'Your session expired. Sign in again to continue using ScholarBird AI.',
        );
      case 403:
        return AppException(
          serverMessage.isNotEmpty
              ? serverMessage
              : 'ScholarBird Pro membership is required to access AI features.',
        );
      case 404:
        return AppException(
          serverMessage.isNotEmpty
              ? serverMessage
              : 'The configured AI endpoint or model could not be found.',
        );
      case 429:
        return AppException(
          serverMessage.isNotEmpty
              ? serverMessage
              : 'AI usage limit reached. Please wait a moment and try again.',
        );
      default:
        return AppException(
          serverMessage.isNotEmpty
              ? serverMessage
              : 'ScholarBird AI proxy returned HTTP $statusCode. Please try again shortly.',
        );
    }
  }

  Future<String> _generateWithDevKey(
    String apiKey,
    String prompt, {
    required Stopwatch sw,
    List<int>? imageBytes,
    String imageMimeType = 'image/jpeg',
    String? responseMimeType,
  }) async {
    Object? lastError;
    final candidates = _devModelList();
    final content = (imageBytes != null && imageBytes.isNotEmpty)
        ? Content.multi(<Part>[
            TextPart(prompt),
            DataPart(imageMimeType, Uint8List.fromList(imageBytes)),
          ])
        : Content.text(prompt);
    for (var i = 0; i < candidates.length; i++) {
      final modelId = candidates[i];
      try {
        final model = GenerativeModel(
          model: modelId,
          apiKey: apiKey,
          generationConfig: responseMimeType != null
              ? GenerationConfig(responseMimeType: responseMimeType)
              : null,
        );
        final response =
            await model.generateContent([content]).timeout(requestTimeout);
        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _lastModel = modelId;
        _networkMonitor.markOnline();
        return response.text ?? '';
      } catch (err) {
        lastError = err;
        final hasNext = i + 1 < candidates.length;
        if (!hasNext || !isModelCompatibilityError(err)) {
          rethrow;
        }
      }
    }
    throw lastError ?? const AppException('Gemini request failed.');
  }

  Stream<String> _streamWithDevKey(
    String apiKey,
    String prompt, {
    required Stopwatch sw,
  }) async* {
    Object? lastError;
    final candidates = _devModelList();
    for (var i = 0; i < candidates.length; i++) {
      final modelId = candidates[i];
      var emittedAny = false;
      try {
        final model = GenerativeModel(model: modelId, apiKey: apiKey);
        await for (final chunk in model.generateContentStream(
            [Content.text(prompt)]).timeout(requestTimeout)) {
          final t = chunk.text;
          if (t != null && t.isNotEmpty) {
            emittedAny = true;
            yield t;
          }
        }
        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _lastModel = modelId;
        _networkMonitor.markOnline();
        return;
      } catch (err) {
        lastError = err;
        final hasNext = i + 1 < candidates.length;
        if (emittedAny || !hasNext || !isModelCompatibilityError(err)) {
          rethrow;
        }
      }
    }
    throw lastError ?? const AppException('Gemini stream failed.');
  }
}
