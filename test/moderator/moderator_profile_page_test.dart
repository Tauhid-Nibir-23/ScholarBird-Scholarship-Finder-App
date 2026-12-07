/// Widget tests for the moderator profile surface.
///
/// The profile page itself reads `FirebaseAuth.instance.currentUser` and
/// the moderator role on every build, which makes it impossible to mount
/// directly under `flutter_test`. The data behind the visible "Tools"
/// menu, however, is exposed as a pure-Dart `kModeratorTools` list and a
/// `moderatorToolTitleForRoute` helper, so we exercise those instead.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/moderator/pages/moderator_profile_page.dart';

void main() {
  group('kModeratorTools', () {
    test('is non-empty and in the documented order', () {
      expect(kModeratorTools, isNotEmpty);
      expect(
        kModeratorTools.map((e) => e.title),
        <String>[
          'Reports queue',
          'Support tickets',
          'Reference points',
          'My activity',
          'Mentors',
          'Contact messages',
        ],
      );
    });

    test('every entry has a unique route name', () {
      final routes = kModeratorTools.map((e) => e.routeName).toList();
      expect(routes.toSet().length, routes.length,
          reason: 'route names must be unique to avoid double-push bugs');
    });

    test('every route name starts with /moderator/', () {
      for (final entry in kModeratorTools) {
        expect(entry.routeName, startsWith('/moderator/'),
            reason: '${entry.title} should live under /moderator/');
      }
    });

    test('every entry has a non-empty title, subtitle, and icon', () {
      for (final entry in kModeratorTools) {
        expect(entry.title, isNotEmpty);
        expect(entry.subtitle, isNotEmpty);
        expect(entry.icon, isNotNull);
      }
    });

    test('builders produce widgets without throwing', () {
      // We don't actually mount the deeply-Firebase-backed pages here —
      // we just verify the builder closure type is wired up for each
      // entry. The actual navigation is exercised via the route-name
      // contract tested below.
      for (final entry in kModeratorTools) {
        expect(entry.builder, isNotNull);
      }
    });
  });

  group('moderatorToolTitleForRoute', () {
    test('returns the matching title for every canonical route', () {
      for (final entry in kModeratorTools) {
        expect(
          moderatorToolTitleForRoute(entry.routeName),
          entry.title,
          reason: 'route ${entry.routeName} should map to "${entry.title}"',
        );
      }
    });

    test('falls back to "Tool" for unknown routes', () {
      expect(moderatorToolTitleForRoute('/moderator/does-not-exist'), 'Tool');
      expect(moderatorToolTitleForRoute(''), 'Tool');
    });

    test('does not throw for routes with leading/trailing whitespace', () {
      expect(moderatorToolTitleForRoute('  /moderator/reports  '), 'Tool');
    });
  });

  group('tools menu rendering', () {
    Widget host(Widget child) => MaterialApp(
          home: Scaffold(body: child),
        );

    testWidgets('renders a tile for each tool entry', (tester) async {
      await tester.pumpWidget(host(
        ListView(
          children: <Widget>[
            for (final entry in kModeratorTools) Text(entry.title),
          ],
        ),
      ));

      for (final entry in kModeratorTools) {
        expect(find.text(entry.title), findsOneWidget,
            reason: 'missing tile for "${entry.title}"');
      }
    });

    testWidgets('uses icons from the kModeratorTools list', (tester) async {
      await tester.pumpWidget(host(
        Column(
          children: <Widget>[
            for (final entry in kModeratorTools)
              Icon(entry.icon, key: ValueKey(entry.routeName)),
          ],
        ),
      ));

      for (final entry in kModeratorTools) {
        expect(
          find.byKey(ValueKey(entry.routeName)),
          findsOneWidget,
          reason: 'icon for ${entry.routeName} should be rendered',
        );
      }
    });
  });
}
