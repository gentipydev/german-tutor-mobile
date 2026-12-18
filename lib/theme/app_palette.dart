import 'package:flutter/material.dart';

/// Raw color tokens. ONLY the theme files may import this.
/// Widgets read colors from `Theme.of(context)`, never from here.
///
/// Every text pairing is WCAG AA (>= 4.5:1). See
/// test/theme/contrast_test.dart, which fails the build if one regresses.
abstract final class AppPalette {
  static const seed = Color(0xFF3B4CCA);

  // ---------- Light ----------
  static const lightPrimary = Color(0xFF3B4CCA);
  static const lightOnPrimary = Color(0xFFFFFFFF);
  static const lightPrimaryContainer = Color(0xFFDEE0FF);
  static const lightOnPrimaryContainer = Color(0xFF0E1660);

  static const lightSurface = Color(0xFFFAF8F3); // warm paper
  static const lightSurfaceLowest = Color(0xFFFFFFFF);
  static const lightSurfaceLow = Color(0xFFF5F2EB);
  static const lightSurfaceContainer = Color(0xFFF0ECE4);
  static const lightSurfaceHigh = Color(0xFFEBE6DD);
  static const lightSurfaceHighest = Color(0xFFE6E1D7);
  static const lightOnSurface = Color(0xFF1D1F2A);
  static const lightOnSurfaceVariant = Color(0xFF4A4D5C);
  static const lightOutline = Color(0xFF767988);
  static const lightOutlineVariant = Color(0xFFCFCAC0);

  static const lightCorrection = Color(0xFF8A5300);
  static const lightOnCorrection = Color(0xFFFFFFFF);
  static const lightCorrectionContainer = Color(0xFFFFE0B2);
  static const lightOnCorrectionContainer = Color(0xFF2E1A00);

  static const lightSuccess = Color(0xFF2E7D5B);
  static const lightOnSuccess = Color(0xFFFFFFFF);
  static const lightSuccessContainer = Color(0xFFCDEEDC);
  static const lightOnSuccessContainer = Color(0xFF062616);

  // The orb recording a take (Probe, 2026-12-18): a warm, muted coral, far
  // from the correction's amber and from the sage, and no alarm red; its
  // stop sign white.
  static const lightOrbRecording = Color(0xFFD06B57);
  static const lightOnOrbRecording = Color(0xFFFFFFFF);

  // Lesson backdrop: a warm studio glow behind the tutor, on a paper wash
  // that's a touch brighter at the top, as if lit from above.
  static const lightAmbientGlow = Color(0xFFF3D7AE); // cream-amber
  static const lightAmbientWashTop = Color(0xFFFCFBF8);
  static const lightAmbientWashBottom = Color(0xFFF3EEE5);

  // Notebook (NOTEBOOK_HANDOFF.md §3.6). Article chips in a soft palette,
  // the usual der/die/das blue, red, green with
  // red never used: der mist blue, die apricot, das sage. A soft fill, dark
  // ink, an edge of the same hue. "Wird besser": honey.
  static const lightArticleDer = Color(0xFF97C1DB);
  static const lightOnArticleDer = Color(0xFF0D2636);
  static const lightArticleDerEdge = Color(0xFF3A6E92);
  static const lightArticleDie = Color(0xFFECAE8E);
  static const lightOnArticleDie = Color(0xFF3A1606);
  static const lightArticleDieEdge = Color(0xFFA4542B);
  static const lightArticleDas = Color(0xFF95CAAF);
  static const lightOnArticleDas = Color(0xFF0B2B1C);
  static const lightArticleDasEdge = Color(0xFF3B7759);
  static const lightImproving = Color(0xFF94650F);
  static const lightImprovingContainer = Color(0xFFF6E3BF);
  static const lightOnImprovingContainer = Color(0xFF3A2700);

  // ---------- Dark ----------
  static const darkPrimary = Color(0xFFB7C0FF);
  static const darkOnPrimary = Color(0xFF1A237E);
  static const darkPrimaryContainer = Color(0xFF2C3699);
  static const darkOnPrimaryContainer = Color(0xFFDEE0FF);

  static const darkSurface = Color(0xFF12141C); // night blue, not pure black
  static const darkSurfaceLowest = Color(0xFF0D0F15);
  static const darkSurfaceLow = Color(0xFF181A23);
  static const darkSurfaceContainer = Color(0xFF1C1F29);
  static const darkSurfaceHigh = Color(0xFF262935);
  static const darkSurfaceHighest = Color(0xFF323543);
  static const darkOnSurface = Color(0xFFE6E7EF);
  static const darkOnSurfaceVariant = Color(0xFFB9BBC8);
  static const darkOutline = Color(0xFF8D90A0);
  static const darkOutlineVariant = Color(0xFF3E4150);

  static const darkCorrection = Color(0xFFF5B95C);
  static const darkOnCorrection = Color(0xFF2E1A00);
  static const darkCorrectionContainer = Color(0xFF5C3A00);
  static const darkOnCorrectionContainer = Color(0xFFFFE0B2);

  static const darkSuccess = Color(0xFF74CFA3);
  static const darkOnSuccess = Color(0xFF00391F);
  static const darkSuccessContainer = Color(0xFF0F4D33);
  static const darkOnSuccessContainer = Color(0xFFCDEEDC);

  static const darkOrbRecording = Color(0xFFF0A08A);
  static const darkOnOrbRecording = Color(0xFF3D1409);

  static const darkAmbientGlow = Color(0xFF2C346B); // soft indigo
  static const darkAmbientWashTop = Color(0xFF171A27);
  static const darkAmbientWashBottom = Color(0xFF0E1016);

  static const darkArticleDer = Color(0xFF24485F);
  static const darkOnArticleDer = Color(0xFFDDEEF8);
  static const darkArticleDerEdge = Color(0xFF97C1DB);
  static const darkArticleDie = Color(0xFF5E3524);
  static const darkOnArticleDie = Color(0xFFFCE3D6);
  static const darkArticleDieEdge = Color(0xFFECAE8E);
  static const darkArticleDas = Color(0xFF204C39);
  static const darkOnArticleDas = Color(0xFFD8F1E4);
  static const darkArticleDasEdge = Color(0xFF95CAAF);
  static const darkImproving = Color(0xFFE6B875);
  static const darkImprovingContainer = Color(0xFF4A3A12);
  static const darkOnImprovingContainer = Color(0xFFF8E7C4);
}
