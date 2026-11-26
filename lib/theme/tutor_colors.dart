import 'package:flutter/material.dart';

import 'app_palette.dart';

/// App-specific color roles that Material's ColorScheme doesn't have.
/// Read with `context.tutorColors` (see theme_context.dart).
@immutable
class TutorColors extends ThemeExtension<TutorColors> {
  const TutorColors({
    required this.correction,
    required this.onCorrection,
    required this.correctionContainer,
    required this.onCorrectionContainer,
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.orbIdle,
    required this.orbListening,
    required this.orbThinking,
    required this.orbSpeaking,
    required this.ambientGlow,
    required this.ambientWashTop,
    required this.ambientWashBottom,
  });

  final Color correction;
  final Color onCorrection;
  final Color correctionContainer;
  final Color onCorrectionContainer;
  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color orbIdle;
  final Color orbListening;
  final Color orbThinking;
  final Color orbSpeaking;

  /// Lesson backdrop: the soft glow behind the tutor, and the vertical wash
  /// behind the whole screen (see widgets/ambient_backdrop.dart).
  final Color ambientGlow;
  final Color ambientWashTop;
  final Color ambientWashBottom;

  /// Orb tokens point at existing roles, so the orb always matches the theme.
  factory TutorColors.from(ColorScheme scheme) {
    final light = scheme.brightness == Brightness.light;
    final success = light ? AppPalette.lightSuccess : AppPalette.darkSuccess;
    return TutorColors(
      correction: light
          ? AppPalette.lightCorrection
          : AppPalette.darkCorrection,
      onCorrection: light
          ? AppPalette.lightOnCorrection
          : AppPalette.darkOnCorrection,
      correctionContainer: light
          ? AppPalette.lightCorrectionContainer
          : AppPalette.darkCorrectionContainer,
      onCorrectionContainer: light
          ? AppPalette.lightOnCorrectionContainer
          : AppPalette.darkOnCorrectionContainer,
      success: success,
      onSuccess: light ? AppPalette.lightOnSuccess : AppPalette.darkOnSuccess,
      successContainer: light
          ? AppPalette.lightSuccessContainer
          : AppPalette.darkSuccessContainer,
      onSuccessContainer: light
          ? AppPalette.lightOnSuccessContainer
          : AppPalette.darkOnSuccessContainer,
      orbIdle: scheme.primaryContainer,
      orbListening: success,
      orbThinking: scheme.primary.withValues(alpha: 0.6),
      orbSpeaking: scheme.primary,
      ambientGlow: light
          ? AppPalette.lightAmbientGlow
          : AppPalette.darkAmbientGlow,
      ambientWashTop: light
          ? AppPalette.lightAmbientWashTop
          : AppPalette.darkAmbientWashTop,
      ambientWashBottom: light
          ? AppPalette.lightAmbientWashBottom
          : AppPalette.darkAmbientWashBottom,
    );
  }

  @override
  TutorColors copyWith({
    Color? correction,
    Color? onCorrection,
    Color? correctionContainer,
    Color? onCorrectionContainer,
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? orbIdle,
    Color? orbListening,
    Color? orbThinking,
    Color? orbSpeaking,
    Color? ambientGlow,
    Color? ambientWashTop,
    Color? ambientWashBottom,
  }) {
    return TutorColors(
      correction: correction ?? this.correction,
      onCorrection: onCorrection ?? this.onCorrection,
      correctionContainer: correctionContainer ?? this.correctionContainer,
      onCorrectionContainer:
          onCorrectionContainer ?? this.onCorrectionContainer,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      orbIdle: orbIdle ?? this.orbIdle,
      orbListening: orbListening ?? this.orbListening,
      orbThinking: orbThinking ?? this.orbThinking,
      orbSpeaking: orbSpeaking ?? this.orbSpeaking,
      ambientGlow: ambientGlow ?? this.ambientGlow,
      ambientWashTop: ambientWashTop ?? this.ambientWashTop,
      ambientWashBottom: ambientWashBottom ?? this.ambientWashBottom,
    );
  }

  /// Required so colors animate smoothly when switching light <-> dark.
  @override
  TutorColors lerp(ThemeExtension<TutorColors>? other, double t) {
    if (other is! TutorColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return TutorColors(
      correction: l(correction, other.correction),
      onCorrection: l(onCorrection, other.onCorrection),
      correctionContainer: l(correctionContainer, other.correctionContainer),
      onCorrectionContainer: l(
        onCorrectionContainer,
        other.onCorrectionContainer,
      ),
      success: l(success, other.success),
      onSuccess: l(onSuccess, other.onSuccess),
      successContainer: l(successContainer, other.successContainer),
      onSuccessContainer: l(onSuccessContainer, other.onSuccessContainer),
      orbIdle: l(orbIdle, other.orbIdle),
      orbListening: l(orbListening, other.orbListening),
      orbThinking: l(orbThinking, other.orbThinking),
      orbSpeaking: l(orbSpeaking, other.orbSpeaking),
      ambientGlow: l(ambientGlow, other.ambientGlow),
      ambientWashTop: l(ambientWashTop, other.ambientWashTop),
      ambientWashBottom: l(ambientWashBottom, other.ambientWashBottom),
    );
  }
}
