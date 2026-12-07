import 'package:meta/meta.dart';

/// Published scholarship journey / story post.
@immutable
class JourneyPost {
  const JourneyPost({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.content,
    required this.category,
    required this.readTime,
    required this.author,
    this.authorRole = '',
    this.coverImageUrl = '',
    this.tags = const <String>[],
    this.published = true,
    this.featured = false,
    this.createdAt,
  });

  final String id;
  final String title;
  final String subtitle;
  final String content;
  final String category;
  final String readTime;
  final String author;
  final String authorRole;
  final String coverImageUrl;
  final List<String> tags;
  final bool published;
  final bool featured;
  final DateTime? createdAt;
}

/// Curated reference / sample document published for students.
@immutable
class ReferenceResource {
  const ReferenceResource({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.fileName,
    required this.downloadUrl,
    this.fileSizeBytes = 0,
    this.mimeType = 'application/pdf',
    this.country = '',
    this.degree = '',
    this.featured = false,
    this.published = true,
    this.createdAt,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final String fileName;
  final String downloadUrl;
  final int fileSizeBytes;
  final String mimeType;
  final String country;
  final String degree;
  final bool featured;
  final bool published;
  final DateTime? createdAt;
}

enum RelationshipType {
  academicSupervisor('Academic Supervisor', 'academicSupervisor'),
  courseTeacher('Course Teacher', 'courseTeacher'),
  researchMentor('Research Mentor', 'researchMentor'),
  thesisSupervisor('Thesis Supervisor', 'thesisSupervisor');

  const RelationshipType(this.label, this.firestoreId);

  final String label;
  final String firestoreId;

  static RelationshipType? tryFromId(String? id) {
    if (id == null) return null;
    for (final value in RelationshipType.values) {
      if (value.firestoreId == id) return value;
    }
    return null;
  }
}

@immutable
class ReferenceContact {
  const ReferenceContact({
    required this.id,
    required this.fullName,
    required this.designation,
    required this.department,
    required this.university,
    required this.email,
    required this.phone,
    this.relationship,
    this.customRelationship,
  });

  final String id;
  final String fullName;
  final String designation;
  final String department;
  final String university;
  final String email;
  final String phone;
  final RelationshipType? relationship;
  final String? customRelationship;

  String get relationshipLabel {
    final custom = customRelationship?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return relationship?.label ?? 'Reference';
  }

  bool get isComplete =>
      fullName.trim().isNotEmpty &&
      email.trim().isNotEmpty &&
      university.trim().isNotEmpty;
}
