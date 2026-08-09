import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Structural assertions for `firestore.rules`.
///
/// The admin panel uses `firestore.collectionGroup('applications').snapshots()`
/// in three places (`application_page.dart`, `dashboard_page.dart`,
/// `analytics_page.dart`). A collectionGroup query needs an explicit
/// `allow read` on the matching path at the top level of the rules file —
/// otherwise the rules engine treats the wildcard match as not authorized.
///
/// These tests load the actual `firestore.rules` file and assert that the
/// required clauses are present and in the expected shape. They run with
/// `flutter test` (no Firebase emulator needed) and fail loudly if anyone
/// regresses the fix that resolved the "Could not load applications:
/// [cloud_firestore/permission-denied]" error in the admin panel.
void main() {
  final rulesFile = File('firestore.rules');
  if (!rulesFile.existsSync()) {
    // Skip gracefully if running from a different working directory.
    return;
  }
  final rules = rulesFile.readAsStringSync();

  group('firestore.rules — admin applications access', () {
    test('declares an admin role check helper', () {
      expect(rules, contains('function isAdmin('));
      expect(rules, contains("'admin'"));
    });

    test(
      'has an explicit root-level read rule for users/{userId}/applications',
      () {
        // Find the top-level `match /users/{userId}/applications/{applicationId}`
        // clause. It must grant `allow read` so collectionGroup queries
        // emitted by the admin panel succeed.
        final topLevelReadRule = RegExp(
          r'match\s+/users/\{userId\}/applications/\{applicationId\}\s*\{[^}]*allow\s+read',
          multiLine: true,
        );
        expect(
          topLevelReadRule.hasMatch(rules),
          isTrue,
          reason:
              'Expected a top-level rule granting read access on '
              '/users/{userId}/applications/{applicationId} so that '
              'firestore.collectionGroup("applications") works for admins.',
        );
      },
    );

    test(
      'top-level read rule allows admins',
      () {
        // Pull out the users/{userId}/applications block and assert it
        // mentions the admin helper.
        final block = _extractUsersApplicationsBlock(rules);
        expect(block, isNotNull,
            reason: 'Top-level users/{userId}/applications rule missing.');
        expect(block, contains('isAdmin()'));
      },
    );

    test(
      'top-level read rule allows moderators',
      () {
        final block = _extractUsersApplicationsBlock(rules);
        expect(block, isNotNull);
        expect(block, contains('isModerator()'));
      },
    );

    test(
      'top-level read rule allows the owning user',
      () {
        final block = _extractUsersApplicationsBlock(rules);
        expect(block, isNotNull);
        // The owning user should be able to read their own applications.
        expect(
          block,
          anyOf(
            contains('ownsUser('),
            contains('isOwner('),
            contains('auth.uid == userId'),
          ),
        );
      },
    );

    test(
      'top-level users/{userId} block grants admin read on user docs',
      () {
        // The isAdmin() helper reads users/{auth.uid} to learn the role.
        // If admins can't read their own user doc, the recursive get() in
        // isAdmin() throws permission-denied and every rule that depends
        // on it fails — including the applications read rule.
        final userBlock = RegExp(
          r'match\s+/users/\{userId\}\s*\{[^}]*allow\s+read[^}]*isAdmin\(',
          multiLine: true,
        );
        expect(
          userBlock.hasMatch(rules),
          isTrue,
          reason:
              'Admins must be allowed to read any user document so that '
              'isAdmin() can evaluate without a permission-denied error.',
        );
      },
    );

    test(
      'preserves write rules on nested applications block',
      () {
        // The original nested rule inside `match /users/{userId}` still
        // must handle create/update/delete for non-admin write paths
        // (the owner writing their own application).
        final nestedWrite = RegExp(
          r'match\s+/users/\{userId\}\s*\{[\s\S]*?match\s+/applications/\{applicationId\}[\s\S]*?allow\s+create[\s\S]*?allow\s+update[\s\S]*?allow\s+delete',
        );
        expect(nestedWrite.hasMatch(rules), isTrue,
            reason:
                'Nested /users/{userId}/applications rule must still grant '
                'create/update/delete for the application owner.');
      },
    );
  });
}

/// Returns the body of the top-level
/// `match /users/{userId}/applications/{applicationId}` rule, or null.
String? _extractUsersApplicationsBlock(String rules) {
  final startMatch = RegExp(
    r'match\s+/users/\{userId\}/applications/\{applicationId\}\s*\{',
  ).firstMatch(rules);
  if (startMatch == null) return null;

  // Walk the string from the opening brace, counting brace depth.
  final start = startMatch.end - 1; // index of '{'
  var depth = 0;
  for (var i = start; i < rules.length; i++) {
    final ch = rules[i];
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) {
        return rules.substring(start, i + 1);
      }
    }
  }
  return null;
}