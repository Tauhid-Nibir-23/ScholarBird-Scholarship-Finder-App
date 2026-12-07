import 'dart:convert';

/// Structured scholarship fields extracted by AI or heuristic parsing from a
/// university flyer, poster photo, or pasted announcement text.
class ExtractedScholarshipDraft {
  const ExtractedScholarshipDraft({
    this.title = '',
    this.university = '',
    this.country = '',
    this.degree = '',
    this.field = '',
    this.funding = '',
    this.amount = '',
    this.deadline = '',
    this.officialUrl = '',
    this.description = '',
    this.eligibility = const <String>[],
    this.benefits = const <String>[],
    this.documents = const <String>[],
    this.minCgpa,
    this.ieltsRequired = false,
    this.researchRequired = false,
  });

  final String title;
  final String university;
  final String country;
  final String degree;
  final String field;
  final String funding;
  final String amount;
  final String deadline;
  final String officialUrl;
  final String description;
  final List<String> eligibility;
  final List<String> benefits;
  final List<String> documents;
  final double? minCgpa;
  final bool ieltsRequired;
  final bool researchRequired;

  bool get hasMeaningfulContent =>
      title.trim().isNotEmpty ||
      university.trim().isNotEmpty ||
      country.trim().isNotEmpty ||
      description.trim().isNotEmpty;
}

/// Prompt builders and resilient parsers for AI camera/poster scholarship
/// extraction.
class ScholarshipFlyerParser {
  const ScholarshipFlyerParser._();

  static const String _schemaInstructions = '''
Extract scholarship details strictly visible in the notice and return ONLY a single valid JSON object (no markdown fences, no commentary) with these keys:
{
  "title": "Official scholarship name",
  "university": "Host university or awarding institution names (comma separated if multiple)",
  "country": "Award / study country",
  "degree": "Degree levels (e.g. Bachelor, Master, PhD)",
  "field": "Subject areas / popular programs",
  "funding": "One of: Fully Funded, Partial Funding, Tuition Waiver, Stipend, or exact coverage label",
  "amount": "Grant / coverage details if stated, else empty string",
  "deadline": "Application deadline or Last Date string (e.g. YYYY-MM-DD, Month Day Year, or Varies)",
  "officialUrl": "Official application link/URL if printed (include https:// if missing scheme), else empty string",
  "eligibility": ["Short bullet requirement 1", "Short bullet requirement 2"],
  "benefits": ["Benefit 1"],
  "documents": ["Required document 1"],
  "minCgpa": null,
  "ieltsRequired": false,
  "researchRequired": false,
  "description": "Concise 2-4 sentence summary combining overview, eligible nationalities, logistics, and application steps."
}
Do not invent dates or URLs that are not printed. Use empty string or [] if a field is absent.''';

  static String buildFlyerExtractionPrompt() =>
      'You are an academic admissions data extractor for ScholarBird.\n'
      'Carefully read the attached university/embassy scholarship notice image.\n'
      '$_schemaInstructions';

  static String buildNoticeTextExtractionPrompt(String noticeText) =>
      'You are an academic admissions data extractor for ScholarBird.\n'
      'Carefully read the scholarship announcement text below.\n'
      '$_schemaInstructions\n\n'
      'NOTICE TEXT:\n'
      '${noticeText.trim()}';

  /// Parses Gemini JSON output (even if wrapped in markdown fences or prose).
  static ExtractedScholarshipDraft parseGeminiResponse(String raw) {
    final cleaned = _extractJsonObjectString(raw);
    if (cleaned == null) {
      throw const FormatException('AI response did not contain valid JSON.');
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const FormatException('AI JSON root must be an object.');
    }
    final map = Map<String, dynamic>.from(decoded);
    final rawUrl = _cleanText(
      map['officialUrl'] ?? map['applyLink'] ?? map['link'] ?? map['url'],
    );
    return ExtractedScholarshipDraft(
      title: _cleanText(map['title']),
      university: _cleanText(map['university'] ?? map['institution']),
      country: _cleanText(map['country'] ?? map['awardCountry']),
      degree: _cleanText(map['degree'] ?? map['degreeLevel']),
      field: _cleanText(map['field'] ?? map['subject'] ?? map['programAreas']),
      funding: _normalizeFunding(
        _cleanText(map['funding'] ?? map['fundingType'] ?? map['coverage']),
      ),
      amount: _cleanText(map['amount']),
      deadline: _cleanText(map['deadline'] ?? map['lastDate']),
      officialUrl: _normalizeUrl(rawUrl),
      description: _cleanText(map['description'] ?? map['summary']),
      eligibility: _stringList(map['eligibility']),
      benefits: _stringList(map['benefits']),
      documents: _stringList(map['documents']),
      minCgpa: _parseDouble(map['minCgpa']),
      ieltsRequired: _parseBool(map['ieltsRequired']),
      researchRequired: _parseBool(map['researchRequired']),
    );
  }

  /// Deterministic parser for pasted flyer/table notices when AI vision is
  /// offline or unconfigured (handles embassy/university notice templates).
  static ExtractedScholarshipDraft parseNoticeTextHeuristic(String rawText) {
    final lines = rawText
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const ExtractedScholarshipDraft();
    }

