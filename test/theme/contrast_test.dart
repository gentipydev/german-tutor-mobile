import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/tutor_colors.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/call_button.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/press_change.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/rule_picture.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_painters.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/orb_waves.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';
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
        // The article chips, and a correction's mark.
        'onArticleDer / articleDer': (t.onArticleDer, t.articleDer),
        'onArticleDie / articleDie': (t.onArticleDie, t.articleDie),
        'onArticleDas / articleDas': (t.onArticleDas, t.articleDas),
        'onCorrectionContainer / correctionContainer (a mark)': (
          t.onCorrectionContainer,
          t.correctionContainer,
        ),
      };

      // The chips' edges, on the page: 3:1.
      for (final (name, edge) in [
        ('articleDerEdge', t.articleDerEdge),
        ('articleDieEdge', t.articleDieEdge),
        ('articleDasEdge', t.articleDasEdge),
      ]) {
        for (final (under, back) in [
          ('surface', s.surface),
          ('ambientWashTop', t.ambientWashTop),
          ('ambientWashBottom', t.ambientWashBottom),
        ]) {
          test('$name / $under >= 3.0', () {
            expect(contrast(edge, back), greaterThanOrEqualTo(3.0));
          });
        }
      }
      // The notebook (2026-12-26): an article is a word in its own colour,
      // on a row's glass, from the top of the page to its end.
      final glass = AnswerChip.colorsFor(selected: false, scheme: s).fill;
      for (final article in const ['der', 'die', 'das']) {
        for (final (under, wash) in [
          ('its top', t.ambientWashTop),
          ('its end', t.ambientWashBottom),
        ]) {
          test('"$article" on a row of the notebook, at $under >= 4.5', () {
            expect(
              contrast(
                t.ofArticle(article).edge,
                Color.alphaBlend(glass, wash),
              ),
              greaterThanOrEqualTo(4.5),
            );
          });
        }
      }

      textPairs.forEach((name, pair) {
        test('$name >= 4.5', () {
          expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
        });
      });

      // The page of a rule (2026-12-23): on its paper, where the light behind
      // the picture is strongest, for the accent's and each article's.
      final paper = SpeechBubble.fillFor(s);
      Color on(Color back, Color ink, double alpha) =>
          Color.alphaBlend(ink.withValues(alpha: alpha), back);
      for (final article in const [null, 'der', 'die', 'das']) {
        final light = article == null ? 'its light' : 'the light of $article';
        final lit = Color.alphaBlend(ShowcaseInk.light(s, t, article), paper);
        for (final (name, ink, least) in [
          ('the sentence', s.onSurface, 4.5),
          ('the reason, a tag', s.primary, 4.5),
          ('"EN", the reason in English', s.onSurfaceVariant, 4.5),
          // (No rule with a line of time has an article on its keys:
          // showcase_test.dart.)
          if (article == null)
            (
              'the day that isn\'t meant',
              on(lit, s.primary, RulePicturePainter.paleName),
              4.5,
            ),
          (
            'a word that steps back',
            on(lit, s.onSurface, 1 - PressChange.stepBack),
            3.0,
          ),
          (
            'a pale line of the picture',
            on(lit, s.primary, RulePicturePainter.pale),
            3.0,
          ),
          (
            'the line from word to word',
            on(lit, s.primary, StagePainter.lineInk),
            3.0,
          ),
          ('the edge of a tile', on(lit, s.primary, ShowcaseInk.edge), 3.0),
        ]) {
          test('a rule: $name / $light >= $least', () {
            expect(contrast(ink, lit), greaterThanOrEqualTo(least));
          });
        }
      }
      // Its keys: the paper's; the one that is shown, the soft accent's.
      for (final (key, back, ink) in [
        ('a key', paper, s.onSurface),
        ('the key shown', s.primaryContainer, s.onPrimaryContainer),
      ]) {
        test('a rule: the letters that light in $key >= 4.5', () {
          expect(
            contrast(ink, on(back, s.primary, ShowcaseInk.lit)),
            greaterThanOrEqualTo(4.5),
          );
        });
        for (final a in const ['der', 'die', 'das']) {
          test('a rule: the line under $a on $key >= 3.0', () {
            expect(
              contrast(t.ofArticle(a).edge, back),
              greaterThanOrEqualTo(3.0),
            );
          });
        }
      }
      test('a rule: the small label of a key >= 4.5', () {
        expect(contrast(s.onSurfaceVariant, paper), greaterThanOrEqualTo(4.5));
      });
      for (final (under, back) in [
        ('its paper', paper),
        ('ambientWashTop', t.ambientWashTop),
        ('ambientWashBottom', t.ambientWashBottom),
      ]) {
        test('a rule: the edge of a key / $under >= 3.0', () {
          for (final alpha in [ShowcaseInk.edge, ShowcaseInk.seenEdge]) {
            expect(
              contrast(on(back, s.primary, alpha), back),
              greaterThanOrEqualTo(3.0),
            );
          }
        });
        test('a rule: "Üben" as an outline, "Regel lesen" / $under >= 4.5', () {
          expect(contrast(s.primary, back), greaterThanOrEqualTo(4.5));
          expect(contrast(s.onSurfaceVariant, back), greaterThanOrEqualTo(4.5));
        });
      }
      test('a rule: "Üben" filled >= 4.5', () {
        expect(contrast(paper, s.primary), greaterThanOrEqualTo(4.5));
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

      // The orb's light passes behind the words near it: the line under it
      // and the captions over it, a small gap from its edge. Check them at
      // its strongest there, on the part of the wash they sit on.
      double strongest(Iterable<OrbLight> lights) => lights
          .expand(
            (light) => [
              for (var past = Space.sm; past <= OrbSize.waveReach; past++)
                light.alphaAt(past),
            ],
          )
          .reduce((a, b) => a > b ? a : b);

      // Any moment of the loop, with an answer's wave at any moment on top.
      Iterable<OrbLight> inviting(double glow) => [
        for (var t = 0.0; t <= 1; t += 0.02)
          for (var answer = 0.0; answer <= 1; answer += 0.02)
            OrbLight.at(t: t, inviting: 1, answer: answer, glow: glow),
      ];
      Iterable<OrbLight> hearing(double glow) => [
        for (var level = 0.0; level <= 1; level += 0.05)
          OrbLight.at(hearing: 1, level: level, glow: glow),
      ];

      for (final (name, lights, inks, glow) in [
        (
          'inviting beside the last captions',
          inviting(OrbLight.besideWords),
          {'onSurface': s.onSurface, 'onSurfaceVariant': s.onSurfaceVariant},
          t.orbListening,
        ),
        (
          'answering a tap, or saying whose turn it is, near the words',
          [for (var a = 0.0; a <= 1; a += 0.02) OrbLight.at(answer: a)],
          {'onSurfaceVariant': s.onSurfaceVariant},
          t.orbListening,
        ),
        (
          'hearing the learner, beside the captions and the hint',
          hearing(1),
          {'onSurface': s.onSurface, 'onSurfaceVariant': s.onSurfaceVariant},
          t.orbListening,
        ),
        // Probe's takes (2026-12-18): the recording orb's own light, beside
        // its quiet line under it and the learner's card over it.
        (
          'recording a take, beside its line and the card',
          hearing(1),
          {'onSurface': s.onSurface, 'onSurfaceVariant': s.onSurfaceVariant},
          t.orbRecording,
        ),
      ]) {
        inks.forEach((ink, color) {
          test('orb $name: $ink over its light >= 4.5', () {
            final alpha = strongest(lights);
            for (final wash in [
              Color.lerp(t.ambientWashTop, t.ambientWashBottom, 0.6)!,
              t.ambientWashBottom,
            ]) {
              final lit = Color.alphaBlend(glow.withValues(alpha: alpha), wash);
              expect(
                contrast(color, lit),
                greaterThanOrEqualTo(4.5),
                reason: 'alpha ${alpha.toStringAsFixed(3)}',
              );
            }
          });
        });
      }

      // A call's round buttons beside the orb (2026-12-25): what is drawn on
      // their glass is 3:1, the words under them are text.
      for (final (name, wash) in [
        ('ambientWashTop', t.ambientWashTop),
        ('ambientWashBottom', t.ambientWashBottom),
      ]) {
        final glass = AnswerChip.colorsFor(selected: false, scheme: s).fill;
        final painted = Color.alphaBlend(glass, wash);
        for (final (what, ink) in [
          ('"Beenden"', CallButton.endInk(t)),
          ('"Hilfe"', CallButton.helpInk(s)),
          ('the microphone', s.onSurface),
        ]) {
          test('$what on its glass on $name >= 3.0', () {
            expect(
              contrast(Color.alphaBlend(ink, painted), painted),
              greaterThanOrEqualTo(3.0),
            );
          });
        }
        test('the words of the call and under its buttons on $name >= 4.5', () {
          for (final ink in [s.onSurface, s.onSurfaceVariant]) {
            expect(contrast(ink, wash), greaterThanOrEqualTo(4.5));
          }
        });
        test('the microphone off is plain to see on $name >= 3.0', () {
          final off = TutorOrb.colorsFor(OrbState.muted, s, t);
          expect(contrast(off.fill, wash), greaterThanOrEqualTo(3.0));
        });
      }

      // The onboarding's answer chips sit on the wash, their glass fill
      // translucent. Their words are text (4.5:1) on the fill as painted;
      // a picked one's edge is what marks it picked (3:1 on the wash).
      for (final selected in [false, true]) {
        final which = selected ? 'picked' : 'unpicked';
        final c = AnswerChip.colorsFor(selected: selected, scheme: s);
        for (final (name, wash) in [
          ('ambientWashTop', t.ambientWashTop),
          ('ambientWashBottom', t.ambientWashBottom),
        ]) {
          test('$which chip words / fill on $name >= 4.5', () {
            final painted = Color.alphaBlend(c.fill, wash);
            expect(contrast(c.ink, painted), greaterThanOrEqualTo(4.5));
          });
          if (selected) {
            test('picked chip edge / $name >= 3.0', () {
              // As painted: the line is thin and lets the page through.
              expect(
                contrast(Color.alphaBlend(c.edge, wash), wash),
                greaterThanOrEqualTo(3.0),
              );
            });
          }
        }
      }

      // Heute's card (2026-12-18), on the cards' glass over the wash: its
      // "Tagesziel geschafft" in sage is text (4.5:1); its goal ring, a line
      // in the primary or, closed, the sage at 0.85, is a graphic (3:1).
      final card = AnswerChip.colorsFor(selected: false, scheme: s);
      for (final (name, wash) in [
        ('ambientWashTop', t.ambientWashTop),
        ('ambientWashBottom', t.ambientWashBottom),
      ]) {
        final glass = Color.alphaBlend(card.fill, wash);
        test('Heute: "Tagesziel geschafft" (success) on its glass over $name '
            '>= 4.5', () {
          expect(contrast(t.success, glass), greaterThanOrEqualTo(4.5));
        });
        for (final (ring, ink) in [
          ('primary', s.primary),
          ('success', t.success),
        ]) {
          test('Heute: the goal ring ($ring at 0.85) on its glass over $name '
              '>= 3.0', () {
            final painted = Color.alphaBlend(
              ink.withValues(alpha: 0.85),
              glass,
            );
            expect(contrast(painted, glass), greaterThanOrEqualTo(3.0));
          });
        }
      }

      // The placement check's cards, in the same glass: their words on the
      // fill as painted, and the thin sage line of a right one.
      for (final look in CardLook.values) {
        final c = PlacementCard.colorsFor(look, scheme: s, tutor: t);
        for (final (name, wash) in [
          ('ambientWashTop', t.ambientWashTop),
          ('ambientWashBottom', t.ambientWashBottom),
        ]) {
          test('${look.name} card words / fill on $name >= 4.5', () {
            final painted = Color.alphaBlend(c.fill, wash);
            expect(contrast(c.ink, painted), greaterThanOrEqualTo(4.5));
          });
          // (An offered reply, the dialogue's, 2026-12-18: its primary
          // hairline is what marks it a button to pick.)
          if (look == CardLook.right ||
              look == CardLook.reveal ||
              look == CardLook.chosen ||
              look == CardLook.offered) {
            test('${look.name} card edge / $name >= 3.0', () {
              expect(
                contrast(Color.alphaBlend(c.edge, wash), wash),
                greaterThanOrEqualTo(3.0),
              );
            });
          }
        }
      }
    });
  }
}
