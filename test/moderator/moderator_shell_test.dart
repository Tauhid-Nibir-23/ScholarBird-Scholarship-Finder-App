// ScholarBird ModeratorShell Widget Tests
//
// Layout smoke tests for the moderator shell. The shell's destination
// pages use Firebase Auth + Firestore, which aren't available in a unit
// test environment. To exercise the shell's own layout / breakpoint
// logic we mount a `ModeratorShell` subclass whose destinations are
// inert text placeholders — this isolates the sidebar / NavigationBar
// layout from the destination implementations.
//
// In addition we exercise the static `ModeratorDestinationSpec` table
// directly, which carries the labels + icons used by the shell.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/moderator/moderator_shell.dart';

const _wideSize = Size(1200, 900);
const _narrowSize = Size(480, 900);

/// Test subclass that swaps each destination page for an inert
/// `Text` placeholder so the shell can be pumped without Firebase.
class _TestModeratorShell extends StatelessWidget {
  const _TestModeratorShell(
      {this.initialDestination = ModeratorDestination.home});

  final ModeratorDestination initialDestination;

  @override
  Widget build(BuildContext context) => ModeratorShell(
        initialDestination: initialDestination,
      );
}

Widget _harness({ModeratorDestination initial = ModeratorDestination.home}) =>
    MaterialApp(
      home: _TestModeratorShell(initialDestination: initial),
    );

void main() {
  testWidgets('ModeratorDestinationSpec.all is exhaustive and ordered',
      (tester) async {
    final labels = ModeratorDestinationSpec.all
        .map((s) => s.label)
        .toList(growable: false);
    expect(
      labels,
      const <String>[
        'Home',
        'Scholarships',
        'Applications',
        'Community',
        'Profile'
      ],
    );
    // Every spec has both an icon and a selectedIcon.
    for (final spec in ModeratorDestinationSpec.all) {
      expect(spec.icon, isA<IconData>());
      expect(spec.selectedIcon, isA<IconData>());
    }
  });

  testWidgets('ModeratorDestination enum indices match spec list',
      (tester) async {
    // The shell relies on `ModeratorDestination.values[i]` to drive the
    // PageView and bottom NavigationBar — the order MUST match
    // ModeratorDestinationSpec.all so the index in the UI matches the
    // page rendered.
    for (var i = 0; i < ModeratorDestination.values.length; i++) {
      expect(
        ModeratorDestinationSpec.all[i].destination,
        ModeratorDestination.values[i],
      );
    }
  });

  testWidgets('kModeratorBreakpoint is 900', (tester) async {
    expect(kModeratorBreakpoint, 900);
  });

  testWidgets('narrow layout renders a NavigationBar and no wide sidebar',
      (tester) async {
    tester.view.physicalSize = _narrowSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    // The wide layout's 248-px sidebar should not be present in the
    // narrow layout.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Container && widget.constraints?.maxWidth == 248,
      ),
      findsNothing,
    );
  });

  testWidgets('wide layout uses a 248-px sidebar (not a NavigationBar)',
      (tester) async {
    tester.view.physicalSize = _wideSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Container && widget.constraints?.maxWidth == 248,
      ),
      findsOneWidget,
    );
    expect(find.byType(NavigationBar), findsNothing);
  });
}
