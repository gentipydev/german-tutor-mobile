import 'package:flutter/material.dart';

import 'app_palette.dart';
import 'app_text_theme.dart';
import 'app_tokens.dart';
import 'tutor_colors.dart';

/// Single source of truth for the app's look.
/// Usage in MaterialApp:
///   theme: AppTheme.light, darkTheme: AppTheme.dark, themeMode: ThemeMode.system
abstract final class AppTheme {
  static final ThemeData light = _build(_lightScheme());
  static final ThemeData dark = _build(_darkScheme());

  static ColorScheme _lightScheme() =>
      ColorScheme.fromSeed(
        seedColor: AppPalette.seed,
        brightness: Brightness.light,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: AppPalette.lightPrimary,
        onPrimary: AppPalette.lightOnPrimary,
        primaryContainer: AppPalette.lightPrimaryContainer,
        onPrimaryContainer: AppPalette.lightOnPrimaryContainer,
        surface: AppPalette.lightSurface,
        surfaceContainerLowest: AppPalette.lightSurfaceLowest,
        surfaceContainerLow: AppPalette.lightSurfaceLow,
        surfaceContainer: AppPalette.lightSurfaceContainer,
        surfaceContainerHigh: AppPalette.lightSurfaceHigh,
        surfaceContainerHighest: AppPalette.lightSurfaceHighest,
        onSurface: AppPalette.lightOnSurface,
        onSurfaceVariant: AppPalette.lightOnSurfaceVariant,
        outline: AppPalette.lightOutline,
        outlineVariant: AppPalette.lightOutlineVariant,
      );

  static ColorScheme _darkScheme() =>
      ColorScheme.fromSeed(
        seedColor: AppPalette.seed,
        brightness: Brightness.dark,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: AppPalette.darkPrimary,
        onPrimary: AppPalette.darkOnPrimary,
        primaryContainer: AppPalette.darkPrimaryContainer,
        onPrimaryContainer: AppPalette.darkOnPrimaryContainer,
        surface: AppPalette.darkSurface,
        surfaceContainerLowest: AppPalette.darkSurfaceLowest,
        surfaceContainerLow: AppPalette.darkSurfaceLow,
        surfaceContainer: AppPalette.darkSurfaceContainer,
        surfaceContainerHigh: AppPalette.darkSurfaceHigh,
        surfaceContainerHighest: AppPalette.darkSurfaceHighest,
        onSurface: AppPalette.darkOnSurface,
        onSurfaceVariant: AppPalette.darkOnSurfaceVariant,
        outline: AppPalette.darkOutline,
        outlineVariant: AppPalette.darkOutlineVariant,
      );

  static ThemeData _build(ColorScheme scheme) {
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = buildTextTheme(base.textTheme);
    const shapeMd = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radii.md),
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: text,
      extensions: [TutorColors.from(scheme)],
      visualDensity: VisualDensity.standard, // keep 48dp tap targets

      appBarTheme: AppBarThemeData(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          textStyle: text.labelLarge,
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          textStyle: text.labelLarge,
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: text.labelLarge,
        ),
      ),

      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shapeMd,
      ),

      chipTheme: ChipThemeData(
        labelStyle: text.labelMedium,
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
      ),

      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.md,
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radii.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radii.md),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radii.lg),
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: shapeMd,
      ),

      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
