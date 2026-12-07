/// Domain model for an admin-published reference / sample document.
///
/// Reference resources are persisted at the top-level `reference_resources`
/// Firestore collection so that they can be queried efficiently for the
/// user-facing library surface and the admin management page alike.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

/// Logical bucket used to group reference resources in the UI and in
/// admin filters. The string value mirrors what is written to Firestore.
enum ReferenceResourceCategory {
  template('template', 'Template', IconsEquivalent.document),
  guide('guide', 'Guide', IconsEquivalent.book),
  checklist('checklist', 'Checklist', IconsEquivalent.check),
  sample('sample', 'Sample', IconsEquivalent.star),
  other('other', 'Other', IconsEquivalent.folder);

  const ReferenceResourceCategory(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconsEquivalent icon;

  /// Returns the enum value for a stored id, or null if unknown.
  static ReferenceResourceCategory? tryFromId(String? id) {
    if (id == null) return null;
    for (final value in ReferenceResourceCategory.values) {
      if (value.id == id) return value;
    }
    return null;
  }

  /// Returns the category matching [label] (case-insensitive), or [other].
  static ReferenceResourceCategory fromLabel(String? label) {
    if (label == null) return ReferenceResourceCategory.other;
    final normalized = label.trim().toLowerCase();
    for (final value in ReferenceResourceCategory.values) {
      if (value.id == normalized || value.label.toLowerCase() == normalized) {
        return value;
      }
    }
    return ReferenceResourceCategory.other;
  }
}

/// Lightweight icon-name proxy so the model layer does not depend on
/// Flutter. The UI maps these to the corresponding `Icons` constants.
class IconsEquivalent {
  const IconsEquivalent(this.name);
  final String name;

  static const document = IconsEquivalent('document');
  static const book = IconsEquivalent('book');
  static const check = IconsEquivalent('check');
  static const star = IconsEquivalent('star');
  static const folder = IconsEquivalent('folder');
}

/// Immutable representation of an admin-published reference resource.
class ReferenceResourceModel {
  const ReferenceResourceModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.fileUrl,
    this.fileType = 'pdf',
    this.thumbnailUrl,
    this.authorName,
    this.tags = const <String>[],
    this.isPublished = true,
    this.downloadCount = 0,
    this.publishedAt,
    this.updatedAt,
  });

  /// Firestore document id.
  final String id;

  /// Human-friendly title shown in cards and list rows.
  final String title;

  /// One-line or short summary describing what the resource contains.
  final String description;

  /// Logical bucket for filtering and chip rendering.
  final ReferenceResourceCategory category;

  /// Public URL to the actual file (PDF / image / docx).
  final String fileUrl;

  /// File extension hint (`pdf`, `docx`, `jpg`, ...). Used for icons.
  final String fileType;

  /// Optional thumbnail / cover image shown in card previews.
  final String? thumbnailUrl;

  /// Optional author / publisher attribution.
  final String? authorName;

  /// Free-form tag list used for richer search.
  final List<String> tags;

  /// When false, the resource is hidden from the user-facing library
  /// (admin draft / archived).
  final bool isPublished;

  /// Number of times the resource was opened / downloaded by users.
  final int downloadCount;

  /// Timestamp the resource was first published.
  final DateTime? publishedAt;

  /// Timestamp the resource was last edited.
  final DateTime? updatedAt;

  /// True when the resource has all fields required for publication.
  bool get isComplete =>
      title.trim().isNotEmpty &&
      description.trim().isNotEmpty &&
      fileUrl.trim().isNotEmpty;

  /// Builds a [ReferenceResourceModel] from a Firestore document snapshot.
  factory ReferenceResourceModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return ReferenceResourceModel.fromMap(data, fallbackId: snapshot.id);
  }

  /// Builds a [ReferenceResourceModel] from a Firestore map.
  factory ReferenceResourceModel.fromMap(
    Map<String, dynamic> map, {
    String? fallbackId,
  }) {
    final id = (map['id'] as String?) ?? fallbackId ?? '';
    final tags = (map['tags'] as List?)
            ?.whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];

    return ReferenceResourceModel(
      id: id,
      title: (map['title'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      category: ReferenceResourceCategory.tryFromId(
        map['category']?.toString(),
      ) ??
          ReferenceResourceCategory.fromLabel(map['category']?.toString()),
      fileUrl: (map['fileUrl'] ?? '').toString(),
      fileType: (map['fileType'] ?? 'pdf').toString(),
      thumbnailUrl: map['thumbnailUrl'] as String?,
      authorName: map['authorName'] as String?,
      tags: tags,
      isPublished: map['isPublished'] != false,
      downloadCount: (map['downloadCount'] as num?)?.toInt() ?? 0,
      publishedAt: _parseTimestamp(map['publishedAt']),
      updatedAt: _parseTimestamp(map['updatedAt']),
    );
  }

  /// Converts the model to a Firestore-friendly map.
  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'title': title.trim(),
        'description': description.trim(),
        'category': category.id,
        'fileUrl': fileUrl.trim(),
        'fileType': fileType.trim().isEmpty ? 'pdf' : fileType.trim(),
        'thumbnailUrl': thumbnailUrl?.trim(),
        'authorName': authorName?.trim(),
        'tags': tags,
        'isPublished': isPublished,
        'downloadCount': downloadCount,
        'publishedAt': publishedAt != null
            ? Timestamp.fromDate(publishedAt!)
            : FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  /// Returns a copy with the supplied fields replaced.
  ReferenceResourceModel copyWith({
    String? id,
    String? title,
    String? description,
    ReferenceResourceCategory? category,
    String? fileUrl,
    String? fileType,
    String? thumbnailUrl,
    String? authorName,
    List<String>? tags,
    bool? isPublished,
    int? downloadCount,
    DateTime? publishedAt,
    DateTime? updatedAt,
  }) =>
      ReferenceResourceModel(
        id: id ?? this.id,
        title: title ?? this.title,
        description: description ?? this.description,
        category: category ?? this.category,
        fileUrl: fileUrl ?? this.fileUrl,
        fileType: fileType ?? this.fileType,
        thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
        authorName: authorName ?? this.authorName,
        tags: tags ?? this.tags,
        isPublished: isPublished ?? this.isPublished,
        downloadCount: downloadCount ?? this.downloadCount,
        publishedAt: publishedAt ?? this.publishedAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  /// Empty factory used by the admin "new resource" form.
  factory ReferenceResourceModel.empty() => ReferenceResourceModel(
        id: '',
        title: '',
        description: '',
        category: ReferenceResourceCategory.template,
        fileUrl: '',
        fileType: 'pdf',
        thumbnailUrl: null,
        authorName: null,
        tags: const <String>[],
        isPublished: true,
        downloadCount: 0,
        publishedAt: null,
        updatedAt: null,
      );

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }
}