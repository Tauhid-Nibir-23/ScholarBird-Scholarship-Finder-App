// ScholarBird ReportContentDialog Widget Tests
//
// Smoke tests for the user-facing report dialog. We exercise the
// validation error path only — the success path goes through
// `ReportsService.submitUserReport` which needs Firebase Auth and is
// not available in a widget unit test.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/models/moderation/report_content_type.dart';
import 'package:ScholarBird/moderator/report_content_dialog.dart';

Future<void> _pumpDialog(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () => showReportContentDialog(
              context,
              contentType: ReportContentType.scholarship,
              contentId: 's1',
              contentTitle: 'Test scholarship',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders title, reason + priority dropdowns, description field',
      (tester) async {
    await _pumpDialog(tester);

    expect(find.text('Report content'), findsOneWidget);
    expect(find.text('Test scholarship'), findsOneWidget);
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('Priority'), findsOneWidget);
    expect(find.text('What happened?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('File report'), findsOneWidget);
  });

  testWidgets('shows validation error when description is too short',
      (tester) async {
    await _pumpDialog(tester);

    // Tap "File report" without entering any description.
    await tester.tap(find.text('File report'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('at least 10 chars'),
      findsOneWidget,
    );
    // Dialog is still on screen.
    expect(find.text('Report content'), findsOneWidget);
  });

  testWidgets('accepts whitespace-only description and shows error',
      (tester) async {
    await _pumpDialog(tester);

    await tester.enterText(
      find.byType(TextField),
      '         ', // 9 spaces
    );
    await tester.tap(find.text('File report'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('at least 10 chars'),
      findsOneWidget,
    );
  });

  testWidgets('Cancel button pops the dialog without submitting',
      (tester) async {
    await _pumpDialog(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Report content'), findsNothing);
  });
}
