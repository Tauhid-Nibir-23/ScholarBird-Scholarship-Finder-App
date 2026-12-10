import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import '../../models/scholarship.dart';
import '../../models/scholarship_recommendation.dart';
import '../../models/user_profile.dart';
import '../../services/admin_cloud_functions.dart';

/// Signature for invoking the server-side `aiGenerate` Cloud Function proxy.
typedef AiFunctionCaller = Future<Map<String, dynamic>> Function(
  String name, {
  Map<String, dynamic>? parameters,
});

/// Thin Gemini transport used by every AI Hub feature.
///
/// Production builds route requests through the authenticated Firebase Cloud
/// Function `aiGenerate` so no Gemini API key is ever bundled into mobile,
/// web, or desktop client assets. Tests can inject a [GenerativeModel] or a
/// custom [functionCaller]; local development can optionally pass
/// `--dart-define=GEMINI_API_KEY=...` (never bundled in assets).
class GeminiService {
  GeminiService({
    GenerativeModel? model,
    AiFunctionCaller? functionCaller,
  })  : _model = model,
        _functionCaller = functionCaller;

  final GenerativeModel? _model;
  final AiFunctionCaller? _functionCaller;

  static const String _devGeminiApiKey =
      String.fromEnvironment('GEMINI_API_KEY');
  static const String _devGoogleApiKey =
      String.fromEnvironment('GOOGLE_API_KEY');

  /// Probes whether the server-side `aiGenerate` Cloud Function has a configured
  /// Gemini API key (or a local `--dart-define` dev key is present).
  Future<bool> isConfigured() async {
    if (_model != null || _resolveDevApiKey() != null) return true;
    try {
      final caller = _functionCaller ?? AdminCloudFunctions.instance.call;
      final res = await caller(
        'aiGenerate',
        parameters: const <String, dynamic>{'action': 'status'},
      );
      return res['configured'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Returns the top five matching scholarships for the supplied user.
  Future<List<ScholarshipRecommendation>> getScholarshipRecommendations(
    UserProfile user,
    List<Scholarship> scholarships,
  ) async {
    if (scholarships.isEmpty) return <ScholarshipRecommendation>[];

    final text = await _request<String>(
      prompt: _recommendationPrompt(user, scholarships),
      responseMimeType: 'application/json',
      parser: (raw) => raw ?? '',
      busyMessage: 'Gemini is temporarily busy. Please try again in a moment.',
    );
    return _parseRecommendations(text);
  }

  /// Sends an arbitrary prompt and returns the raw response text.
  ///
  /// Used by AI Hub features (SOP generator, profile analysis, chat) that
  /// need Gemini's natural language output but apply their own parsing.
  Future<String> generateRaw(
    String prompt, {
    String busyMessage =
        'Gemini is temporarily busy. Please try again in a moment.',
    String defaultErrorMessage = 'Gemini could not complete the request.',
  }) =>
      _request<String>(
        prompt: prompt,
        parser: (text) => text ?? '',
        busyMessage: busyMessage,
        defaultErrorMessage: defaultErrorMessage,
      );

  /// Sends an arbitrary prompt and returns a stream of incremental text
  /// chunks as Gemini produces them.
  Stream<String> generateRawStream(
    String prompt, {
    String busyMessage =
        'Gemini is temporarily busy. Please try again in a moment.',
    String defaultErrorMessage = 'Gemini could not complete the request.',
  }) =>
      _stream(prompt, busyMessage, defaultErrorMessage);

  String? _resolveDevApiKey() {
    if (kReleaseMode) return null;
    final key =
        (_devGeminiApiKey.isNotEmpty ? _devGeminiApiKey : _devGoogleApiKey)
            .trim();
    if (key.isEmpty || key == 'YOUR_KEY') return null;
    return key;
  }

  /// Resolves local direct models ONLY when an explicit test [model] or
  /// non-bundled `--dart-define` developer key was provided.
  List<GenerativeModel>? _resolveLocalModels({bool jsonMode = true}) {
    final injected = _model;
    if (injected != null) return <GenerativeModel>[injected];
    final apiKey = _resolveDevApiKey();
    if (apiKey == null) return null;
    return <GenerativeModel>[
      jsonMode
          ? _createModel('gemini-3.5-flash-lite', apiKey)
          : _createStreamingModel('gemini-3.5-flash-lite', apiKey),
      jsonMode
          ? _createModel('gemini-3.1-flash-lite', apiKey)
          : _createStreamingModel('gemini-3.1-flash-lite', apiKey),
      jsonMode
          ? _createModel('gemini-3.5-flash', apiKey)
          : _createStreamingModel('gemini-3.5-flash', apiKey),
    ];
  }

  /// Shared transport used by every AI Hub feature.
  Future<T> _request<T>({
    required String prompt,
    required T Function(String?) parser,
    required String busyMessage,
    String? responseMimeType,
    String defaultErrorMessage = 'Gemini could not complete the request.',
  }) async {
    final localModels = _resolveLocalModels(jsonMode: responseMimeType != null);
    if (localModels != null) {
      GenerativeAIException? lastError;
      for (final model in localModels) {
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            final response =
                await model.generateContent([Content.text(prompt)]);
            return parser(response.text);
          } on GenerativeAIException catch (error) {
            lastError = error;
            if (!_isTemporaryUnavailable(error) || attempt == 1) break;
            await Future<void>.delayed(Duration(seconds: attempt + 1));
          } on FormatException catch (error) {
            throw GeminiRequestException(
                'Gemini returned an unreadable response: ${error.message}');
          }
        }
      }

      if (lastError != null && _isTemporaryUnavailable(lastError)) {
        throw GeminiRequestException(busyMessage);
      }
      throw GeminiRequestException(
        '$defaultErrorMessage ${lastError?.message ?? 'Unknown error'}',
      );
    }

    // Primary path: authenticated Cloud Function proxy (`aiGenerate`).
    final caller = _functionCaller ?? AdminCloudFunctions.instance.call;
    try {
      final result = await caller(
        'aiGenerate',
        parameters: <String, dynamic>{
          'prompt': prompt,
          if (responseMimeType != null) 'responseMimeType': responseMimeType,
        },
      );
      final text = result['text']?.toString();
      return parser(text);
    } on FirebaseFunctionsException catch (error) {
      if (error.code == 'failed-precondition') {
        throw GeminiConfigurationException(
          error.message ??
              'Gemini AI is not configured on the server. Contact an administrator.',
        );
      }
      if (error.code == 'unavailable' || error.code == 'resource-exhausted') {
        throw GeminiRequestException(busyMessage);
      }
      if (error.code == 'unauthenticated') {
        throw const GeminiRequestException(
          'Please sign in to use ScholarBird AI features.',
        );
      }
      throw GeminiRequestException(
        '$defaultErrorMessage ${error.message ?? error.code}',
      );
    } on FormatException catch (error) {
      throw GeminiRequestException(
          'Gemini returned an unreadable response: ${error.message}');
    } catch (error) {
      throw GeminiRequestException('$defaultErrorMessage $error');
    }
  }

  GenerativeModel _createModel(String modelName, String apiKey) =>
      GenerativeModel(
        model: modelName,
        apiKey: apiKey,
        generationConfig:
            GenerationConfig(responseMimeType: 'application/json'),
      );

  GenerativeModel _createStreamingModel(String modelName, String apiKey) =>
      GenerativeModel(model: modelName, apiKey: apiKey);

  /// Streaming transport that mirrors [_request].
  Stream<String> _stream(
    String prompt,
    String busyMessage,
    String defaultErrorMessage,
  ) async* {
    final streamingModels = _resolveLocalModels(jsonMode: false);
    if (streamingModels != null) {
      GenerativeAIException? lastError;
      for (final model in streamingModels) {
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            final stream = model.generateContentStream([Content.text(prompt)]);
            await for (final chunk in stream) {
              final text = chunk.text;
              if (text != null && text.isNotEmpty) {
                yield text;
              }
            }
            return;
          } on GenerativeAIException catch (error) {
            lastError = error;
            if (!_isTemporaryUnavailable(error) || attempt == 1) break;
            await Future<void>.delayed(Duration(seconds: attempt + 1));
          }
        }
      }

      if (lastError != null && _isTemporaryUnavailable(lastError)) {
        throw GeminiRequestException(busyMessage);
      }
      throw GeminiRequestException(
        '$defaultErrorMessage ${lastError?.message ?? 'Unknown error'}',
      );
    }

