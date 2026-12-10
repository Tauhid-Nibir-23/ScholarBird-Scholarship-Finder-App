import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'cloud_ai_repository.dart';

/// Resolves a university/scholarship thumbnail image URL by visiting the
/// official webpage (via Worker proxy when configured, or direct HTTP) and
/// falling back to CORS-safe Wikimedia campus photo lookups when needed.
class HttpScholarshipThumbnailResolver implements ScholarshipThumbnailResolver {
  HttpScholarshipThumbnailResolver({
    http.Client? httpClient,
    String? geminiProxyUrl,
    AiIdTokenProvider? idTokenProvider,
    bool? releaseModeOverrideForTesting,
    bool? debugLocalhostWebOverrideForTesting,
    this.requestTimeout = const Duration(seconds: 10),
  })  : _httpClient = httpClient,
        _geminiProxyUrl = geminiProxyUrl,
        _idTokenProvider = idTokenProvider,
        _releaseModeOverrideForTesting = releaseModeOverrideForTesting,
        _debugLocalhostWebOverrideForTesting =
            debugLocalhostWebOverrideForTesting;

  final http.Client? _httpClient;
  final String? _geminiProxyUrl;
  final AiIdTokenProvider? _idTokenProvider;
  final bool? _releaseModeOverrideForTesting;
  final bool? _debugLocalhostWebOverrideForTesting;
  final Duration requestTimeout;

  http.Client? _ownedHttpClient;

  static const String _envAppEnv = String.fromEnvironment('APP_ENV');
  static const String _envGeminiProxyUrl =
      String.fromEnvironment('GEMINI_PROXY_URL');
  static final Uri _defaultLocalDebugProxyUri =
      Uri.parse('http://127.0.0.1:8787');

  http.Client get _client =>
      _httpClient ?? (_ownedHttpClient ??= http.Client());

  bool get _isReleaseMode => _releaseModeOverrideForTesting ?? kReleaseMode;

  String get _rawProxyUrl => (_geminiProxyUrl ?? _envGeminiProxyUrl).trim();

