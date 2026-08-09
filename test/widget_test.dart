// ScholarBird Widget Tests
//
// Verifies the role-aware authentication entry screen renders the
// expected role chooser before the user picks a sign-in path.
//
// The ScholarBird app boots through Firebase + Supabase init code paths
// that are not relevant here, so these tests mount the LoginScreen
// directly under a bare MaterialApp. The full app boot is exercised
// by integration tests on the device.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ScholarBird/screens/auth/login_screen.dart';

/// Mounts the login screen inside a minimal MaterialApp so the role
/// chooser can be tested in isolation from the rest of the app boot.
Future<void> _pumpLogin(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      home: LoginScreen(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Login screen shows role chooser with three role tiles',
      (WidgetTester tester) async {
    await _pumpLogin(tester);

    expect(find.text('Student'), findsWidgets);
    expect(find.text('Moderator'), findsWidgets);
    expect(find.text('Admin'), findsWidgets);
  });

  testWidgets('Tapping Student reveals the student login form',
      (WidgetTester tester) async {
    await _pumpLogin(tester);

    final studentTiles = find.text('Student');
    expect(studentTiles, findsWidgets);
    await tester.tap(studentTiles.first);
    await tester.pumpAndSettle();

    expect(find.text('Sign in as Student'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('Tapping Moderator reveals the moderator login form',
      (WidgetTester tester) async {
    await _pumpLogin(tester);

    final moderatorTiles = find.text('Moderator');
    expect(moderatorTiles, findsWidgets);
    await tester.tap(moderatorTiles.first);
    await tester.pumpAndSettle();

    expect(find.text('Sign in as Moderator'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('Tapping Admin reveals the admin login form',
      (WidgetTester tester) async {
    await _pumpLogin(tester);

    final adminTiles = find.text('Admin');
    expect(adminTiles, findsWidgets);
    await tester.tap(adminTiles.first);
    await tester.pumpAndSettle();

    expect(find.text('Sign in as Admin'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });
}
