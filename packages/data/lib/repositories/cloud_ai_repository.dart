import 'dart:convert';

import 'package:google_generative_ai/google_generative_ai.dart';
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

/// Repository routing all Gemini requests through the server-side `aiGenerate`
/// Cloud Function proxy (never bundling API keys inside client builds).
class CloudAiRepository implements AiRepository {
  CloudAiRepository({
    required FunctionsGateway functionsGateway,
    GenerativeModel? testModel,
    NetworkStatusMonitor? networkMonitor,
    this.requestTimeout = const Duration(seconds: 30),
  })  : _functionsGateway = functionsGateway,
        _testModel = testModel,
        _networkMonitor = networkMonitor ?? NetworkStatusMonitor.shared;

  final FunctionsGateway _functionsGateway;
  final GenerativeModel? _testModel;
  final NetworkStatusMonitor _networkMonitor;
  final Duration requestTimeout;

  int _totalRequests = 0;
  int _successfulRequests = 0;
  int _failedRequests = 0;
  int? _lastLatencyMs;
  String? _lastModel;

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
  Stream<String> generateRawStream(String prompt) async* {
    if (_testModel != null) {
      await for (final chunk
          in _testModel.generateContentStream([Content.text(prompt)])) {
        final t = chunk.text;
        if (t != null && t.isNotEmpty) yield t;
      }
      return;
    }
    final text = await _generate(prompt);
    if (text.isNotEmpty) yield text;
  }

  Future<String> _generate(
    String prompt, {
    String? responseMimeType,
  }) async {
    _totalRequests++;
    final sw = Stopwatch()..start();
    try {
      if (_testModel != null) {
        final response =
            await _testModel.generateContent([Content.text(prompt)]);
        sw.stop();
        _successfulRequests++;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _lastModel = 'test-model';
        return response.text ?? '';
      }
      final res = await RetryHelper.runWithTimeout(
        () => _functionsGateway.call(
          'aiGenerate',
          parameters: <String, dynamic>{
            'prompt': prompt,
            if (responseMimeType != null) 'responseMimeType': responseMimeType,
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
}