  bool get _isDebugLocalhostWeb =>
      _debugLocalhostWebOverrideForTesting ??
      (!_isReleaseMode &&
          kIsWeb &&
          _rawProxyUrl.isEmpty &&
          (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1'));

  Uri? _resolveProxyUri() {
    final raw = _rawProxyUrl;
    if (raw.isEmpty) {
      return _isDebugLocalhostWeb ? _defaultLocalDebugProxyUri : null;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasAuthority || uri.host.trim().isEmpty) {
      return null;
    }
    final isHttps = uri.scheme == 'https';
    final isExplicitLocalDevEnv =
        _envAppEnv.trim().toLowerCase() == 'development';
    final isLocalDevHttp = (!_isReleaseMode || isExplicitLocalDevEnv) &&
        uri.scheme == 'http' &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1');
    if (!isHttps && !isLocalDevHttp) return null;
    return uri;
  }

  @override
  Future<ResolvedScholarshipThumbnail?> resolveThumbnail({
    String? officialUrl,
    String? university,
    String? country,
    String? title,
  }) async {
    final normalizedUrl =
        ScholarshipPageImageParser.validateAndNormalizePublicHttpUrl(
      officialUrl ?? '',
    );
    final uni = (university ?? '').trim();
    final cty = (country ?? '').trim();
    final tit = (title ?? '').trim();

    if (normalizedUrl == null && uni.isEmpty && tit.isEmpty) {
      return null;
    }

    // 1. Server-side Worker / local dev proxy avoids third-party CORS blocks.
    final proxyResult = await _tryResolveViaProxy(
      officialUrl: normalizedUrl,
      university: uni,
      country: cty,
      title: tit,
    );
    if (proxyResult != null) return proxyResult;

    // 2. Direct HTTP webpage fetch (native on Mobile/Desktop & CORS-open pages).
    if (normalizedUrl != null) {
      final directResult = await _tryDirectPageFetch(normalizedUrl);
      if (directResult != null) return directResult;
    }

    // 3. CORS-native Wikimedia campus photo lookup (`origin=*`).
    return _tryWikimediaFallback(
      university: uni,
      country: cty,
      title: tit,
    );
  }

  Future<ResolvedScholarshipThumbnail?> _tryResolveViaProxy({
    String? officialUrl,
    required String university,
    required String country,
    required String title,
  }) async {
    final proxyUri = _resolveProxyUri();
    if (proxyUri == null) return null;
    final token = (await _idTokenProvider?.call())?.trim() ?? '';
    if (token.isEmpty) return null;

    try {
      final response = await _client
          .post(
            proxyUri,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(<String, dynamic>{
              'action': 'resolveThumbnail',
              if (officialUrl != null) 'url': officialUrl,
              if (university.isNotEmpty) 'university': university,
              if (country.isNotEmpty) 'country': country,
              if (title.isNotEmpty) 'title': title,
            }),
          )
          .timeout(requestTimeout);
      if (response.statusCode != 200 || response.body.trim().isEmpty) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      final imageUrl = (decoded['imageUrl'] ?? '').toString().trim();
      if (!ScholarshipPageImageParser.isSafePublicHttpUrl(imageUrl)) {
        return null;
      }
      final candidates = <String>[
        if (decoded['candidates'] is List)
          for (final item in decoded['candidates'] as List)
            if (ScholarshipPageImageParser.isSafePublicHttpUrl(item.toString()))
              item.toString(),
      ];
      return ResolvedScholarshipThumbnail(
        imageUrl: imageUrl,
        source: (decoded['source'] ?? 'webpage').toString(),
        candidates: candidates.isEmpty ? <String>[imageUrl] : candidates,
      );
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedScholarshipThumbnail?> _tryDirectPageFetch(
      String targetUrl) async {
    final lowerPath = Uri.tryParse(targetUrl)?.path.toLowerCase() ?? '';
    if ((lowerPath.endsWith('.jpg') ||
            lowerPath.endsWith('.jpeg') ||
            lowerPath.endsWith('.png') ||
            lowerPath.endsWith('.webp')) &&
        !ScholarshipPageImageParser.isRejectedCandidateUrl(targetUrl)) {
      return ResolvedScholarshipThumbnail(
        imageUrl: targetUrl,
        source: 'direct-image',
        candidates: <String>[targetUrl],
      );
    }

    try {
      final response = await _client.get(
        Uri.parse(targetUrl),
        headers: const <String, String>{
          'Accept': 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.5',
        },
      ).timeout(requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final ctype = (response.headers['content-type'] ?? '').toLowerCase();
      if (ctype.startsWith('image/')) {
        if (!ScholarshipPageImageParser.isRejectedCandidateUrl(targetUrl)) {
          return ResolvedScholarshipThumbnail(
            imageUrl: targetUrl,
            source: 'direct-image',
            candidates: <String>[targetUrl],
          );
        }
        return null;
      }
      if (ctype.isNotEmpty &&
          !ctype.contains('html') &&
          !ctype.contains('xhtml') &&
          !ctype.contains('text/plain')) {
        return null;
      }
      final finalUrl = response.request?.url.toString() ?? targetUrl;
      if (!ScholarshipPageImageParser.isSafePublicHttpUrl(finalUrl)) {
        return null;
      }
      final candidates = ScholarshipPageImageParser.extractCandidateImageUrls(
        response.body,
        finalUrl,
      );
      if (candidates.isEmpty) return null;
      return ResolvedScholarshipThumbnail(
        imageUrl: candidates.first,
        source: 'webpage',
        candidates: candidates,
      );
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedScholarshipThumbnail?> _tryWikimediaFallback({
    required String university,
    required String country,
    required String title,
  }) async {
    final queries = <String>[
      if (university.isNotEmpty && country.isNotEmpty) '$university $country',
      if (university.isNotEmpty) university,
      if (title.isNotEmpty) title,
    ];
    final seen = <String>{};

    for (final q in queries) {
      if (q.isEmpty || !seen.add(q)) continue;
      final apiUri =
          Uri.https('en.wikipedia.org', '/w/api.php', <String, String>{
        'action': 'query',
        'generator': 'search',
        'gsrsearch': q,
        'gsrlimit': '4',
        'prop': 'pageimages',
        'piprop': 'original|thumbnail',
        'pithumbsize': '1200',
        'format': 'json',
        'origin': '*',
      });
      try {
        final response = await _client.get(
          apiUri,
          headers: const <String, String>{'Accept': 'application/json'},
        ).timeout(requestTimeout);
        if (response.statusCode != 200) continue;
        final decoded = jsonDecode(response.body);
        if (decoded is! Map) continue;
        final query = decoded['query'];
        if (query is! Map) continue;
        final pages = query['pages'];
        if (pages is! Map) continue;

        final pageList = pages.values.whereType<Map>().toList()
          ..sort((a, b) {
            final ai = (a['index'] is num) ? (a['index'] as num).toInt() : 99;
            final bi = (b['index'] is num) ? (b['index'] as num).toInt() : 99;
            return ai.compareTo(bi);
          });

        for (final page in pageList) {
          final thumb = page['thumbnail'];
          final original = page['original'];
          final thumbSource =
              thumb is Map ? (thumb['source'] ?? '').toString().trim() : '';
          final origSource = original is Map
              ? (original['source'] ?? '').toString().trim()
              : '';
          final candidate = thumbSource.isNotEmpty ? thumbSource : origSource;
          final rawWidth = thumb is Map
              ? thumb['width']
              : (original is Map ? original['width'] : null);
          final width = rawWidth is num ? rawWidth.toInt() : 0;
          if (width > 0 && width < 220) continue;
          final pageTitle = (page['title'] ?? '').toString();
          if (candidate.isNotEmpty &&
              !ScholarshipPageImageParser.isRejectedCandidateUrl(
                candidate,
                hintText: pageTitle,
              )) {
            return ResolvedScholarshipThumbnail(
              imageUrl: candidate,
              source: 'wikimedia',
              candidates: <String>[candidate],
            );
          }
        }
      } catch (_) {
        // Try next query cleanly.
      }
    }
    return null;
  }
}
