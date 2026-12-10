import '../entities/scholarship.dart';

/// Supported sorting criteria across student discovery and admin/moderator
/// scholarship management views.
enum ScholarshipSortOption {
  defaultOrder('Default Order'),
  deadlineSoonest('Deadline (Soonest)'),
  deadlineLatest('Deadline (Latest)'),
  titleAsc('Title (A–Z)'),
  titleDesc('Title (Z–A)'),
  countryAsc('Country (A–Z)'),
  universityAsc('University (A–Z)'),
  fundingPriority('Funding (Full First)'),
  featuredFirst('Featured First'),
  newestFirst('Newest Added');

  const ScholarshipSortOption(this.label);
  final String label;
}

/// Pure domain filtering & sorting logic for scholarship discovery.
class ScholarshipFilterService {
  const ScholarshipFilterService._();

  static const Map<String, int> _monthMap = <String, int>{
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  /// Parses diverse scholarship deadline formats (`YYYY-MM-DD`, `Month D`,
  /// `Month D, YYYY`, `D Month YYYY`, `MM/DD/YYYY`) into a comparable [DateTime].
  /// Returns `null` for `Varies`, `Open`, `Rolling`, `TBD`, or empty values.
  static DateTime? parseDeadlineDate(
    String rawDeadline, {
    DateTime? referenceDate,
  }) {
    final cleaned = rawDeadline.trim();
    if (cleaned.isEmpty) {
      return null;
    }
    final lower = cleaned.toLowerCase();
    if (lower.contains('varies') ||
        lower.contains('rolling') ||
        lower.contains('ongoing') ||
        lower.contains('tbd') ||
        lower.contains('unspecified') ||
        lower == 'open') {
      return null;
    }

    // 1. ISO date (`2027-04-30` or `2027/04/30` or ISO timestamp prefix)
    final isoMatch = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})').firstMatch(
      cleaned,
    );
    if (isoMatch != null) {
      final y = int.tryParse(isoMatch.group(1)!);
      final m = int.tryParse(isoMatch.group(2)!);
      final d = int.tryParse(isoMatch.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }

    // 2. Numeric `MM/DD/YYYY` or `DD-MM-YYYY` (4-digit year at end)
    final slashMatch =
        RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(cleaned);
    if (slashMatch != null) {
      final p1 = int.tryParse(slashMatch.group(1)!);
      final p2 = int.tryParse(slashMatch.group(2)!);
      final y = int.tryParse(slashMatch.group(3)!);
      if (p1 != null && p2 != null && y != null) {
        final month = p1 > 12 ? p2 : p1;
        final day = p1 > 12 ? p1 : p2;
        if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
          return DateTime.utc(y, month, day);
        }
      }
    }

    // 3. `Month D[, YYYY]` (e.g. `December 1`, `May 15`, `Feb 26, 2026`)
    final monthFirstMatch = RegExp(
      r'^([A-Za-z]+)\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?$',
    ).firstMatch(cleaned);
    if (monthFirstMatch != null) {
      final month = _monthMap[monthFirstMatch.group(1)!.toLowerCase()];
      final day = int.tryParse(monthFirstMatch.group(2)!);
      final explicitYear = monthFirstMatch.group(3) != null
          ? int.tryParse(monthFirstMatch.group(3)!)
          : null;
      if (month != null && day != null && day >= 1 && day <= 31) {
        return _resolveMonthDay(month, day, explicitYear, referenceDate);
      }
    }

    // 4. `D Month [YYYY]` (e.g. `15 March 2027`, `1 December`)
    final dayFirstMatch = RegExp(
      r'^(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+)\.?(?:,?\s+(\d{4}))?$',
    ).firstMatch(cleaned);
    if (dayFirstMatch != null) {
      final day = int.tryParse(dayFirstMatch.group(1)!);
      final month = _monthMap[dayFirstMatch.group(2)!.toLowerCase()];
      final explicitYear = dayFirstMatch.group(3) != null
          ? int.tryParse(dayFirstMatch.group(3)!)
          : null;
      if (month != null && day != null && day >= 1 && day <= 31) {
        return _resolveMonthDay(month, day, explicitYear, referenceDate);
      }
    }

    return null;
  }

  static DateTime _resolveMonthDay(
    int month,
    int day,
    int? explicitYear,
    DateTime? referenceDate,
  ) {
    if (explicitYear != null) {
      return DateTime.utc(explicitYear, month, day);
    }
    final ref = (referenceDate ?? DateTime.now()).toUtc();
    final today = DateTime.utc(ref.year, ref.month, ref.day);
    final candidate = DateTime.utc(ref.year, month, day);
    return candidate.isBefore(today)
        ? DateTime.utc(ref.year + 1, month, day)
        : candidate;
  }

  static int _fundingRank(String funding) {
    final lower = funding.trim().toLowerCase();
    if (lower.contains('full')) return 0;
    if (lower.contains('stipend') ||
        lower.contains('waiver') ||
        lower.contains('partial')) {
      return 1;
    }
    if (lower.isEmpty || lower.contains('unspecified')) {
      return 3;
    }
    return 2;
  }

  static int _compareNullableNonEmptyText(String a, String b) {
    final ta = a.trim().toLowerCase();
    final tb = b.trim().toLowerCase();
    if (ta.isEmpty && tb.isEmpty) return 0;
    if (ta.isEmpty) return 1;
    if (tb.isEmpty) return -1;
    return ta.compareTo(tb);
  }

  static int _compareByDeadline(
    Scholarship a,
    Scholarship b, {
    required bool soonestFirst,
    DateTime? referenceDate,
  }) {
    final da = parseDeadlineDate(a.deadline, referenceDate: referenceDate);
    final db = parseDeadlineDate(b.deadline, referenceDate: referenceDate);
    if (da != null && db != null) {
      final cmp = soonestFirst ? da.compareTo(db) : db.compareTo(da);
      if (cmp != 0) return cmp;
    } else if (da != null || db != null) {
      // Concrete dated deadlines always appear before Varies / Rolling / empty.
      return da != null ? -1 : 1;
    }
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  /// Returns a newly sorted list of [scholarships] according to [sortBy]
  /// without mutating [scholarships] in place.
  static List<Scholarship> sort(
    List<Scholarship> scholarships, {
    required ScholarshipSortOption sortBy,
    DateTime? referenceDate,
  }) {
    final result = List<Scholarship>.from(scholarships);
    if (sortBy == ScholarshipSortOption.defaultOrder || result.length < 2) {
      return result;
    }
    switch (sortBy) {
      case ScholarshipSortOption.defaultOrder:
        return result;
      case ScholarshipSortOption.deadlineSoonest:
        result.sort(
          (a, b) => _compareByDeadline(
            a,
            b,
            soonestFirst: true,
            referenceDate: referenceDate,
          ),
        );
      case ScholarshipSortOption.deadlineLatest:
        result.sort(
          (a, b) => _compareByDeadline(
            a,
            b,
            soonestFirst: false,
            referenceDate: referenceDate,
          ),
        );
      case ScholarshipSortOption.titleAsc:
        result.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case ScholarshipSortOption.titleDesc:
        result.sort(
          (a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()),
        );
      case ScholarshipSortOption.countryAsc:
        result.sort((a, b) {
          final cmp = _compareNullableNonEmptyText(a.country, b.country);
          return cmp != 0
              ? cmp
              : a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case ScholarshipSortOption.universityAsc:
        result.sort((a, b) {
          final cmp = _compareNullableNonEmptyText(a.university, b.university);
          return cmp != 0
              ? cmp
              : a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case ScholarshipSortOption.fundingPriority:
        result.sort((a, b) {
          final cmp =
              _fundingRank(a.funding).compareTo(_fundingRank(b.funding));
          if (cmp != 0) return cmp;
          return _compareByDeadline(
            a,
            b,
            soonestFirst: true,
            referenceDate: referenceDate,
          );
        });
      case ScholarshipSortOption.featuredFirst:
        result.sort((a, b) {
          if (a.featured != b.featured) return a.featured ? -1 : 1;
          if (a.isHidden != b.isHidden) return a.isHidden ? 1 : -1;
          return _compareByDeadline(
            a,
            b,
            soonestFirst: true,
            referenceDate: referenceDate,
          );
        });
      case ScholarshipSortOption.newestFirst:
        result.sort((a, b) {
          final ca = a.createdAt;
          final cb = b.createdAt;
          if (ca != null && cb != null) {
            final cmp = cb.compareTo(ca);
            if (cmp != 0) return cmp;
          } else if (ca != null || cb != null) {
            return ca != null ? -1 : 1;
          }
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }
    return result;
  }

  static List<Scholarship> filter({
    required List<Scholarship> scholarships,
    String query = '',
    String? country,
    String? degree,
    String? subject,
    String? funding,
    String? ieltsFilter,
    double? maxMinCgpa,
    int? maxBacklogsAllowed,
    bool includeHidden = false,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    final normalizedCountry = (country ?? '').trim().toLowerCase();
    final normalizedDegree = (degree ?? '').trim().toLowerCase();
    final normalizedSubject = (subject ?? '').trim().toLowerCase();
    final normalizedFunding = (funding ?? '').trim().toLowerCase();
    final normalizedIelts = (ieltsFilter ?? '').trim().toLowerCase();

    return scholarships.where((item) {
      if (!includeHidden && item.isHidden) return false;
      if (normalizedCountry.isNotEmpty &&
          normalizedCountry != 'all' &&
          item.country.toLowerCase() != normalizedCountry) {
        return false;
      }
      if (normalizedDegree.isNotEmpty &&
          normalizedDegree != 'all' &&
          !item.degree.toLowerCase().contains(normalizedDegree)) {
        return false;
      }
      if (normalizedSubject.isNotEmpty && normalizedSubject != 'all') {
        final subjectText =
            '${item.field} ${item.title} ${item.description}'.toLowerCase();
        if (!subjectText.contains(normalizedSubject)) return false;
      }
      if (normalizedFunding.isNotEmpty &&
          normalizedFunding != 'all' &&
          !item.funding.toLowerCase().contains(normalizedFunding)) {
        return false;
      }
      if (normalizedIelts == 'required' && !item.ieltsRequired) {
        return false;
      }
      if ((normalizedIelts == 'not required' ||
              normalizedIelts == 'not_required') &&
          item.ieltsRequired) {
        return false;
      }
      if (maxMinCgpa != null &&
          item.minCgpa != null &&
          item.minCgpa! > maxMinCgpa) {
        return false;
      }
      if (maxBacklogsAllowed != null &&
          item.maxBacklogs != null &&
          item.maxBacklogs! > maxBacklogsAllowed) {
        return false;
      }
      if (normalizedQuery.isNotEmpty) {
        final haystack =
            '${item.title} ${item.country} ${item.degree} ${item.field} ${item.funding} ${item.description}'
                .toLowerCase();
        if (!haystack.contains(normalizedQuery)) return false;
      }
      return true;
    }).toList();
  }
}
