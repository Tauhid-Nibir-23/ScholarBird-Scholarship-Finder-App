/// Unit tests for the pure-Dart pieces of `ModeratorManagementService`.
///
/// The service itself wraps Firebase Firestore + Cloud Functions, which
/// aren't available in a unit-test environment. The `ModeratorRow`
/// view-model, however, is a plain data class with derived getters
/// that map a Firestore document into a typed record. Tests below
/// cover every derived getter and the priority order documented in
/// the source.
library;

import 'package:ScholarBird/admin/services/moderator_management_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ModeratorRow.displayName', () {
    test('prefers `name` when set and non-empty', () {
      const row = ModeratorRow(
        id: 'u1',
        data: <String, dynamic>{
          'name': 'Alice',
          'displayName': 'Should not surface',
          'email': 'alice@example.com',
        },
      );
      expect(row.displayName, 'Alice');
    });

    test('falls back to `displayName` when `name` is missing', () {
      const row = ModeratorRow(
        id: 'u2',
        data: <String, dynamic>{
          'displayName': 'Bob Display',
          'email': 'bob@example.com',
        },
      );
      expect(row.displayName, 'Bob Display');
    });

    test('falls back to `email` when both name fields are empty', () {
      const row = ModeratorRow(
        id: 'u3',
        data: <String, dynamic>{
          'name': '',
          'displayName': '   ',
          'email': 'carol@example.com',
        },
      );
      expect(row.displayName, 'carol@example.com');
    });

    test('falls back to "Moderator" when no name/email is available', () {
      const row = ModeratorRow(id: 'u4', data: <String, dynamic>{});
      expect(row.displayName, 'Moderator');
    });

    test('treats whitespace-only `name` as missing and falls through', () {
      const row = ModeratorRow(
        id: 'u5',
        data: <String, dynamic>{
          'name': '   ',
          'displayName': '   ',
          'email': 'diana@example.com',
        },
      );
      // `name` is whitespace-only, `displayName` is whitespace-only,
      // so the getter falls through to `email`.
      expect(row.displayName, 'diana@example.com');
    });
  });

  group('ModeratorRow.email', () {
    test('returns the email as-is', () {
      const row = ModeratorRow(
        id: 'u1',
        data: <String, dynamic>{'email': 'alice@example.com'},
      );
      expect(row.email, 'alice@example.com');
    });

    test('returns empty string when email is missing', () {
      const row = ModeratorRow(id: 'u2', data: <String, dynamic>{});
      expect(row.email, '');
    });

    test('returns empty string when email is null', () {
      const row = ModeratorRow(
        id: 'u3',
        data: <String, dynamic>{'email': null},
      );
      expect(row.email, '');
    });
  });

  group('ModeratorRow.suspended', () {
    test('is true when suspended=true', () {
      const row = ModeratorRow(
        id: 'u1',
        data: <String, dynamic>{'suspended': true},
      );
      expect(row.suspended, isTrue);
    });

    test('is false when suspended=false', () {
      const row = ModeratorRow(
        id: 'u2',
        data: <String, dynamic>{'suspended': false},
      );
      expect(row.suspended, isFalse);
    });

    test('is false when suspended is missing', () {
      const row = ModeratorRow(id: 'u3', data: <String, dynamic>{});
      expect(row.suspended, isFalse);
    });

    test('is false when suspended is a non-bool truthy value', () {
      const row = ModeratorRow(
        id: 'u4',
        data: <String, dynamic>{'suspended': 'true'},
      );
      expect(row.suspended, isFalse);
    });
  });

  group('ModeratorRow.lastLogin', () {
    test('returns DateTime when stored as a Firestore Timestamp', () {
      final ts = Timestamp.fromDate(DateTime.utc(2024, 6, 1, 12));
      final row = ModeratorRow(
        id: 'u1',
        data: <String, dynamic>{'lastLogin': ts},
      );
      expect(row.lastLogin, isNotNull);
      expect(row.lastLogin!.toUtc(), DateTime.utc(2024, 6, 1, 12));
    });

    test('returns DateTime when stored as a DateTime', () {
      final dt = DateTime.utc(2024, 6, 1, 12);
      final row = ModeratorRow(
        id: 'u2',
        data: <String, dynamic>{'lastLogin': dt},
      );
      expect(row.lastLogin, dt);
    });

    test('returns null when lastLogin is missing or unsupported', () {
      const row = ModeratorRow(id: 'u3', data: <String, dynamic>{});
      expect(row.lastLogin, isNull);

      const weird = ModeratorRow(
        id: 'u4',
        data: <String, dynamic>{'lastLogin': '2024-06-01'},
      );
      expect(weird.lastLogin, isNull);
    });
  });

  group('ModeratorRow.moderatorSince', () {
    test('returns DateTime when stored as a Timestamp', () {
      final ts = Timestamp.fromDate(DateTime.utc(2023, 1, 15));
      final row = ModeratorRow(
        id: 'u1',
        data: <String, dynamic>{'moderatorSince': ts},
      );
      expect(row.moderatorSince, isNotNull);
      expect(row.moderatorSince!.toUtc(), DateTime.utc(2023, 1, 15));
    });

    test('returns DateTime when stored as a DateTime', () {
      final dt = DateTime.utc(2023, 1, 15);
      final row = ModeratorRow(
        id: 'u2',
        data: <String, dynamic>{'moderatorSince': dt},
      );
      expect(row.moderatorSince, dt);
    });

    test('returns null when missing', () {
      const row = ModeratorRow(id: 'u3', data: <String, dynamic>{});
      expect(row.moderatorSince, isNull);
    });
  });

  group('ModeratorSort + ModeratorStatusFilter', () {
    test('ModeratorSort has the documented values', () {
      expect(ModeratorSort.values, <ModeratorSort>[
        ModeratorSort.newest,
        ModeratorSort.name,
        ModeratorSort.lastLogin,
      ]);
    });

    test('ModeratorStatusFilter has the documented values', () {
      expect(ModeratorStatusFilter.values, <ModeratorStatusFilter>[
        ModeratorStatusFilter.all,
        ModeratorStatusFilter.active,
        ModeratorStatusFilter.suspended,
      ]);
    });
  });
}
