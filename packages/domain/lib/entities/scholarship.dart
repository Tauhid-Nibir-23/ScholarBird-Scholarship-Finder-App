/// Pure Dart scholarship entity shared across domain, data, presentation,
/// and all three app targets.
class Scholarship {
  const Scholarship({
    required this.id,
    required this.title,
    required this.country,
    required this.degree,
    required this.funding,
    required this.deadline,
    required this.description,
    this.university = '',
    this.field = '',
    this.amount = '',
    this.minCgpa,
    this.maxBacklogs,
    this.ieltsRequired = false,
    this.englishMediumAccepted = false,
    this.researchRequired = false,
    this.eligibility = const <String>[],
    this.benefits = const <String>[],
    this.documents = const <String>[],
    this.imageUrl = '',
    this.officialUrl = '',
    this.isHidden = false,
    this.featured = false,
    this.createdAt,
  });

  final String id;
  final String title;
  final String country;
  final String degree;
  final String funding;
  final String deadline;
  final String description;
  final String university;
  final String field;
  final String amount;
  final double? minCgpa;
  final int? maxBacklogs;
  final bool ieltsRequired;
  final bool englishMediumAccepted;
  final bool researchRequired;
  final List<String> eligibility;
  final List<String> benefits;
  final List<String> documents;
  final String imageUrl;
  final String officialUrl;
  final bool isHidden;
  final bool featured;
  final DateTime? createdAt;

  /// Compact payload used when prompting AI recommendations.
  Map<String, dynamic> toAiPromptMap() => <String, dynamic>{
        'title': title,
        'university': university,
        'country': country,
        'degree': degree,
        'field': field,
        'funding': funding,
        'deadline': deadline,
        'minCgpa': minCgpa,
        'description': description,
        'eligibility': eligibility,
      };

  /// Serializes into a JSON-compatible map for local offline caching.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'university': university,
        'country': country,
        'degree': degree,
        'funding': funding,
        'deadline': deadline,
        'description': description,
        'field': field,
        'amount': amount,
        'minCgpa': minCgpa,
        'maxBacklogs': maxBacklogs,
        'ieltsRequired': ieltsRequired,
        'englishMediumAccepted': englishMediumAccepted,
        'researchRequired': researchRequired,
        'eligibility': eligibility,
        'benefits': benefits,
        'documents': documents,
        'imageUrl': imageUrl,
        'officialUrl': officialUrl,
        'isHidden': isHidden,
        'featured': featured,
        'createdAt': createdAt?.toUtc().toIso8601String(),
      };

  /// Restores a cached [Scholarship] instance from JSON.
  factory Scholarship.fromJson(Map<String, dynamic> json) {
    List<String> parseStrings(dynamic raw) {
      if (raw is Iterable) {
        return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      }
      return const <String>[];
    }

    final rawMinCgpa = json['minCgpa'];
    final rawMaxBacklogs = json['maxBacklogs'];
    final rawCreatedAt = json['createdAt'];
    return Scholarship(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      university: (json['university'] ?? '').toString(),
      country: (json['country'] ?? '').toString(),
      degree: (json['degree'] ?? '').toString(),
      funding: (json['funding'] ?? '').toString(),
      deadline: (json['deadline'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      field: (json['field'] ?? '').toString(),
      amount: (json['amount'] ?? '').toString(),
      minCgpa: rawMinCgpa is num
          ? rawMinCgpa.toDouble()
          : double.tryParse(rawMinCgpa?.toString() ?? ''),
      maxBacklogs: rawMaxBacklogs is num
          ? rawMaxBacklogs.toInt()
          : int.tryParse(rawMaxBacklogs?.toString() ?? ''),
      ieltsRequired: json['ieltsRequired'] == true,
      englishMediumAccepted: json['englishMediumAccepted'] == true,
      researchRequired: json['researchRequired'] == true,
      eligibility: parseStrings(json['eligibility']),
      benefits: parseStrings(json['benefits']),
      documents: parseStrings(json['documents']),
      imageUrl: (json['imageUrl'] ?? '').toString(),
      officialUrl: (json['officialUrl'] ?? '').toString(),
      isHidden: json['isHidden'] == true,
      featured: json['featured'] == true,
      createdAt:
          rawCreatedAt is String ? DateTime.tryParse(rawCreatedAt) : null,
    );
  }
}

/// Result envelope for cursor-based server pagination and cached fallback pages.
class ScholarshipPage {
  const ScholarshipPage({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
    this.fromCache = false,
    this.cachedAt,
  });

  final List<Scholarship> items;
  final Object? nextCursor;
  final bool hasMore;
  final bool fromCache;
  final DateTime? cachedAt;
}
