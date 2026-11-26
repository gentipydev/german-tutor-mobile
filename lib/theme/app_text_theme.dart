import 'package:flutter/material.dart';

/// Font family names. Must match the `family:` entries in pubspec.yaml.
abstract final class AppFonts {
  static const display = 'Nunito';
  static const reading = 'AtkinsonHyperlegibleNext';
  static const fallback = <String>['Roboto', 'sans-serif'];
}

/// Builds the TextTheme from Material 3's scale, overriding only what we
/// change. Colors are applied later by ThemeData, so none are set here.
TextTheme buildTextTheme(TextTheme base) {
  TextStyle display(TextStyle? s, double size, double height) => s!.copyWith(
        fontFamily: AppFonts.display,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: height,
        letterSpacing: 0,
      );

  TextStyle reading(TextStyle? s, double size, FontWeight weight, double height) =>
      s!.copyWith(
        fontFamily: AppFonts.reading,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: 0, // M3 defaults are tuned for Roboto
      );

  // Apply the reading family to everything first, then override the scale.
  final b = base.apply(
    fontFamily: AppFonts.reading,
    fontFamilyFallback: AppFonts.fallback,
  );

  return b.copyWith(
    displaySmall: display(b.displaySmall, 36, 1.2),
    headlineMedium: display(b.headlineMedium, 28, 1.25),
    titleLarge: display(b.titleLarge, 22, 1.3),
    titleMedium: reading(b.titleMedium, 16, FontWeight.w700, 1.4),
    bodyLarge: reading(b.bodyLarge, 18, FontWeight.w400, 1.5), // live transcript
    bodyMedium: reading(b.bodyMedium, 16, FontWeight.w400, 1.5),
    bodySmall: reading(b.bodySmall, 14, FontWeight.w400, 1.45),
    labelLarge: reading(b.labelLarge, 16, FontWeight.w700, 1.2),
    labelMedium: reading(b.labelMedium, 14, FontWeight.w700, 1.2),
  );
}
