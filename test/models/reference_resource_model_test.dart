// Unit tests for the ReferenceResourceModel used by the resources admin
// page and the user-facing library.
//
// Covers category lookup, parsing of Firestore documents, the round-trip
// of toMap/fromMap, and the publication completeness check.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/models/reference_resource_model.dart';

void main() {
  group('ReferenceResourceCategory', () {
    test('tryFromId returns matching enum or null', () {
      expect(
        ReferenceResourceCategory.tryFromId('template'),
        ReferenceResourceCategory.template,
      );
      expect(
        ReferenceResourceCategory.tryFromId('guide'),
        ReferenceResourceCategory.guide,
      );
      expect(ReferenceResourceCategory.tryFromId(null), isNull);
      expect(ReferenceResourceCategory.tryFromId('nope'), isNull);
    });

    test('fromLabel falls back to other for unknown input', () {
      expect(
        ReferenceResourceCategory.fromLabel('Checklist'),
        ReferenceResourceCategory.checklist,
      );
      expect(
        ReferenceResourceCategory.fromLabel(null),
        ReferenceResourceCategory.other,
      );
      expect(
        ReferenceResourceCategory.fromLabel('something-else'),
        ReferenceResourceCategory.other,
      );
    });

    test('every category exposes a non-empty id and label', () {
      for (final value in ReferenceResourceCategory.values) {
        expect(value.id, isNotEmpty);
        expect(value.label, isNotEmpty);
      }
    });
  });

  group('ReferenceResourceModel', () {
    test('empty factory is blank and published', () {
      final resource = ReferenceResourceModel.empty();
      expect(resource.id, '');
      expect(resource.title, '');
      expect(resource.description, '');
      expect(resource.fileUrl, '');
      expect(resource.fileType, 'pdf');
      expect(resource.category, ReferenceResourceCategory.template);
      expect(resource.isPublished, isTrue);
      expect(resource.downloadCount, 0);
      expect(resource.tags, isEmpty);
    });

    test('isComplete requires title, description, and fileUrl', () {
      final noTitle = ReferenceResourceModel(
        id: 'r1',
        title: '',
        description: 'desc',
        category: ReferenceResourceCategory.template,
        fileUrl: 'https://example.com/file.pdf',
      );
      expect(noTitle.isComplete, isFalse);

      final noDescription = ReferenceResourceModel(
        id: 'r1',
        title: 't',
        description: ' ',
        category: ReferenceResourceCategory.template,
        fileUrl: 'https://example.com/file.pdf',
      );
      expect(noDescription.isComplete, isFalse);

      final noFile = ReferenceResourceModel(
        id: 'r1',
        title: 't',
        description: 'd',
        category: ReferenceResourceCategory.template,
        fileUrl: '  ',
      );
      expect(noFile.isComplete, isFalse);

      final complete = ReferenceResourceModel(
        id: 'r1',
        title: 't',
        description: 'd',
        category: ReferenceResourceCategory.template,
        fileUrl: 'https://example.com/file.pdf',
      );
      expect(complete.isComplete, isTrue);
    });

    test('fromMap parses tags, timestamps, and downloadCount', () {
      final publishedAt = DateTime.utc(2026, 1, 1);
      final updatedAt = DateTime.utc(2026, 2, 1);
      final resource = ReferenceResourceModel.fromMap(<String, dynamic>{
        'title': 'CV Template',
        'description': 'Polished CV',
        'category': 'template',
        'fileUrl': 'https://example.com/cv.pdf',
        'fileType': 'pdf',
        'tags': <String>['cv', '', 'scholarship'],
        'isPublished': false,
        'downloadCount': 17,
        'publishedAt': Timestamp.fromDate(publishedAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
      }, fallbackId: 'res-1');

      expect(resource.id, 'res-1');
      expect(resource.title, 'CV Template');
      expect(resource.category, ReferenceResourceCategory.template);
      expect(resource.tags, <String>['cv', 'scholarship']);
      expect(resource.isPublished, isFalse);
      expect(resource.downloadCount, 17);
      expect(resource.publishedAt?.millisecondsSinceEpoch,
          publishedAt.millisecondsSinceEpoch);
      expect(resource.updatedAt?.millisecondsSinceEpoch,
          updatedAt.millisecondsSinceEpoch);
    });

    test('fromMap defaults fileType to pdf and downloadCount to 0', () {
      final resource = ReferenceResourceModel.fromMap(<String, dynamic>{
        'title': 'Sample',
        'description': 'desc',
        'category': 'sample',
        'fileUrl': 'https://example.com/x',
      });
      expect(resource.fileType, 'pdf');
      expect(resource.downloadCount, 0);
      expect(resource.isPublished, isTrue);
    });

    test('fromMap falls back to other category when id is unknown', () {
      final resource = ReferenceResourceModel.fromMap(<String, dynamic>{
        'title': 'Sample',
        'description': 'desc',
        'category': 'made-up',
        'fileUrl': 'https://example.com/x',
      });
      expect(resource.category, ReferenceResourceCategory.other);
    });

    test('fromMap / toMap round-trip preserves fields', () {
      const original = ReferenceResourceModel(
        id: 'res-1',
        title: '  Sample title  ',
        description: '  Sample description  ',
        category: ReferenceResourceCategory.guide,
        fileUrl: 'https://example.com/file.pdf',
        fileType: 'PDF',
        authorName: '  Author  ',
        tags: <String>['cv', 'scholarship'],
        isPublished: false,
        downloadCount: 4,
        publishedAt: null,
      );
      final map = original.toMap();
      expect(map['fileType'], 'PDF');
      expect(map['title'], 'Sample title');
      expect(map['authorName'], 'Author');

      final restored = ReferenceResourceModel.fromMap(map, fallbackId: 'res-1');
      expect(restored.id, 'res-1');
      expect(restored.title, 'Sample title');
      expect(restored.description, 'Sample description');
      expect(restored.category, ReferenceResourceCategory.guide);
      expect(restored.fileType, 'PDF');
      expect(restored.authorName, 'Author');
      expect(restored.tags, <String>['cv', 'scholarship']);
      expect(restored.isPublished, isFalse);
      expect(restored.downloadCount, 4);
    });

    test('copyWith replaces only the supplied fields', () {
      const original = ReferenceResourceModel(
        id: 'res-1',
        title: 'Old',
        description: 'Old desc',
        category: ReferenceResourceCategory.template,
        fileUrl: 'https://example.com/a.pdf',
      );
      final updated =
          original.copyWith(title: 'New', downloadCount: 9, isPublished: false);
      expect(updated.title, 'New');
      expect(updated.description, 'Old desc');
      expect(updated.downloadCount, 9);
      expect(updated.isPublished, isFalse);
      expect(updated.fileUrl, 'https://example.com/a.pdf');
    });
  });
}
