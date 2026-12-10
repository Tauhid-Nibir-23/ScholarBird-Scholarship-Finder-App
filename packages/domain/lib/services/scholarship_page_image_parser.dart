import 'dart:convert';

/// Pure-Dart utility that validates external webpage URLs against SSRF targets
/// and extracts ranked hero/campus photo URLs from scholarship HTML pages.
class ScholarshipPageImageParser {
  ScholarshipPageImageParser._();

  static const _blockedHostSuffixes = <String>[
    '.localhost',
    '.local',
    '.internal',
    '.arpa',
    '.home.arpa',
    '.localdomain',
  ];

  static final RegExp _rejectedSegmentPattern = RegExp(
    r'(^|[-_/.])(logo|logos|favicon|icon|icons|sprite|sprites|flag|flags|avatar|avatars|badge|badges|crest|seal|spacer|pixel|1x1|blank|placeholder|spinner|loading|button|gravatar|emoji|ads?|doubleclick|googlesyndication)([-_/.]|\d|$)',
    caseSensitive: false,
  );

  static final RegExp _positiveHintPattern = RegExp(
    r'\b(campus|university|college|scholarship|hero|featured|building|hall|library|student|students|fellowship|grant|award|quad|gate|aerial|courtyard)\b',
    caseSensitive: false,
  );

  static final RegExp _tagAttrPattern = RegExp(
    r'''([a-zA-Z_:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))''',
  );

  static final RegExp _jsonLdScriptPattern = RegExp(
    r'''<script\b[^>]*type\s*=\s*["']application/ld\+json["'][^>]*>([\s\S]*?)</script>''',
    caseSensitive: false,
  );