    final fullText = await _request<String>(
      prompt: prompt,
      parser: (text) => text ?? '',
      busyMessage: busyMessage,
      defaultErrorMessage: defaultErrorMessage,
    );
    if (fullText.isNotEmpty) {
      yield fullText;
    }
  }

  bool _isTemporaryUnavailable(GenerativeAIException error) {
    final message = error.message.toLowerCase();
    return message.contains('503') ||
        message.contains('unavailable') ||
        message.contains('high demand');
  }

  String _recommendationPrompt(
          UserProfile user, List<Scholarship> scholarships) =>
      '''
You are ScholarBird's scholarship advisor. Select the top five matching entries only from SCHOLARSHIPS. Use the applicant profile and scholarship eligibility. Do not invent scholarships or requirements.

APPLICANT PROFILE:
${jsonEncode({
            'degree': user.degree,
            'cgpa': user.cgpa,
            'country': user.country,
            'skills': user.skills,
            'preferredStudyCountries': user.preferredStudyCountries,
            'academicBackground': user.academicBackground,
          })}

SCHOLARSHIPS:
${jsonEncode(scholarships.map((item) => item.toGeminiMap()).toList())}

Return JSON only: an array of at most five objects. Every object must have exactly scholarshipName, matchProbability (for example "92%"), and reason. Keep each reason concise.
''';

  List<ScholarshipRecommendation> _parseRecommendations(String? responseText) {
    if (responseText == null || responseText.trim().isEmpty) {
      throw const GeminiRequestException('Gemini returned no recommendations.');
    }
    final cleaned = responseText
        .trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final decoded = jsonDecode(cleaned);
    if (decoded is! List) throw const FormatException('Expected a JSON array.');
    return decoded
        .whereType<Map>()
        .map((item) =>
            ScholarshipRecommendation.fromJson(Map<String, dynamic>.from(item)))
        .where((item) =>
            item.scholarshipName.isNotEmpty &&
            item.matchProbability.isNotEmpty &&
            item.reason.isNotEmpty)
        .take(5)
        .toList();
  }
}

class GeminiConfigurationException implements Exception {
  const GeminiConfigurationException(this.message);
  final String message;
  @override
  String toString() => message;
}

class GeminiRequestException implements Exception {
  const GeminiRequestException(this.message);
  final String message;
  @override
  String toString() => message;
}
