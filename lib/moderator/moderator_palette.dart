/// Visual primitives for the Moderator Panel. The palette mirrors
/// the ScholarBird blue/white brand (see [ScholarBirdColors]) so the
/// moderator surface feels native to the rest of the product instead
/// of looking like a third-party console.
///
/// `primary` and `primaryDark` are the same hex values used in
/// `lib/theme/scholarbird_theme.dart`. Updating those there will not
/// propagate here — keep the two files in sync if the brand shifts.
library;

import 'package:flutter/material.dart';

class ModeratorPalette {
  const ModeratorPalette._();

  /// ScholarBird blue — matches `ScholarBirdColors.primary`.
  static const primary = Color(0xFF5B7AE8);

  /// Hover / pressed state for the primary blue.
  static const primaryDark = Color(0xFF3D5AC1);

  /// Soft surface background used behind cards.
  static const background = Color(0xFFF5F7FB);

  /// Pure white surfaces (cards, tables, sidebars).
  static const surface = Colors.white;

  /// Strong text on light surfaces.
  static const heading = Color(0xFF1A1A2E);

  /// Secondary / body text.
  static const body = Color(0xFF6B7A95);

  /// Light divider / border line.
  static const border = Color(0xFFE5E7EB);

  /// Amber for warnings / pending states.
  static const warning = Color(0xFFE08A1A);

  /// Red for destructive actions / hidden states.
  static const danger = Color(0xFFD14848);

  /// Green for success / verified states.
  static const success = Color(0xFF2DAA6E);
}

class ModeratorTheme {
  const ModeratorTheme._();

  static ThemeData data(BuildContext context) => Theme.of(context).copyWith(
        scaffoldBackgroundColor: ModeratorPalette.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: ModeratorPalette.background,
          foregroundColor: ModeratorPalette.heading,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        textTheme: Theme.of(context).textTheme.apply(
              bodyColor: ModeratorPalette.body,
              displayColor: ModeratorPalette.heading,
            ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 16,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: ModeratorPalette.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: ModeratorPalette.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: ModeratorPalette.primary,
              width: 1.5,
            ),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: ModeratorPalette.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
}

class ModeratorSurface extends StatelessWidget {
  const ModeratorSurface({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(20),
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: ModeratorPalette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ModeratorPalette.border),
        ),
        child: child,
      );
}
