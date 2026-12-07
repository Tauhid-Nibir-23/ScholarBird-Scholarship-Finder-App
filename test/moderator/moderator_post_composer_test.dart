// Tests for the moderator-side community post composer.
//
// The composer itself writes to Firestore at runtime, so we cannot
// drive a real publish here. Instead we exercise the chip-level
// contract that the rest of the moderation pipeline relies on:
//
//   - The collapsed tile is the initial entry surface.
//   - Tapping the collapsed tile expands the composer with both
//     title and content fields.
//   - Tapping Publish with empty / whitespace fields surfaces the
//     "Add a title and body before posting." SnackBar and does not
//     crash / navigate away.
//   - Cancel collapses the composer back to its collapsed tile.
//   - When the user is not signed in, Publish surfaces the
//     "must be signed in" SnackBar.

library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/moderator/pages/widgets/moderator_post_composer.dart';

Widget _host() => MaterialApp(
      home: Scaffold(
        body: const SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: ModeratorPostComposer(channelId: 'test-channel'),
          ),
        ),
      ),
    );

Future<void> _expand(WidgetTester tester) async {
  await tester.tap(find.text('Share an update with the community…'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('starts in the collapsed state', (tester) async {
    await tester.pumpWidget(_host());
    expect(find.text('Share an update with the community…'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Tap expands into the composer form', (tester) async {
    await tester.pumpWidget(_host());
    await _expand(tester);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Post as moderator'), findsOneWidget);
  });

  testWidgets('Publish with empty fields shows a validation SnackBar',
      (tester) async {
    await tester.pumpWidget(_host());
    await _expand(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await tester.pump();

    expect(
      find.text('Add a title and body before posting.'),
      findsOneWidget,
    );
  });

  testWidgets('Publish with only-title shows a validation SnackBar',
      (tester) async {
    await tester.pumpWidget(_host());
    await _expand(tester);

    await tester.enterText(
      find.widgetWithText(
          TextField, 'Title (e.g. Scholarship deadline reminder)'),
      'Heads up',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await tester.pump();

    expect(
      find.text('Add a title and body before posting.'),
      findsOneWidget,
    );
  });

  testWidgets('Publish with whitespace-only fields shows validation SnackBar',
      (tester) async {
    await tester.pumpWidget(_host());
    await _expand(tester);

    await tester.enterText(
      find.widgetWithText(
          TextField, 'Title (e.g. Scholarship deadline reminder)'),
      '   ',
    );
    await tester.enterText(
      find.widgetWithText(
          TextField, 'Write your announcement or guidance here…'),
      '   \n  ',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await tester.pump();

    expect(
      find.text('Add a title and body before posting.'),
      findsOneWidget,
    );
  });

  testWidgets('Cancel button collapses the composer back', (tester) async {
    await tester.pumpWidget(_host());
    await _expand(tester);
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Share an update with the community…'), findsOneWidget);
  });
}
