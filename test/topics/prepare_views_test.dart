import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/argue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/reading_view.dart';
import 'package:german_tutor_mobile/widgets/topics/reply_card.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';
import 'package:german_tutor_mobile/widgets/topics/word_drawings.dart';

import 'topic_harness.dart';

/// "Gespräch vorbereiten" (B1–C2), on the real B1 topic: Lesen, Ausdrücke,
/// a choice of sentences, a gap that says why, and Argumente.
void main() {
  final detail = detailOf('homeoffice');
  final reading = detail.steps.whereType<ReadingStep>().single;
  final expressions = detail.steps.whereType<ExpressionsStep>().single;
  final choices = detail.steps.whereType<ChoiceStep>().toList();
  final gap = detail.steps.whereType<GapStep>().first;
  final argue = detail.steps.whereType<ArgueStep>().single;

  CardLook look(WidgetTester tester, String text) => tester
      .widget<ReplyCard>(
        find
            .ancestor(of: find.text(text), matching: find.byType(ReplyCard))
            .first,
      )
      .look;

  group('Lesen', () {
    testWidgets('the text, then its questions one after the other; each '
        'answer counts at its first pick', (tester) async {
      final rec = StepRecorder();
      await show(
        tester,
        page(
          ReadingStepView(
            step: reading,
            seed: 1,
            cues: rec.cues,
            onAnswer: rec.answer,
          ),
        ),
      );
      await frames(tester, 1200);
      expect(find.text(reading.title), findsOneWidget);
      expect(find.text(reading.paragraphs.first), findsOneWidget);
      final first = reading.asked.first;
      // Only the first question before it is answered.
      expect(find.text(reading.asked[1].question), findsNothing);
      await tester.ensureVisible(find.text(first.options[1]));
      await tester.tap(find.text(first.options[1])); // wrong
      await tester.pump();
      await frames(tester, 400);
      expect(look(tester, first.options[1]), CardLook.dimmed);
      expect(look(tester, first.options[0]), CardLook.reveal);
      expect(rec.answers, {0: false});
      await frames(tester, 1600);
      final second = reading.asked[1];
      await tester.ensureVisible(find.text(second.options[0]));
      await tester.tap(find.text(second.options[0])); // right
      await tester.pump();
      await frames(tester, 400);
      expect(look(tester, second.options[0]), CardLook.right);
      expect(rec.answers, {0: false, 1: true});
      await frames(tester, 800);
      await tester.ensureVisible(find.byType(ContinueButton));
      await tester.tap(find.byType(ContinueButton));
      expect(rec.nexts, [
        [false, true],
      ]);
    });
  });

  group('Ausdrücke', () {
    // (2026-12-17: no "Merken" on an expression's plate. "Weiter" under the
    // tiles was away from 2026-12-17 and is back since 2026-12-18.)
    testWidgets('tiles without drawings; a plate with the example first, then '
        'the meaning; nothing to keep; "Weiter" under the tiles', (
      tester,
    ) async {
      final rec = StepRecorder();
      await show(
        tester,
        page(WordsStepView.expressions(step: expressions, cues: rec.cues)),
      );
      await frames(tester, 1000);
      final first = expressions.items.first;
      expect(find.text('Ausdrücke'), findsOneWidget);
      expect(find.text(WordsStepView.others), findsNothing); // one group
      await tester.tap(find.text(first.de));
      await tester.pump();
      await frames(tester, FocusPlate.grow.inMilliseconds + 50);
      expect(
        find.descendant(
          of: find.byType(FocusPlate),
          matching: find.byType(WordDrawingView),
        ),
        findsNothing,
      );
      double opacityOf(String text) => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text(text),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;
      await frames(tester, FocusPlate.beat.inMilliseconds + 200);
      // The example comes in first; its meaning after.
      expect(opacityOf('„${first.example}“'), greaterThan(opacityOf(first.en)));
      await frames(tester, 800);
      expect(opacityOf(first.en), 1);
      expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
      expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
      // Under the plate it takes no tap.
      expect(find.byType(ContinueButton).hitTestable(), findsNothing);
      expect(rec.nexts, isEmpty);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 900);
      await tester.tap(find.byType(ContinueButton));
      await tester.pump();
      expect(rec.nexts, hasLength(1));
    });
  });

  group('a choice of sentences', () {
    for (final (i, step) in choices.indexed) {
      testWidgets('choice $i: a wrong pick goes up onto the paper, then the '
          'right one takes its place, with why', (tester) async {
        final rec = StepRecorder();
        await show(
          tester,
          page(
            ChoiceStepView(
              step: step,
              seed: 3,
              cues: rec.cues,
              onAnswer: (right) => rec.answer(0, right),
            ),
          ),
        );
        await frames(tester, 1000);
        // (The task is what to do; nothing else stands up there.)
        expect(find.text(step.prompt), findsOneWidget);
        await tester.tap(replyOf(step.options[2]));
        await tester.pump();
        expect(rec.answers, {0: false});
        await frames(tester, 2500);
        expect(find.byType(OptionCard).hitTestable(), findsNothing);
        // (Where the two are one sentence, it has become the right one.)
        expect([
          for (final w in tester.widgetList(find.byType(SentenceWords)))
            (w as SentenceWords).sentence.text,
          for (final w in tester.widgetList(find.byType(MendingSentence)))
            (w as MendingSentence).says,
        ], contains(step.options[0]));
        expect(find.text(step.note!), findsOneWidget);
        await tester.tap(find.byType(ContinueButton));
        expect(rec.firsts, [false]);
      });
    }
  });

  testWidgets('a gap that says why: the note after the answer, and "Weiter" '
      'waits even when right', (tester) async {
    final rec = StepRecorder();
    await show(
      tester,
      page(
        ExerciseStepView(
          step: gap,
          help: false,
          seed: 3,
          cues: rec.cues,
          onAnswer: (right) => rec.answer(0, right),
        ),
      ),
    );
    await frames(tester, 1000);
    expect(find.text(gap.skill!.heading), findsOneWidget);
    double note() => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.text(gap.note!),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    expect(find.text(gap.note!), findsNothing);
    await tester.tap(cardOf(gap.options.first));
    await tester.pump();
    await frames(tester, 3000);
    expect(rec.answers, {0: true});
    expect(note(), 1);
    expect(rec.nexts, isEmpty); // not on by itself: the note is to be read
    await tester.tap(find.byType(ContinueButton));
    expect(rec.firsts, [true]);
  });

  group('Argumente', () {
    String de(String id) => argue.point(id).de;

    Future<StepRecorder> open(WidgetTester tester) async {
      final rec = StepRecorder();
      await show(
        tester,
        page(
          ArgueStepView(
            step: argue,
            seed: 5,
            cues: rec.cues,
            onAnswer: rec.answer,
          ),
        ),
      );
      await frames(tester, 1200);
      return rec;
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.tap(find.text(text).last);
      await tester.pump();
      await frames(tester, 250);
    }

    testWidgets('the first view\'s points picked (a point of the other view '
        'fades), each view\'s statement built after its connectors', (
      tester,
    ) async {
      final rec = await open(tester);
      final first = argue.sides.first, second = argue.sides.last;
      expect(find.text(first.view), findsOneWidget);
      // A point of the other view: it fades, and this pick counts as missed.
      await tap(tester, de(second.points.first));
      expect(look(tester, de(second.points.first)), CardLook.dimmed);
      for (final id in first.points) {
        await tap(tester, de(id));
      }
      expect(rec.answers, {0: false, 1: true, 2: true});
      await frames(tester, 1200);
      // The statement: reasons first, the one that follows last.
      final reasons = first.points.where((id) => id != first.conclusion);
      for (final id in [...reasons, first.conclusion]) {
        await tap(tester, de(id));
      }
      await frames(tester, 400);
      expect(rec.answers[3], isTrue);
      await frames(tester, 1400);
      // The other side: wrongly, the conclusion first.
      expect(find.text(ArgueStepView.otherLine), findsOneWidget);
      final others = second.points.where((id) => id != second.conclusion);
      for (final id in [second.conclusion, ...others]) {
        await tap(tester, de(id));
      }
      await frames(tester, 400);
      expect(rec.answers[4], isFalse);
      await frames(tester, 2200);
      // Both statements side by side, each in a right order.
      for (final side in argue.sides) {
        final ids = [
          ...side.points.where((id) => id != side.conclusion),
          side.conclusion,
        ];
        expect(
          find.text(ArgueStepView.statement(argue, side, ids)),
          findsOneWidget,
        );
      }
      await tester.tap(find.byType(ContinueButton));
      expect(rec.nexts.single, [false, true, true, true, false]);
    });

    test('a statement: each connector with its point after it', () {
      final side = argue.sides.first;
      final text = ArgueStepView.statement(argue, side, side.points);
      expect(text, startsWith('${side.connectors.first} '));
      for (final id in side.points) {
        expect(text, contains(argue.point(id).after));
      }
    });
  });
}
