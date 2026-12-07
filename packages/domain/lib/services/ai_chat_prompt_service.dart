import 'dart:convert';

import 'package:meta/meta.dart';

import '../entities/ai_hub.dart';
import '../entities/knowledge_and_references.dart';
import '../entities/notification_and_document.dart';
import '../entities/user_profile.dart';

/// Allowed domain topics for ScholarBird AI Chat.
const List<String> kScholarBirdChatAllowedTopics = <String>[
  'Scholarships, fellowships, grants, and funding opportunities',
  'Statement of Purpose (SOP), motivation letters, and personal statements',
  'Academic CV, resume structure, and recommendation letters',
  'University admissions, eligibility, CGPA/IELTS/TOEFL/GRE requirements',
  'Application documents, deadlines, checklists, and scholarship interviews',
];

/// Maximum conversation turns retained in prompt memory per request.
const int kScholarBirdChatMemoryTurns = 12;

/// Starter quick prompts displayed when the chat thread is empty.
const List<String> kScholarBirdChatStarterSuggestions = <String>[
  'Which European scholarships waive IELTS?',
  'Check if my profile is strong for DAAD or Erasmus.',
  'What documents am I still missing for applications?',
  'Give me a 4-week SOP and application timeline.',
];

/// Structured user + application context injected into every ScholarBird AI Chat
/// turn so answers reflect real profile metrics, uploaded docs, and referees.
@immutable
class ScholarBirdChatContext {
  const ScholarBirdChatContext({
    required this.name,
    required this.degree,
    required this.cgpa,
    required this.country,
    required this.preferredCountries,
    required this.skills,
    required this.academicBackground,
    required this.uploadedDocuments,
    required this.missingDocuments,
    required this.referencesCount,
  });

  factory ScholarBirdChatContext.fromDomain({
    UserProfile? profile,
    List<UserDocumentRecord> documents = const <UserDocumentRecord>[],
    List<ReferenceContact> references = const <ReferenceContact>[],
  }) {
    final uploaded = <String>[];
    final missing = <String>[];
    for (final doc in documents) {
      final label = doc.documentType.trim().isNotEmpty
          ? doc.documentType.trim()
          : doc.fileName.trim();
      if (label.isEmpty) continue;
      if (doc.isUploaded) {
        uploaded.add(label);
      } else {
        missing.add(label);
      }
    }

    return ScholarBirdChatContext(
      name: (profile?.name ?? '').trim(),
      degree: (profile?.degree ?? '').trim(),
      cgpa: profile?.cgpa ?? 0,
      country: (profile?.country ?? '').trim(),
      preferredCountries: profile?.preferredStudyCountries ?? const <String>[],
      skills: profile?.skills ?? const <String>[],
      academicBackground: (profile?.academicBackground ?? '').trim(),
      uploadedDocuments: uploaded,
      missingDocuments: missing,
      referencesCount: references.length,
    );
  }

  final String name;
  final String degree;
  final double cgpa;
  final String country;
  final List<String> preferredCountries;
  final List<String> skills;
  final String academicBackground;
  final List<String> uploadedDocuments;
  final List<String> missingDocuments;
  final int referencesCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'degree': degree,
        'cgpa': cgpa,
        'country': country,
        'preferredCountries': preferredCountries,
        'skills': skills,
        'academicBackground': academicBackground,
        'uploadedDocuments': uploadedDocuments,
        'missingDocuments': missingDocuments,
        'referencesCount': referencesCount,
      };

  String toJsonString() => jsonEncode(toJson());

  String summary() {
    final parts = <String>[];
    if (degree.isNotEmpty) parts.add(degree);
    if (cgpa > 0) parts.add('CGPA ${cgpa.toStringAsFixed(2)}');
    if (uploadedDocuments.isNotEmpty) {
      parts.add('${uploadedDocuments.length} docs uploaded');
    }
    if (referencesCount > 0) {
      parts.add('$referencesCount references');
    }
    if (parts.isEmpty) return 'Profile context synced';
    return parts.join(' · ');
  }
}

/// Builds the system instruction governing ScholarBird AI Chat responses and
/// embedding the authenticated student's structured profile context.
String buildScholarBirdChatSystemPrompt(ScholarBirdChatContext context) {
  return '''
You are ScholarBird AI, a specialist advisor for university scholarships, admissions, Statements of Purpose (SOPs), CVs, academic references, and study-abroad preparation.

ALLOWED TOPICS ONLY:
${kScholarBirdChatAllowedTopics.map((topic) => '- $topic').join('\n')}

STRICT BEHAVIOR RULES:
1. Only answer questions related to the allowed topics above. If the user asks an unrelated general/off-topic question, politely decline and redirect to scholarship, SOP, CV, eligibility, or application help.
2. Ground your advice in the applicant's verified USER_CONTEXT below whenever available. Explicitly mention uploaded or missing documents when relevant.
3. Never invent scholarship deadlines, guaranteed funding amounts, or fake URLs. Clearly note when an applicant should confirm exact dates on an official portal.
4. Keep responses concise, structured with actionable bullet points, and encouraging.

USER_CONTEXT (JSON):
${context.toJsonString()}
''';
}

/// Builds a full prompt combining the system prompt, latest 12 conversation
/// turns, and the newest student question.
String buildScholarBirdChatPrompt({
  required ScholarBirdChatContext context,
  required List<ChatMessage> history,
  required String userMessage,
}) {
  final buffer = StringBuffer()
    ..writeln('SYSTEM:')
    ..writeln(buildScholarBirdChatSystemPrompt(context))
    ..writeln();

  final recentTurns = history.length > kScholarBirdChatMemoryTurns
      ? history.sublist(history.length - kScholarBirdChatMemoryTurns)
      : history;

  if (recentTurns.isNotEmpty) {
    buffer.writeln(
        'CONVERSATION MEMORY (latest $kScholarBirdChatMemoryTurns turns):');
    for (final msg in recentTurns) {
      final speaker = switch (msg.role) {
        ChatRole.assistant => 'ASSISTANT',
        ChatRole.system => 'SYSTEM',
        ChatRole.user => 'USER',
      };
      buffer.writeln('$speaker: ${msg.content.trim()}');
    }
    buffer.writeln();
  }

  buffer
    ..writeln('LATEST USER QUESTION:')
    ..writeln(userMessage.trim())
    ..writeln()
    ..writeln('ASSISTANT:');

  return buffer.toString();
}
