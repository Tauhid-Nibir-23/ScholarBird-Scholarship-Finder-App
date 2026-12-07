import '../entities/scholarship.dart';

/// Pure domain filtering & sorting logic for scholarship discovery.
class ScholarshipFilterService {
  const ScholarshipFilterService._();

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
