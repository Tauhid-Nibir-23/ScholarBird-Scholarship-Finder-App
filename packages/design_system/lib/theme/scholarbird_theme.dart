import 'package:flutter/material.dart';

import '../colors/scholarbird_colors.dart';
import '../spacing/scholarbird_spacing.dart';
import '../typography/scholarbird_typography.dart';

abstract final class ScholarBirdTheme {
  static const _radius = 12.0;

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: ScholarBirdColors.primary,
      brightness: Brightness.light,
      primary: ScholarBirdColors.primary,
      onPrimary: Colors.white,
      secondary: ScholarBirdColors.primaryDark,
      onSecondary: Colors.white,
      surface: ScholarBirdColors.surface,
      onSurface: ScholarBirdColors.ink,
      error: AppColors.danger,
      onError: Colors.white,
      outline: ScholarBirdColors.border,
    );

    final textTheme = Typography.material2021()
        .black
        .apply(
          fontFamily: AppText.fontFamily,
          fontFamilyFallback: AppText.fontFamilyFallback,
          bodyColor: ScholarBirdColors.ink,
          displayColor: ScholarBirdColors.ink,
        )
        .copyWith(
          headlineSmall: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            fontFamilyFallback: AppText.fontFamilyFallback,
            height: 1.25,
          ),
          titleLarge: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          titleMedium: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          titleSmall: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          bodyLarge: const TextStyle(
            fontSize: 16,
            height: 1.5,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          bodyMedium: const TextStyle(
            fontSize: 14,
            height: 1.45,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          bodySmall: const TextStyle(
            fontSize: 12,
            height: 1.4,
            color: ScholarBirdColors.muted,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          labelLarge: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
          labelMedium: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: AppText.fontFamilyFallback,
          ),
        );

    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(_radius),
      borderSide: const BorderSide(color: ScholarBirdColors.border),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: AppText.fontFamily,
      fontFamilyFallback: AppText.fontFamilyFallback,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: ScholarBirdColors.background,
      focusColor: ScholarBirdColors.focusRing.withValues(alpha: 0.16),
      hoverColor: ScholarBirdColors.primary.withValues(alpha: 0.05),
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: ScholarBirdColors.surface,
        foregroundColor: ScholarBirdColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: ScholarBirdColors.border)),
        titleTextStyle: TextStyle(
          fontFamily: AppText.fontFamily,
          fontFamilyFallback: AppText.fontFamilyFallback,
          color: ScholarBirdColors.ink,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: ScholarBirdColors.ink),
      ),
      cardTheme: CardThemeData(
        color: ScholarBirdColors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: ScholarBirdColors.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ScholarBirdColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ScholarBirdColors.border),
        ),
        titleTextStyle: AppText.title,
      ),
      dividerTheme: const DividerThemeData(
        color: ScholarBirdColors.border,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: ScholarBirdColors.surfaceSubtle,
        selectedColor: ScholarBirdColors.primarySoft,
        side: const BorderSide(color: ScholarBirdColors.border),
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: ScholarBirdColors.ink,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor:
            WidgetStateProperty.all(ScholarBirdColors.surfaceSubtle),
        dataRowMinHeight: 52,
        dataRowMaxHeight: 68,
        headingTextStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: ScholarBirdColors.ink,
        ),
        dataTextStyle: const TextStyle(
          fontSize: 13,
          color: ScholarBirdColors.ink,
        ),
        dividerThickness: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ScholarBirdColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: ScholarBirdColors.primarySoft,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? ScholarBirdColors.primaryDark
                : ScholarBirdColors.body,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? ScholarBirdColors.primaryDark
                : ScholarBirdColors.body,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ScholarBirdColors.ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: WidgetStateProperty.all(false),
        radius: const Radius.circular(8),
        thickness: WidgetStateProperty.all(6),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: ScholarBirdColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
              ScholarBirdColors.primary.withValues(alpha: .42),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: ScholarBirdSpacing.medium,
            vertical: ScholarBirdSpacing.small,
          ),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: ScholarBirdColors.primary,
          padding: const EdgeInsets.symmetric(
            horizontal: ScholarBirdSpacing.medium,
            vertical: ScholarBirdSpacing.small,
          ),
          textStyle: textTheme.labelLarge,
          side: const BorderSide(color: ScholarBirdColors.primary),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          foregroundColor: ScholarBirdColors.primary,
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ScholarBirdColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: ScholarBirdSpacing.medium,
          vertical: ScholarBirdSpacing.medium,
        ),
        labelStyle:
            textTheme.bodyMedium?.copyWith(color: ScholarBirdColors.body),
        hintStyle:
            textTheme.bodyMedium?.copyWith(color: ScholarBirdColors.muted),
        enabledBorder: outline,
        focusedBorder: outline.copyWith(
          borderSide:
              const BorderSide(color: ScholarBirdColors.focusRing, width: 2),
        ),
        errorBorder: outline.copyWith(
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: outline.copyWith(
          borderSide: const BorderSide(color: AppColors.danger, width: 2),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: ScholarBirdColors.primary,
      ),
    );
  }
}
