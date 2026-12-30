// How an exercise went is said in the same words and signs on every page
// (2026-12-28): under its sentence, on its sheet, and to a screen reader. A miss
// can be told from a right answer without any colour, and no word is hard to read.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/tutor_colors.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../course/course_harness.dart';
import '../theme/contrast_test.dart' show contrast;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';
import 'rule_in_sight_test.dart' show handAnswers;

/// What a screen reader is told of its own accord, by now.
List<String> _live(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    if (s.properties.liveRegion ?? false) ?s.properties.attributedLabel?.string,
];

/// All that says how it went.
Iterable<String> _verdicts(WidgetTester tester) => _live(tester).where(
  (label) =>
      Verdict.values.any((v) => label == v.de || label == '${v.de}, ${v.en}'),
);

void main() {
  test(
    'what was known is right; a slip is nearly that; all else is not yet',
    () {
      expect(
        [for (final recall in Recall.values) Verdict.of(recall)],
        [Verdict.missed, Verdict.nearly, Verdict.right],
      );
      expect(
        [for (final v in Verdict.values) v.knew],
        [true, false, false, false],
      );
      expect(
        [
          Verdict.ofAll([true, true]),
          Verdict.ofAll([false, true]),
          Verdict.ofAll([false, false]),
        ],
        [Verdict.right, Verdict.some, Verdict.missed],
      );
    },
  );

  group('every kind says it', () {
    for (final kind in kinds) {
      // (There the learner says it.)
      if (kind.say) continue;
      final many = switch (kind.step?['type']) {
        'grammar.sort' || 'grammar.endings' => true,
        _ => false,
      };
      for (final how in [LabAnswer.right, LabAnswer.wrong, LabAnswer.unsure]) {
        testWidgets('${kind.name}, ${how.name}: once, in words and to a screen '
            'reader, and never before it is answered', (tester) async {
          await openKind(tester, kind);
          expect(find.byType(VerdictLine), findsNothing);
          expect(verdictOf(tester), isNull);
          expect(_verdicts(tester), isEmpty);
          await handAnswers(tester, kind, how);
          final verdict = how == LabAnswer.right
              ? Verdict.right
              : many
              ? Verdict.some
              : Verdict.missed;
          expect(verdictOf(tester), verdict);
          expect(_verdicts(tester), ['${verdict.de}, ${verdict.en}']);
          expect(find.text(verdict.de).hitTestable(), findsOneWidget);
          expect(find.text(verdict.en).hitTestable(), findsOneWidget);
        });
      }

      testWidgets('${kind.name}: without its English where the learner needs '
          'none', (tester) async {
        await openKind(tester, kind, help: false);
        await handAnswers(tester, kind, LabAnswer.wrong);
        expect(_verdicts(tester), [many ? Verdict.some.de : Verdict.missed.de]);
      });
    }
  });

  group(
    'of several words each one is said to a screen reader before the next',
    () {
      Future<void> open(WidgetTester tester, Map<String, Object?> data) => show(
        tester,
        page(
          SingleStepView(
            step: Pieces.parse(data),
            help: true,
            seed: 3,
            rule: null,
            cues: StepRecorder().cues,
            onAnswer: (_) {},
          ),
        ),
        reduceMotion: true,
      );

      const two = {
        'type': 'grammar.sort',
        'prompt': 'Welches Wort hilft im Perfekt?',
        'en': 'Which word helps to make the perfect?',
        'columns': [
          {'de': 'haben'},
          {'de': 'sein'},
        ],
        'items': [
          {
            'de': 'tanzen',
            'en': 'to dance',
            'then': 'hat getanzt',
            'column': 0,
          },
          {
            'de': 'reisen',
            'en': 'to travel',
            'then': 'ist gereist',
            'column': 1,
          },
          {'de': 'malen', 'en': 'to paint', 'column': 0},
          {'de': 'rennen', 'en': 'to run', 'column': 1},
        ],
      };

      testWidgets('sorted', (tester) async {
        await open(tester, two);
        final items = (Pieces.parse(two) as SortStep).items;
        final missed = <String>[];
        for (var n = 0; n < items.length - 1; n++) {
          final item = items.firstWhere((i) => i.de == sortedNow(tester));
          final wrong = n.isEven;
          final to = wrong ? 1 - item.column : item.column;
          await tester.tap(find.byKey(ValueKey('column-$to')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final next = items.firstWhere((i) => i.de == sortedNow(tester));
          final own =
              item.then ?? '${item.de}, ${['haben', 'sein'][item.column]}';
          if (wrong) missed.add(item.then ?? item.de);
          expect(
            _live(tester),
            contains(
              '${wrong ? 'Noch nicht: $own' : 'Richtig'}. '
              '${next.de}, ${next.en}',
            ),
          );
        }
        // The columns say which ones those were.
        final said = [
          for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
            ?s.properties.attributedLabel?.string,
        ];
        for (final word in missed) {
          expect(said, contains(matches('Noch nicht: .*$word')));
        }
      });

      testWidgets('and endings', (tester) async {
        await open(tester, const {
          'type': 'grammar.endings',
          'word': 'lernen',
          'en': 'to learn',
          'rows': [
            {'who': 'ich', 'form': 'lern[e]'},
            {'who': 'du', 'form': 'lern[st]'},
            {'who': 'er', 'form': 'lern[t]'},
          ],
          'offer': ['e', 'st', 't'],
        });
        Future<void> pick(int ending) async {
          await tester.tap(find.byKey(ValueKey('ending-$ending')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1500));
          await tester.pump();
        }

        await pick(0);
        expect(_live(tester), contains('Richtig. du: lern … '));
        await pick(2);
        expect(_live(tester), contains('Noch nicht: lernst. er: lern … '));
        final said = [
          for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
            ?s.properties.attributedLabel?.string,
        ];
        expect(said, contains('ich: lerne'));
        expect(said, contains('du: lernst, noch nicht'));
      });
    },
  );

  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    test('all that is said can be read on its sheet, $name', () {
      final scheme = theme.colorScheme;
      final tutor = theme.extension<TutorColors>()!;
      final paper = SpeechBubble.fillFor(scheme);
      for (final verdict in Verdict.values) {
        final sheet = sheetLook(verdict, scheme: scheme, tutor: tutor);
        for (final (what, ink) in [
          (
            'the verdict',
            verdict.knew ? tutor.onSuccessContainer : tutor.correction,
          ),
          ('the sentence', scheme.onSurface),
          ('the English', scheme.onSurfaceVariant),
          ('the rule', scheme.primary),
        ]) {
          expect(
            contrast(ink, sheet.fill),
            greaterThanOrEqualTo(4.5),
            reason: '$what, ${verdict.name}',
          );
        }
        // Its sign, and the check on that.
        expect(
          contrast(verdict.ink(tutor), sheet.fill),
          greaterThanOrEqualTo(3),
        );
        if (verdict.knew) {
          expect(contrast(paper, verdict.ink(tutor)), greaterThanOrEqualTo(3));
          // And its edge, seen from the sheet and from the page.
          for (final under in [
            sheet.fill,
            tutor.ambientWashTop,
            tutor.ambientWashBottom,
          ]) {
            expect(
              contrast(Color.alphaBlend(sheet.edge, under), under),
              greaterThanOrEqualTo(3),
              reason: '$under',
            );
          }
        }
      }
    });

    test('a miss is told from a right answer without any colour, $name', () {
      final scheme = theme.colorScheme;
      final tutor = theme.extension<TutorColors>()!;
      // Its word has a broken edge, and a wider one.
      expect(LookEdge.broken(CardLook.reveal), isTrue);
      expect(LookEdge.broken(CardLook.right), isFalse);
      expect(
        LookEdge.widthOf(CardLook.reveal),
        greaterThan(LookEdge.widthOf(CardLook.right)),
      );
      // Its sheet has no edge.
      final right = sheetLook(Verdict.right, scheme: scheme, tutor: tutor);
      final missed = sheetLook(Verdict.missed, scheme: scheme, tutor: tutor);
      expect(right.edge.a, greaterThan(0.5));
      expect(missed.edge.a, 0);
      expect(missed.fill, SpeechBubble.fillFor(scheme));
      // And neither has the accent, which marks the rule.
      for (final look in [CardLook.right, CardLook.reveal]) {
        final its = exerciseLook(look, scheme: scheme, tutor: tutor);
        expect(
          its.edge.withValues(alpha: 1),
          isNot(scheme.primary.withValues(alpha: 1)),
        );
      }
    });

    test('a noun that was missed keeps the colour of its article, $name', () {
      final scheme = theme.colorScheme;
      final tutor = theme.extension<TutorColors>()!;
      final paper = SpeechBubble.fillFor(scheme);
      for (final article in ['der', 'die', 'das']) {
        ExerciseLook as(CardLook look) =>
            exerciseLook(look, scheme: scheme, tutor: tutor, article: article);
        final right = as(CardLook.right), shown = as(CardLook.reveal);
        expect(shown.edge, right.edge);
        expect(shown.ink, right.ink);
        // Between the paper and one that was right.
        for (final part in [
          (Color c) => c.r,
          (Color c) => c.g,
          (Color c) => c.b,
        ]) {
          final all = part(right.fill) - part(paper);
          expect(part(shown.fill) - part(paper), closeTo(all * 0.45, 0.01));
        }
        // Its broken edge is seen from its own side as well.
        expect(
          contrast(shown.edge, shown.fill),
          greaterThanOrEqualTo(3),
          reason: article,
        );
      }
    });
  }

  testWidgets(
    'its line has its room from the answer on: nothing under it moves '
    'as it comes',
    (tester) async {
      for (final wrong in [false, true]) {
        final kind = kinds.firstWhere((k) => k.name == 'gap');
        await openKind(tester, kind);
        final step = kind.exercise as GapStep;
        await tester.tap(
          cardOf(
            step.options.firstWhere((o) => (o == step.options.first) != wrong),
          ),
        );
        double? reason;
        for (var t = 0; t < 3000; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          final told = find.byType(PageReason);
          if (told.evaluate().isEmpty) continue;
          final top = tester.getTopLeft(told).dy;
          expect(top, moreOrLessEquals(reason ??= top, epsilon: 0.5));
        }
        expect(reason, isNotNull);
        expect(find.byType(VerdictLine), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
}