    String extractAfterLabel(List<String> labels) {
      for (var i = 0; i < lines.length; i++) {
        final lower = lines[i].toLowerCase();
        for (final label in labels) {
          if (lower.startsWith(label)) {
            var rest = lines[i].substring(label.length).trim();
            if (rest.startsWith(':') || rest.startsWith('-')) {
              rest = rest.substring(1).trim();
            }
            if (rest.isNotEmpty) {
              return rest;
            }
            if (i + 1 < lines.length) {
              return lines[i + 1];
            }
          }
        }
      }
      return '';
    }

    final title = lines.firstWhere(
      (l) =>
          l.toLowerCase().contains('scholarship') &&
          !l.toLowerCase().contains('summary information'),
      orElse: () => lines.first,
    );

    final university = extractAfterLabel(const <String>[
      'university:',
      'university',
      'institution:',
      'host university:',
    ]);
    final country = extractAfterLabel(const <String>[
      'award country:',
      'award country',
      'country:',
      'destination:',
    ]);
    final degree = extractAfterLabel(const <String>[
      'degree level:',
      'degree level',
      'degree:',
      'level:',
    ]);
    final coverage = extractAfterLabel(const <String>[
      'scholarship coverage:',
      'scholarship coverage',
      'funding:',
      'funding coverage:',
    ]);
    final deadline = extractAfterLabel(const <String>[
      'last date:',
      'last date',
      'deadline:',
      'application deadline:',
    ]);
    final field = extractAfterLabel(const <String>[
      'popular program areas:',
      'popular program areas',
      'subject:',
      'field of study:',
      'program areas:',
    ]);
    final eligibilityLine = extractAfterLabel(const <String>[
      'eligibility criteria:',
      'eligibility criteria',
      'eligibility:',
    ]);

    var officialUrl = '';
    final applyMatch = RegExp(
      r'(?:apply\s*link\s*:?\s*|https?://)([a-zA-Z0-9.-]+\.[a-zA-Z]{2,}(?:/[^\s)]*)?)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (applyMatch != null) {
      final full = applyMatch.group(0) ?? '';
      if (full.toLowerCase().startsWith('http')) {
        officialUrl = full;
      } else {
        officialUrl = _normalizeUrl(applyMatch.group(1) ?? '');
      }
    }

    final inferredFunding = coverage.isNotEmpty
        ? _normalizeFunding(coverage)
        : (rawText.toLowerCase().contains('fully funded')
            ? 'Fully Funded'
            : 'See Notice');

    final lowerAll = rawText.toLowerCase();
    final ieltsReq = lowerAll.contains('ielts') ||
        lowerAll.contains('english language requirement');
    final researchReq = lowerAll.contains('research proposal');

    final eligibility = eligibilityLine.isNotEmpty
        ? eligibilityLine
            .split(RegExp(r';|\.\s+'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final summaryParagraphs = lines
        .where(
          (l) =>
              l.length > 40 &&
              !l.toLowerCase().startsWith('university:') &&
              !l.toLowerCase().startsWith('eligibility criteria:'),
        )
        .take(3)
        .join(' ');

    return ExtractedScholarshipDraft(
      title: title.replaceAll(RegExp(r'\s+'), ' ').trim(),
      university: university,
      country: country,
      degree: degree,
      field: field,
      funding: inferredFunding,
      amount: coverage,
      deadline: deadline,
      officialUrl: officialUrl,
      description:
          summaryParagraphs.isNotEmpty ? summaryParagraphs : rawText.trim(),
      eligibility: eligibility,
      ieltsRequired: ieltsReq,
      researchRequired: researchReq,
    );
  }

  static String? _extractJsonObjectString(String raw) {
    final trimmed = raw
        .trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start == -1 || end <= start) {
      return null;
    }
    return trimmed.substring(start, end + 1);
  }

  static String _cleanText(Object? raw) {
    if (raw == null) {
      return '';
    }
    final text = raw.toString().trim();
    if (text == 'null') {
      return '';
    }
    return text;
  }

  static List<String> _stringList(Object? raw) {
    if (raw is Iterable) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty && e != 'null')
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty && raw.trim() != 'null') {
      return raw
          .split(RegExp(r'[\n;]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const <String>[];
  }

  static double? _parseDouble(Object? raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    if (raw is String) {
      return double.tryParse(raw.trim());
    }
    return null;
  }

  static bool _parseBool(Object? raw) {
    if (raw is bool) {
      return raw;
    }
    if (raw is String) {
      return raw.trim().toLowerCase() == 'true';
    }
    return false;
  }

  static String _normalizeFunding(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('fully funded') || lower.contains('full funding')) {
      return 'Fully Funded';
    }
    if (lower.contains('partial')) {
      return 'Partial Funding';
    }
    if (lower.contains('tuition')) {
      return 'Tuition Waiver';
    }
    return raw;
  }

  static String _normalizeUrl(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) {
      return '';
    }
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    if (clean.contains('.')) {
      return 'https://$clean';
    }
    return clean;
  }
}
