import 'dart:convert';

import 'package:meta/meta.dart';

/// Pure Dart entities for the ScholarBird AI Hub.

@immutable
class ScholarshipRecommendation {
  const ScholarshipRecommendation({
    required this.scholarshipName,
    required this.matchProbability,
    required this.reason,
    this.country = '',
    this.scholarshipId = '',
    this.scholarshipData,
  });

  factory ScholarshipRecommendation.fromJson(Map<String, dynamic> json) =>
      ScholarshipRecommendation(
        scholarshipName: (json['scholarshipName'] ?? '').toString().trim(),
        matchProbability: (json['matchProbability'] ?? '').toString().trim(),
        reason: (json['reason'] ?? '').toString().trim(),
      );

  final String scholarshipName;
  final String matchProbability;
  final String reason;
  final String country;
  final String scholarshipId;
  final Map<String, dynamic>? scholarshipData;

  ScholarshipRecommendation withScholarship({
    required String country,
    required String scholarshipId,
    Map<String, dynamic>? scholarshipData,
  }) =>
      ScholarshipRecommendation(
        scholarshipName: scholarshipName,
        matchProbability: matchProbability,
        reason: reason,
        country: country,
        scholarshipId: scholarshipId,
        scholarshipData: scholarshipData,
      );
}

enum ScholarshipType {
  daad(
    id: 'daad',
    label: 'DAAD Scholarship',
    country: 'Germany',
    description:
        'German Academic Exchange Service — emphasises academic excellence, '
        'development-related impact and a return-to-home-country motivation.',
  ),
  erasmus(
    id: 'erasmus',
    label: 'Erasmus Mundus',
    country: 'European Union',
    description:
        'EU joint-master programme — values international exposure, mobility '
        'across partner countries and intercultural competence.',
  ),
  chevening(
    id: 'chevening',
    label: 'Chevening Scholarship',
    country: 'United Kingdom',
    description:
        'UK Foreign Office flagship — spotlights leadership, network-building '
        'and a clear plan to contribute to the applicant\'s home country.',
  ),
  commonwealth(
    id: 'commonwealth',
    label: 'Commonwealth Scholarship',
    country: 'United Kingdom',
    description:
        'Funded by the Commonwealth Scholarship Commission — focuses on '
        'development impact, academic merit and serving under-served '
        'communities.',
  ),
  generic(
    id: 'generic',
    label: 'Generic Scholarship',
    country: '',
    description: 'A neutral SOP structure suitable when the programme does not '
        'require a specific framing.',
  );

  const ScholarshipType({
    required this.id,
    required this.label,
    required this.country,
    required this.description,
  });

  final String id;
  final String label;
  final String country;
  final String description;

  static ScholarshipType fromId(String? id) {
    final cleaned = (id ?? '').trim().toLowerCase();
    for (final value in ScholarshipType.values) {
      if (value.id == cleaned) return value;
    }
    return ScholarshipType.generic;
  }
}

@immutable
class SopDraft {
  const SopDraft({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    required this.targetProgramme,
    required this.targetUniversity,
    required this.targetField,
    required this.scholarshipName,
    required this.wordCount,
    required this.missingFields,
    required this.regenerations,
    this.notes = '',
  });

  final String id;
  final String userId;
  final String title;
  final String body;
  final ScholarshipType type;
  final DateTime createdAt;
  final String targetProgramme;
  final String targetUniversity;
  final String targetField;
  final String scholarshipName;
  final int wordCount;
  final List<String> missingFields;
  final int regenerations;
  final String notes;
}

enum ProfileRating {
  emerging('Emerging'),
  developing('Developing'),
  competitive('Competitive'),
  strong('Strong');

  const ProfileRating(this.label);

  final String label;

  static ProfileRating fromLabel(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    for (final value in ProfileRating.values) {
      if (value.label.toLowerCase() == cleaned) return value;
    }
    return ProfileRating.developing;
  }
}

@immutable
class ProfileAnalysisInsight {
  const ProfileAnalysisInsight({
    required this.title,
    required this.rationale,
  });

  final String title;
  final String rationale;
}

@immutable
class ProfileAnalysisReport {
  const ProfileAnalysisReport({
    required this.overallRating,
    required this.ratingRationale,
    required this.strengths,
    required this.weaknesses,
    required this.missingDocuments,
    required this.scholarshipReadiness,
    required this.suggestedImprovements,
    required this.bestScholarshipTypes,
    required this.countriesRecommendation,
    required this.summary,
    required this.generatedAt,
  });

  final ProfileRating overallRating;
  final String ratingRationale;
  final List<ProfileAnalysisInsight> strengths;
  final List<ProfileAnalysisInsight> weaknesses;
  final List<String> missingDocuments;
  final String scholarshipReadiness;
  final List<ProfileAnalysisInsight> suggestedImprovements;
  final List<String> bestScholarshipTypes;
  final List<String> countriesRecommendation;
  final String summary;
  final DateTime generatedAt;
}

enum ChatRole { user, assistant, system }

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final ChatRole role;
  final String content;
  final DateTime createdAt;

  bool get isAssistant => role == ChatRole.assistant;

  ChatMessage copyWith({
    String? id,
    ChatRole? role,
    String? content,
    DateTime? createdAt,
  }) =>
      ChatMessage(
        id: id ?? this.id,
        role: role ?? this.role,
        content: content ?? this.content,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'role': role.name,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  static ChatMessage? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final roleRaw = raw['role']?.toString().trim().toLowerCase() ?? 'user';
    final content = raw['content']?.toString() ?? '';
    final createdRaw = raw['createdAt']?.toString() ?? '';
    if (content.trim().isEmpty) return null;

    final role = switch (roleRaw) {
      'assistant' => ChatRole.assistant,
      'system' => ChatRole.system,
      _ => ChatRole.user,
    };

    return ChatMessage(
      id: id.isEmpty ? DateTime.now().microsecondsSinceEpoch.toString() : id,
      role: role,
      content: content,
      createdAt: DateTime.tryParse(createdRaw) ?? DateTime.now(),
    );
  }

  static String encodeList(List<ChatMessage> messages) => jsonEncode(
        messages.map((m) => m.toJson()).toList(),
      );

  static List<ChatMessage> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <ChatMessage>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <ChatMessage>[];
      return decoded.map(tryFromJson).whereType<ChatMessage>().toList();
    } catch (_) {
      return const <ChatMessage>[];
    }
  }
}
