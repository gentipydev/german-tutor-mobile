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
    required this.orbRecording,
    required this.onOrbRecording,
    required this.ambientGlow,
    required this.ambientWashTop,
    required this.ambientWashBottom,
    required this.articleDer,
    required this.onArticleDer,
    required this.articleDerEdge,
    required this.articleDie,
    required this.onArticleDie,
    required this.articleDieEdge,
    required this.articleDas,
    required this.onArticleDas,
    required this.articleDasEdge,
    required this.improving,
    required this.improvingContainer,
    required this.onImprovingContainer,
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

  /// The orb recording a take (Probe, 2026-12-18), and its stop sign.
  final Color orbRecording, onOrbRecording;

  /// Lesson backdrop: the soft glow behind the tutor, and the vertical wash
  /// behind the whole screen (see widgets/ambient_backdrop.dart).
  final Color ambientGlow;
  final Color ambientWashTop;
  final Color ambientWashBottom;

  /// The notebook's article chips (der, die, das): a soft fill, its ink,
  /// and an edge that holds 3:1 on the page.
  final Color articleDer, onArticleDer, articleDerEdge;
  final Color articleDie, onArticleDie, articleDieEdge;
  final Color articleDas, onArticleDas, articleDasEdge;

  /// Those of [article] (der, die or das).
  ({Color fill, Color ink, Color edge}) ofArticle(String article) =>
      switch (article) {
        'der' => (fill: articleDer, ink: onArticleDer, edge: articleDerEdge),
        'die' => (fill: articleDie, ink: onArticleDie, edge: articleDieEdge),
        _ => (fill: articleDas, ink: onArticleDas, edge: articleDasEdge),
      };

  /// The notebook's "Wird besser" (getting better): its dots, and its card.
  final Color improving, improvingContainer, onImprovingContainer;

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
      orbRecording: light
          ? AppPalette.lightOrbRecording
          : AppPalette.darkOrbRecording,
      onOrbRecording: light
          ? AppPalette.lightOnOrbRecording
          : AppPalette.darkOnOrbRecording,
      ambientGlow: light
          ? AppPalette.lightAmbientGlow
          : AppPalette.darkAmbientGlow,
      ambientWashTop: light
          ? AppPalette.lightAmbientWashTop
          : AppPalette.darkAmbientWashTop,
      ambientWashBottom: light
          ? AppPalette.lightAmbientWashBottom
          : AppPalette.darkAmbientWashBottom,
      articleDer: light
          ? AppPalette.lightArticleDer
          : AppPalette.darkArticleDer,
      onArticleDer: light
          ? AppPalette.lightOnArticleDer
          : AppPalette.darkOnArticleDer,
      articleDerEdge: light
          ? AppPalette.lightArticleDerEdge
          : AppPalette.darkArticleDerEdge,
      articleDie: light
          ? AppPalette.lightArticleDie
          : AppPalette.darkArticleDie,
      onArticleDie: light
          ? AppPalette.lightOnArticleDie
          : AppPalette.darkOnArticleDie,
      articleDieEdge: light
          ? AppPalette.lightArticleDieEdge
          : AppPalette.darkArticleDieEdge,
      articleDas: light
          ? AppPalette.lightArticleDas
          : AppPalette.darkArticleDas,
      onArticleDas: light
          ? AppPalette.lightOnArticleDas
          : AppPalette.darkOnArticleDas,
      articleDasEdge: light
          ? AppPalette.lightArticleDasEdge
          : AppPalette.darkArticleDasEdge,
      improving: light ? AppPalette.lightImproving : AppPalette.darkImproving,
      improvingContainer: light
          ? AppPalette.lightImprovingContainer
          : AppPalette.darkImprovingContainer,
      onImprovingContainer: light
          ? AppPalette.lightOnImprovingContainer
          : AppPalette.darkOnImprovingContainer,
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
    Color? orbRecording,
    Color? onOrbRecording,
    Color? ambientGlow,
    Color? ambientWashTop,
    Color? ambientWashBottom,
    Color? articleDer,
    Color? onArticleDer,
    Color? articleDerEdge,
    Color? articleDie,
    Color? onArticleDie,
    Color? articleDieEdge,
    Color? articleDas,
    Color? onArticleDas,
    Color? articleDasEdge,
    Color? improving,
    Color? improvingContainer,
    Color? onImprovingContainer,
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
      orbRecording: orbRecording ?? this.orbRecording,
      onOrbRecording: onOrbRecording ?? this.onOrbRecording,
      ambientGlow: ambientGlow ?? this.ambientGlow,
      ambientWashTop: ambientWashTop ?? this.ambientWashTop,
      ambientWashBottom: ambientWashBottom ?? this.ambientWashBottom,
      articleDer: articleDer ?? this.articleDer,
      onArticleDer: onArticleDer ?? this.onArticleDer,
      articleDerEdge: articleDerEdge ?? this.articleDerEdge,
      articleDie: articleDie ?? this.articleDie,
      onArticleDie: onArticleDie ?? this.onArticleDie,
      articleDieEdge: articleDieEdge ?? this.articleDieEdge,
      articleDas: articleDas ?? this.articleDas,
      onArticleDas: onArticleDas ?? this.onArticleDas,
      articleDasEdge: articleDasEdge ?? this.articleDasEdge,
      improving: improving ?? this.improving,
      improvingContainer: improvingContainer ?? this.improvingContainer,
      onImprovingContainer: onImprovingContainer ?? this.onImprovingContainer,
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
      orbRecording: l(orbRecording, other.orbRecording),
      onOrbRecording: l(onOrbRecording, other.onOrbRecording),
      ambientGlow: l(ambientGlow, other.ambientGlow),
      ambientWashTop: l(ambientWashTop, other.ambientWashTop),
      ambientWashBottom: l(ambientWashBottom, other.ambientWashBottom),
      articleDer: l(articleDer, other.articleDer),
      onArticleDer: l(onArticleDer, other.onArticleDer),
      articleDerEdge: l(articleDerEdge, other.articleDerEdge),
      articleDie: l(articleDie, other.articleDie),
      onArticleDie: l(onArticleDie, other.onArticleDie),
      articleDieEdge: l(articleDieEdge, other.articleDieEdge),
      articleDas: l(articleDas, other.articleDas),
      onArticleDas: l(onArticleDas, other.onArticleDas),
      articleDasEdge: l(articleDasEdge, other.articleDasEdge),
      improving: l(improving, other.improving),
      improvingContainer: l(improvingContainer, other.improvingContainer),
      onImprovingContainer: l(onImprovingContainer, other.onImprovingContainer),
    );
  }
}
