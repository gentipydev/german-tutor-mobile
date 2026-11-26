import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/tutor_colors.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final entry in {
    'light': AppTheme.light,
    'dark': AppTheme.dark,
  }.entries) {
    group('${entry.key} theme contrast', () {
      final s = entry.value.colorScheme;
      final t = entry.value.extension<TutorColors>()!;

      // Text pairs must meet WCAG AA: 4.5:1.
      final textPairs = <String, (Color, Color)>{
        'onSurface / surface': (s.onSurface, s.surface),
        'onSurfaceVariant / surface': (s.onSurfaceVariant, s.surface),
        'onSurfaceVariant / surfaceContainerHighest': (
          s.onSurfaceVariant,
          s.surfaceContainerHighest,
        ),
        'primary / surface': (s.primary, s.surface),
        'onPrimary / primary': (s.onPrimary, s.primary),
        'onPrimaryContainer / primaryContainer': (
          s.onPrimaryContainer,
          s.primaryContainer,
        ),
        'correction / surface': (t.correction, s.surface),
        'onCorrection / correction': (t.onCorrection, t.correction),
        'onCorrectionContainer / correctionContainer': (
          t.onCorrectionContainer,
          t.correctionContainer,
        ),
        'success / surface': (t.success, s.surface),
        'onSuccess / success': (t.onSuccess, t.success),
        'onSuccessContainer / successContainer': (
          t.onSuccessContainer,
          t.successContainer,
        ),
        // The lesson screen paints a vertical wash over the surface; its
        // status line sits near the bottom of it.
        'onSurface / ambientWashTop': (s.onSurface, t.ambientWashTop),
        'onSurface / ambientWashBottom': (s.onSurface, t.ambientWashBottom),
      };

      textPairs.forEach((name, pair) {
        test('$name >= 4.5', () {
          expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
        });
      });

      // UI boundaries (input borders, outlined buttons) need 3:1.
      test('outline / surface >= 3.0', () {
        expect(contrast(s.outline, s.surface), greaterThanOrEqualTo(3.0));
      });

      // Orb icons are UI graphics: 3:1 against the fill as painted. The fill
      // can be translucent (thinking = primary at 60 %), so blend it over
      // each background the orb sits on first: the plain surface, and the
      // bottom of the lesson screen's wash.
      for (final state in OrbState.values) {
        for (final (name, background) in [
          ('surface', s.surface),
          ('ambientWashBottom', t.ambientWashBottom),
        ]) {
          test('orb ${state.name} icon / fill on $name >= 3.0', () {
            final c = TutorOrb.colorsFor(state, s, t);
            final painted = Color.alphaBlend(c.fill, background);
            expect(contrast(c.icon, painted), greaterThanOrEqualTo(3.0));
          });
        }
      }
    });
  }
}