  /// Prepends `https://` to schemeless domain strings like `si.se/scholarships`.
  static String normalizePublicHttpUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(trimmed)) {
      return trimmed;
    }
    if (RegExp(r'^[a-z0-9][a-z0-9.-]*\.[a-z]{2,}(?:[/:?#].*)?$',
            caseSensitive: false)
        .hasMatch(trimmed)) {
      return 'https://$trimmed';
    }
    return trimmed;
  }

  /// Returns `true` when [rawUrl] is a public `http`/`https` URL without private
  /// network/loopback/metadata targets or embedded credentials.
  static bool isSafePublicHttpUrl(String rawUrl) {
    final normalized = normalizePublicHttpUrl(rawUrl);
    if (normalized.isEmpty || normalized.length > 2048) return false;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    return !_isDisallowedHost(uri.host);
  }

  /// Resolves [rawUrl] against [baseUrl] when [rawUrl] is a valid public HTTP URL.
  static String? validateAndNormalizePublicHttpUrl(String rawUrl) {
    final normalized = normalizePublicHttpUrl(rawUrl);
    if (!isSafePublicHttpUrl(normalized)) return null;
    return Uri.tryParse(normalized)?.toString();
  }

  /// Filters out non-public URLs, SVG/ICO/GIF graphics, and icon/logo assets.
  static bool isRejectedCandidateUrl(String url, {String hintText = ''}) {
    if (!isSafePublicHttpUrl(url)) return true;
    final uri = Uri.tryParse(url);
    if (uri == null) return true;
    final pathLower = uri.path.toLowerCase();
    if (pathLower.endsWith('.svg') ||
        pathLower.endsWith('.ico') ||
        pathLower.endsWith('.gif')) {
      return true;
    }
    final check =
        '$pathLower ${uri.query.toLowerCase()} ${hintText.toLowerCase()}';
    return _rejectedSegmentPattern.hasMatch(check);
  }

  /// Extracts up to 8 ranked candidate photo URLs from an HTML page [html].
  static List<String> extractCandidateImageUrls(String html, String baseUrl) {
    if (html.trim().isEmpty || !isSafePublicHttpUrl(baseUrl)) {
      return const <String>[];
    }

    var effectiveBase = Uri.parse(normalizePublicHttpUrl(baseUrl));
    final baseMatch =
        RegExp(r'<base\b[^>]*>', caseSensitive: false).firstMatch(html);
    if (baseMatch != null) {
      final baseAttrs = _parseTagAttributes(baseMatch.group(0)!);
      final baseHref = baseAttrs['href'] ?? '';
      final resolvedBase = _resolveAgainst(baseHref, effectiveBase);
      if (resolvedBase != null &&
          isSafePublicHttpUrl(resolvedBase.toString())) {
        effectiveBase = resolvedBase;
      }
    }

    final scored = <String, int>{};
    void addCandidate(String rawUrl, int score, {String hintText = ''}) {
      final resolved = _resolveAgainst(rawUrl, effectiveBase);
      if (resolved == null) return;
      final urlStr = resolved.toString();
      if (isRejectedCandidateUrl(urlStr, hintText: hintText)) return;
      final existing = scored[urlStr] ?? -1;
      if (score > existing) {
        scored[urlStr] = score;
      }
    }

    for (final match
        in RegExp(r'<meta\b[^>]*>', caseSensitive: false).allMatches(html)) {
      final attrs = _parseTagAttributes(match.group(0)!);
      final key =
          (attrs['property'] ?? attrs['name'] ?? attrs['itemprop'] ?? '')
              .toLowerCase();
      final content = attrs['content'] ?? '';
      if (content.isEmpty) continue;
      if (key == 'og:image' ||
          key == 'og:image:secure_url' ||
          key == 'og:image:url') {
        addCandidate(content, 120);
      } else if (key == 'twitter:image' || key == 'twitter:image:src') {
        addCandidate(content, 105);
      } else if (key == 'image' || key == 'thumbnail') {
        addCandidate(content, 85);
      }
    }

    for (final match
        in RegExp(r'<link\b[^>]*>', caseSensitive: false).allMatches(html)) {
      final attrs = _parseTagAttributes(match.group(0)!);
      final rel = (attrs['rel'] ?? '').toLowerCase();
      final asAttr = (attrs['as'] ?? '').toLowerCase();
      final href = attrs['href'] ?? '';
      if (href.isNotEmpty &&
          (rel == 'image_src' || (rel == 'preload' && asAttr == 'image'))) {
        addCandidate(href, 90);
      }
    }

    for (final match in _jsonLdScriptPattern.allMatches(html)) {
      final rawJson = match.group(1);
      if (rawJson == null || rawJson.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(rawJson);
        final found = <String>[];
        _collectJsonLdImages(decoded, found);
        for (final rawImg in found) {
          addCandidate(rawImg, 110);
        }
      } catch (_) {
        // Ignore malformed JSON-LD blocks on third-party websites.
      }
    }

    final imgMatches =
        RegExp(r'<img\b[^>]*>', caseSensitive: false).allMatches(html).take(80);
    for (final match in imgMatches) {
      final attrs = _parseTagAttributes(match.group(0)!);
      final rawSrc = attrs['data-src'] ??
          attrs['data-lazy-src'] ??
          attrs['data-original'] ??
          _pickLargestFromSrcset(attrs['srcset'] ?? '') ??
          attrs['src'] ??
          '';
      if (rawSrc.isEmpty) continue;
      final width = int.tryParse(attrs['width'] ?? '');
      final height = int.tryParse(attrs['height'] ?? '');
      if ((width != null && width > 0 && width < 140) ||
          (height != null && height > 0 && height < 100)) {
        continue;
      }
      final hint =
          '${attrs['alt'] ?? ''} ${attrs['class'] ?? ''} ${attrs['id'] ?? ''}';
      var score = 60;
      if (width != null && width >= 400) score += 25;
      if (_positiveHintPattern.hasMatch('$hint $rawSrc')) score += 20;
      addCandidate(rawSrc, score, hintText: hint);
    }

    final entries = scored.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(8).map((e) => e.key).toList(growable: false);
  }

  static bool _isDisallowedHost(String rawHost) {
    final host =
        rawHost.trim().toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
    if (host.isEmpty) return true;
    if (host == 'localhost' ||
        host == 'metadata' ||
        host == 'metadata.google.internal') {
      return true;
    }
    for (final suffix in _blockedHostSuffixes) {
      if (host.endsWith(suffix)) return true;
    }
    if (RegExp(r'^\d+$').hasMatch(host) ||
        RegExp(r'^0x[0-9a-f]+$', caseSensitive: false).hasMatch(host)) {
      return true;
    }
    if (host.contains(':')) {
      return true; // Reject literal IPv6 targets (::1, fe80::, ::ffff:, etc.).
    }
    if (!host.contains('.')) return true;
    return _isDisallowedIpv4(host);
  }

  static bool _isDisallowedIpv4(String host) {
    final parts = host.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      if (!RegExp(r'^\d{1,3}$').hasMatch(part)) return false;
      if (part.length > 1 && part.startsWith('0')) return true;
      final n = int.tryParse(part);
      if (n == null || n < 0 || n > 255) return false;
      octets.add(n);
    }
    final a = octets[0];
    final b = octets[1];
    if (a == 0 || a == 10 || a == 127) return true;
    if (a == 169 && b == 254) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
    if (a == 100 && b >= 64 && b <= 127) return true;
    if (a >= 224) return true;
    return false;
  }

  static Map<String, String> _parseTagAttributes(String tagSource) {
    final attrs = <String, String>{};
    for (final match in _tagAttrPattern.allMatches(tagSource)) {
      final key = (match.group(1) ?? '').toLowerCase();
      final value = _decodeHtmlEntities(
        match.group(2) ?? match.group(3) ?? match.group(4) ?? '',
      );
      if (key.isNotEmpty && !attrs.containsKey(key)) {
        attrs[key] = value;
      }
    }
    return attrs;
  }

  static String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&AMP;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  static Uri? _resolveAgainst(String rawUrl, Uri baseUri) {
    final cleaned = _decodeHtmlEntities(rawUrl);
    if (cleaned.isEmpty ||
        cleaned.startsWith('data:') ||
        cleaned.startsWith('javascript:')) {
      return null;
    }
    final parsed = Uri.tryParse(cleaned);
    if (parsed == null) return null;
    if (parsed.hasScheme) return parsed;
    return baseUri.resolveUri(parsed);
  }

  static String? _pickLargestFromSrcset(String srcset) {
    if (srcset.trim().isEmpty) return null;
    String? bestUrl;
    var bestWidth = -1;
    for (final rawEntry in srcset.split(',')) {
      final parts = rawEntry.trim().split(RegExp(r'\s+'));
      if (parts.isEmpty || parts.first.isEmpty) continue;
      var width = 0;
      if (parts.length > 1) {
        final wMatch =
            RegExp(r'^(\d+)w$', caseSensitive: false).firstMatch(parts[1]);
        final xMatch = RegExp(r'^(\d+(?:\.\d+)?)x$', caseSensitive: false)
            .firstMatch(parts[1]);
        if (wMatch != null) {
          width = int.tryParse(wMatch.group(1)!) ?? 0;
        } else if (xMatch != null) {
          final density = double.tryParse(xMatch.group(1)!) ?? 1;
          width = (density * 400).round();
        }
      }
      if (bestUrl == null || width > bestWidth) {
        bestUrl = parts.first;
        bestWidth = width;
      }
    }
    return bestUrl;
  }

  static void _collectJsonLdImages(dynamic node, List<String> out) {
    if (node == null) return;
    if (node is String) {
      out.add(node);
      return;
    }
    if (node is List) {
      for (final item in node) {
        _collectJsonLdImages(item, out);
      }
      return;
    }
    if (node is Map) {
      if (node.containsKey('image')) _collectJsonLdImages(node['image'], out);
      if (node.containsKey('thumbnailUrl'))
        _collectJsonLdImages(node['thumbnailUrl'], out);
      if (!node.containsKey('image') &&
          !node.containsKey('thumbnailUrl') &&
          node['url'] is String) {
        out.add(node['url'] as String);
      }
    }
  }
}
