// A word that is carried over the first line of its sentence stays in sight (2026-12-29):
// where the text is large and the phone small, the paper stands at the upper edge of its
// window, and the word that the rule is about was cut there, to a third of itself, while
// it went to its place; or it went over the task.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/edge_fade.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/in_hand.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';

import '../grammar/task_views_test.dart' as tasks;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

const _rule = 'word_order.verb_second';

void main() {
  /// [kind] with large text on a phone of [size], answered by [answer]: no word that is
  /// carried goes past its window. In how many frames there was one.
  Future<int> stays(
    WidgetTester tester,
    Kind kind,
    Size size,
    Future<void> Function() answer,
  ) async {
    await openKind(tester, kind, size: size, scale: 1.6);
    await answer();
    ExercisePage page() => tester.widget(find.byType(ExercisePage));
    final onPaper = <String, double>{};
    var past = double.negativeInfinity, frames_ = 0;
    for (var t = 0; t < 3000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      final window = tester.getRect(find.byType(EdgeFade).last);
      final tops = <double>[];
      for (final e in find.byType(CustomPaint).evaluate()) {
        if ((e.widget as CustomPaint).painter case final StagePainter stage) {
          final at = (e.renderObject! as RenderBox).localToGlobal(Offset.zero);
          for (final word in stage.pose.flying) {
            if (word.solid > 0.5) tops.add(at.dy + word.tile.top);
          }
        }
      }
      // (Words that are tiles: those that move on the paper, and not with it.)
      for (final e in find.byType(CarriedTile).evaluate()) {
        final pill = find.descendant(
          of: find.byWidget(e.widget),
          matching: find.byType(AnswerPill),
        );
        if (pill.evaluate().isEmpty) continue;
        final word = tester.widget<AnswerPill>(pill).text;
        final letters = find.descendant(of: pill, matching: find.text(word));
        final top = tester.getRect(letters).top;
        final its = top + page().scroll!.offset, before = onPaper[word] ?? its;
        onPaper[word] = its;
        if ((its - before).abs() > 0.5) tops.add(top);
      }
      if (tops.isEmpty) continue;
      frames_++;
      past = math.max(past, window.top - tops.reduce(math.min));
    }
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 300);
    expect(past, lessThan(0.5), reason: 'one went over the edge');
    return frames_;
  }

  for (final size in const [Size(320, 568), Size(375, 667), Size(390, 844)]) {
    final on = '${size.width.toInt()} × ${size.height.toInt()}';

    testWidgets('in a sentence that was picked, $on', (tester) async {
      var carried = 0;
      for (final options in const [
        [
          'Heute gehe ich ins Kino.',
          'Heute ich gehe ins Kino.',
          'Ich heute gehe ins Kino.',
        ],
        [
          'Morgen kommt mein Bruder.',
          'Morgen mein Bruder kommt.',
          'Mein Bruder morgen kommt.',
        ],
      ]) {
        final kind = Kind(
          'choice',
          rule: _rule,
          step: {
            'type': 'choice',
            'prompt': 'Was ist richtig?',
            'options': options,
            'en': 'This is what it means, on two lines.',
          },
        );
        carried += await stays(tester, kind, size, () async {
          await tester.tap(
            find.byWidgetPredicate(
              (w) => w is OptionCard && w.text == options[1],
            ),
          );
        });
      }
      expect(carried, greaterThan(10));
    });

    testWidgets('in one that was built, $on', (tester) async {
      for (final (sentence, tiles) in const [
        ('___ ___ ___ ins Kino.', ['Heute', 'gehe', 'ich']),
        ('___ ___ ___ heute.', ['Wo', 'ist', 'er']),
      ]) {
        final kind = Kind(
          'build',
          rule: _rule,
          step: {
            'type': 'build',
            'sentence': sentence,
            'tiles': tiles,
            'en': 'This is what it means.',
          },
        );
        final carried = await stays(tester, kind, size, () async {
          for (final tile in [tiles[0], tiles[2], tiles[1]]) {
            await tester.tap(cardOf(tile).hitTestable());
            await frames(tester, 700);
          }
          await tester.tap(pruefen());
        });
        expect(carried, greaterThan(10));
      }
    });

    testWidgets('in one that was written, $on', (tester) async {
      final kind = Kind('write', rule: _rule, task: tasks.change);
      final carried = await stays(tester, kind, size, () async {
        await tester.enterText(
          find.byType(TextField),
          'Morgen ich spiele Fußball.',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        keyboard(tester, 0);
      });
      expect(carried, greaterThan(10));
    });
  }
}
