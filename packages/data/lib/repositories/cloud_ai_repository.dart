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
class CloudAiRepository implements AiRepository, MultimodalAiRepository {
  CloudAiRepository({
    required FunctionsGateway functionsGateway,
    GenerativeModel? testModel,
    NetworkStatusMonitor? networkMonitor,
    http.Client? httpClient,
    String? geminiProxyUrl,
    String? geminiModel,
    AiIdTokenProvider? idTokenProvider,
    bool? releaseModeOverrideForTesting,
    this.requestTimeout = const Duration(seconds: 45),
  })  : _functionsGateway = functionsGateway,
        _testModel = testModel,
        _networkMonitor = networkMonitor ?? NetworkStatusMonitor.shared,
        _httpClient = httpClient,
        _geminiProxyUrl = geminiProxyUrl,
        _geminiModel = geminiModel,
        _idTokenProvider = idTokenProvider,
        _releaseModeOverrideForTesting = releaseModeOverrideForTesting;

  final FunctionsGateway _functionsGateway;
  final GenerativeModel? _testModel;
  final NetworkStatusMonitor _networkMonitor;
  final http.Client? _httpClient;
  final String? _geminiProxyUrl;
  final String? _geminiModel;
  final AiIdTokenProvider? _idTokenProvider;
  final bool? _releaseModeOverrideForTesting;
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

  static const List<String> _defaultModelCandidates = <String>[
    'gemini-3.5-flash',
    'gemini-3.8-flash',
    'gemini-3.8-flash-lite',
  ];

  int _totalRequests = 0;
  int _successfulRequests = 0;
  int _failedRequests = 0;
  int? _lastLatencyMs;
  String? _lastModel;

  bool get _isReleaseMode => _releaseModeOverrideForTesting ?? kReleaseMode;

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
    if (_isReleaseMode) {
      // Release builds must use GEMINI_PROXY_URL and must not fall back to the
      // unavailable Firebase aiGenerate callable on Spark.
      return false;
    }
    try {
      final res = await RetryHelper.runWithTimeout(
        () => _functionsGateway.call(
          'aiGenerate',
          parameters: const <String, dynamic>{'action': 'status'},
        ),
        timeout: const Duration(seconds: 12),
        maxAttempts: 2,
      );
      _networkMonitor.markOnline();
      return res['configured'] == true;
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
  Stream<String> generateRawStream(String prompt) async* {
    _totalRequests++;
    final sw = Stopwatch()..start();
    try {
      if (_testModel != null) {
        await for (final chunk
            in _testModel.generateContentStream([Content.text(prompt)])) {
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
        yield* _streamViaProxy(proxyUri, prompt, sw: sw);
        return;
      }

      final devKey = _resolveDevApiKey();
      if (devKey != null) {
        yield* _streamWithDevKey(devKey, prompt, sw: sw);
        return;
      }

      if (_isReleaseMode) {
        throw const AppException(
          'ScholarBird AI proxy is not configured (GEMINI_PROXY_URL is missing). Configure the Cloudflare Worker proxy to enable AI features.',
        );
      }

      final text = await _callDebugFunctionsGateway(prompt, sw: sw);
      if (text.isNotEmpty) yield text;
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
        final content = hasImage
            ? Content.multi(<Part>[
                TextPart(prompt),
                DataPart(resolvedMime, Uint8List.fromList(imageBytes)),
              ])
            : Content.text(prompt);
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
          imageBytes: imageBytes,
          imageMimeType: resolvedMime,
          responseMimeType: responseMimeType,
        );
      }

      final devKey = _resolveDevApiKey();
      if (devKey != null) {
        return await _generateWithDevKey(
          devKey,
          prompt,
          sw: sw,
          imageBytes: imageBytes,
          imageMimeType: resolvedMime,
          responseMimeType: responseMimeType,
        );
      }

      if (_isReleaseMode) {
        throw const AppException(
          'ScholarBird AI proxy is not configured (GEMINI_PROXY_URL is missing). Configure the Cloudflare Worker proxy to enable AI features.',
        );
      }

      return await _callDebugFunctionsGateway(
        prompt,
        sw: sw,
        imageBytes: imageBytes,
        imageMimeType: resolvedMime,
        responseMimeType: responseMimeType,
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

  Future<String> _generateViaProxy(
    Uri proxyUri,
    String prompt, {
    required Stopwatch sw,
    List<int>? imageBytes,
    String imageMimeType = 'image/jpeg',
    String? responseMimeType,
  }) async {
    final bodyJson = jsonEncode(<String, dynamic>{
      'prompt': prompt,
      'stream': false,
      if (_configuredModel.isNotEmpty) 'model': _configuredModel,
      if (responseMimeType != null) 'responseMimeType': responseMimeType,
      if (imageBytes != null && imageBytes.isNotEmpty) ...<String, dynamic>{
        'imageBase64': base64Encode(imageBytes),
        'imageMimeType': imageMimeType,
      },
    });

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
        (_configuredModel.isNotEmpty ? _configuredModel : 'gemini-3.8-flash');
    _networkMonitor.markOnline();
    return text;
  }

  Stream<String> _streamViaProxy(
    Uri proxyUri,
    String prompt, {
    required Stopwatch sw,
  }) async* {
    final requestBody = jsonEncode(<String, dynamic>{
      'prompt': prompt,
      'stream': true,
      if (_configuredModel.isNotEmpty) 'model': _configuredModel,
    });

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

    final contentType = (streamed.headers['content-type'] ?? '').toLowerCase();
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
      _lastModel = decoded?['model']?.toString() ?? 'gemini-3.8-flash';
      _networkMonitor.markOnline();
      yield text;
      return;
    }

    var emittedAny = false;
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
    _lastModel ??=
        _configuredModel.isNotEmpty ? _configuredModel : 'gemini-3.8-flash';
    _networkMonitor.markOnline();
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

  Future<String> _callDebugFunctionsGateway(
    String prompt, {
    required Stopwatch sw,
    List<int>? imageBytes,
    String imageMimeType = 'image/jpeg',
    String? responseMimeType,
  }) async {
    final res = await RetryHelper.runWithTimeout(
      () => _functionsGateway.call(
        'aiGenerate',
        parameters: <String, dynamic>{
          'prompt': prompt,
          if (responseMimeType != null) 'responseMimeType': responseMimeType,
          if (imageBytes != null && imageBytes.isNotEmpty) ...<String, dynamic>{
            'imageBase64': base64Encode(imageBytes),
            'imageMimeType': imageMimeType,
          },
        },
      ),
      timeout: requestTimeout,
      maxAttempts: 2,
    );
    sw.stop();
    _successfulRequests++;
    _lastLatencyMs = (res['latencyMs'] is num)
        ? (res['latencyMs'] as num).toInt()
        : sw.elapsedMilliseconds;
    _lastModel = res['model']?.toString();
    _networkMonitor.markOnline();
    return (res['text'] ?? '').toString();
  }
}
