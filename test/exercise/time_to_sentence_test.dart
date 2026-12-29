// From the learner's last tap to the finished sentence it takes at most 1.6 s,
// whatever the kind of exercise and whatever the answer (2026-12-28: a wrong one
// used to take up to 2.8 s). Finished means: it can be read, and its rule begins to
// show itself. The last of its words comes to rest a moment later, on the end of the
// spring, where it hardly moves any more: at most 1.7 s after the tap.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/turning_word.dart';
import 'package:german_tutor_mobile/widgets/grammar/rail_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/sort_base.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../grammar/task_views_test.dart' show change, words;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

const _most = 1600, _rests = 1700;

/// Three columns whose words turn into another form there: the longest way a table
/// has.
const _plurals = {
  'type': 'grammar.sort',
  'prompt': 'Wie endet der Plural?',
  'en': 'How does the plural end?',
  'columns': [
    {'de': 'mit -e'},
    {'de': 'mit -n'},
    {'de': 'mit -s'},
  ],
  'items': [
    {'de': 'Hund', 'en': 'dog', 'then': 'Hunde', 'column': 0},
    {'de': 'Blume', 'en': 'flower', 'then': 'Blumen', 'column': 1},
    {'de': 'Auto', 'en': 'car', 'then': 'Autos', 'column': 2},
    {'de': 'Tisch', 'en': 'table', 'then': 'Tische', 'column': 0},
  ],
};

/// Something about the sentence is still to come: it isn't judged, a word looks as
/// it was picked, its letters turn, or the rule waits, which shows itself as soon as
/// the sentence stands.
bool _unfinished(WidgetTester tester) =>
    verdictOf(tester) == null ||
    find.byType(TurningWord).evaluate().isNotEmpty ||
    find
        .byWidgetPredicate(
          (w) => switch (w) {
            AnswerPill(:final look) => look == CardLook.chosen,
            PageReason(:final shown) => !shown,
            CustomPaint(painter: SortWordPainter(:final word)) =>
              !word.there || word.turn.isAnimating,
            _ => false,
          },
        )
        .evaluate()
        .isNotEmpty;

/// Where every word stands that is there now: the pills, the words that are painted,
/// those of a table. (One that flies isn't there yet. The endings aren't among them:
/// their table is judged only once all of them stand in it. Nor is "Warum?", whose
/// words never move.)
Map<String, Offset> _wordsIn(WidgetTester tester) {
  final places = <String, Offset>{};
  void put(String word, Offset at) {
    var key = word;
    while (places.containsKey(key)) {
      key = '$key+';
    }
    places[key] = at;
  }

  for (final e in find.byType(AnswerPill, skipOffstage: false).evaluate()) {
    final box = e.renderObject! as RenderBox;
    put(
      'pill ${(e.widget as AnswerPill).text}',
      box.localToGlobal(box.size.center(Offset.zero)),
    );
  }
  for (final e in find.byType(CustomPaint, skipOffstage: false).evaluate()) {
    final box = e.renderObject! as RenderBox;
    switch ((e.widget as CustomPaint).painter) {
      case StagePainter(:final pose, words: true):
        for (final run in pose.letters) {
          put('${run.word} ${run.text}', box.localToGlobal(run.at));
        }
      case SortWordPainter(:final word):
        put(word.item.de, box.localToGlobal(word.body.at));
      case RailPainter(:final row, :final tile):
        for (final (i, left) in row.at.indexed) {
          put('word $i', box.localToGlobal(Offset(left, 0)));
        }
        if (tile != null) put('loose', tile.at);
      default:
    }
  }
  return places;
}

/// How long after the last touch it could be read, and stood still.
Future<({int reads, int rests})> _measure(
  WidgetTester tester, {
  required int Function() touched,
  required int until,
  void Function(int t)? at,
}) async {
  var reads = 0;
  final all = <(int, Map<String, Offset>)>[];
  for (var t = 0; t < until; t += 10) {
    at?.call(t);
    await tester.pump(const Duration(milliseconds: 10));
    if (_unfinished(tester)) reads = t;
    all.add((t, _wordsIn(tester)));
  }
  final ends = all.last.$2;
  final (rests, _) = all.lastWhere(
    (moment) => ends.entries.any((e) {
      final there = moment.$2[e.key];
      return there == null || (there - e.value).distance > 2;
    }),
    orElse: () => (touched(), const {}),
  );
  return (reads: reads - touched(), rests: rests - touched());
}

void main() {
  void inTime(({int reads, int rests}) took, String what) {
    if (const bool.fromEnvironment('TELL')) debugPrint('$what $took');
    expect(took.reads, lessThan(_most), reason: what);
    expect(took.rests, lessThan(_rests), reason: what);
  }

  for (final kind in kinds) {
    // (There the learner compares and says how it went.)
    if (kind.say) continue;
    testWidgets('${kind.name}: right, wrong, not known', (tester) async {
      for (final how in [LabAnswer.right, LabAnswer.wrong, LabAnswer.unsure]) {
        await openKind(tester, kind);
        final stage = tester.element(find.byType(RoundFrame));
        final hand = LabHand(() => stage);
        var now = 0, touched = 0;
        hand.finger.addListener(() => touched = now);
        final done = hand.answer(how);
        final took = await _measure(
          tester,
          touched: () => touched,
          until: 14000,
          at: (t) {
            now = t;
            if (kind.write && t > 1500) keyboard(tester, 0);
          },
        );
        await done;
        expect(_unfinished(tester), isFalse, reason: how.name);
        inTime(took, '${kind.name} ${how.name}');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  // (In the tables above it is the first word that isn't right, and it has all the
  // time the others need.)
  for (final (name, kind) in [
    ('sort', kinds.firstWhere((kind) => kind.name == 'sort')),
    ('deck', kinds.firstWhere((kind) => kind.name == 'deck')),
    ('plurals', const Kind('plurals', step: _plurals)),
  ]) {
    testWidgets('$name: the last word is the wrong one, or not known', (
      tester,
    ) async {
      final step = kind.exercise as SortStep;
      final items = [...step.items]..shuffle(math.Random(Kind.seed));
      for (final wrong in [true, false]) {
        await openKind(tester, kind);
        for (final item in items.take(items.length - 1)) {
          await tester.tap(find.byKey(ValueKey('column-${item.column}')));
          await frames(tester, 1500);
        }
        await tester.tap(
          wrong
              ? find.byKey(
                  ValueKey(
                    'column-${(items.last.column + 1) % step.columns.length}',
                  ),
                )
              : find.text(PageFoot.unsure),
        );
        final took = await _measure(tester, touched: () => 0, until: 4000);
        expect(_unfinished(tester), isFalse, reason: name);
        inTime(took, '$name $wrong');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets(
    'a whole sentence, written: right, in the wrong order, not known',
    (tester) async {
      for (final (task, typed) in [
        (change, 'Morgen spiele ich Fußball'),
        (change, 'Morgen ich spiele Fußball'),
        (change, null),
        (words, 'gehe ich ins Kino'),
        (words, null),
      ]) {
        await show(
          tester,
          page(
            WriteTaskView(
              task: task,
              rule: 'word_order.verb_second',
              help: true,
              seed: 3,
              cues: StepCues.alone(),
              onAnswer: (_) {},
            ),
          ),
        );
        await frames(tester, 1300);
        if (typed == null) {
          await tester.tap(find.text(PageFoot.unsure));
        } else {
          await tester.enterText(find.byType(TextField), typed);
          await tester.pump();
          await tester.tap(find.text(WriteTaskView.check));
        }
        final took = await _measure(tester, touched: () => 0, until: 4000);
        expect(_unfinished(tester), isFalse, reason: '$typed');
        inTime(took, '${task.kind.name} $typed');
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    },
  );

  group('what is wrong is seen before it changes', () {
    test('wherever things move', () {
      // (Its pill has come to its place by then, and the word for it is there.)
      expect(
        ExerciseTiming.takeIn + ExerciseTiming.seesWrong,
        greaterThanOrEqualTo(ExerciseTiming.way),
      );
      expect(ExerciseTiming.seesWhy, greaterThan(ExerciseTiming.seesWrong));
    });

    // Nothing is on its way there: until 2026-12-29 a wrong choice was gone after
    // 156 ms, and in "Warum?" and in a changed sentence it was never seen at all. (In a
    // table the wrong rows keep their look, of two pictures both stay, and the parts of
    // a word are tried until they fit.)
    for (final kind in kinds.where(
      (kind) => const {
        'gap',
        'article',
        'build',
        'hear_build',
        'choice',
        'change',
        'write',
        'why',
        'rail',
        'place_word',
      }.contains(kind.name),
    )) {
      testWidgets('with less motion, too: ${kind.name}', (tester) async {
        await openKind(tester, kind, reduceMotion: true);
        final stage = tester.element(find.byType(RoundFrame));
        final hand = LabHand(() => stage);
        var now = 0, touched = 0;
        hand.finger.addListener(() => touched = now);
        final done = hand.answer(LabAnswer.wrong);
        final took = await _measure(
          tester,
          touched: () => touched,
          until: 6000,
          at: (t) => now = t,
        );
        await done;
        expect(_unfinished(tester), isFalse);
        expect(took.reads, inInclusiveRange(600, _most - 1));
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('with less motion, too: a whole sentence, written', (
      tester,
    ) async {
      await show(
        tester,
        page(
          WriteTaskView(
            task: change,
            rule: 'word_order.verb_second',
            help: true,
            seed: 3,
            cues: StepCues.alone(),
            onAnswer: (_) {},
          ),
        ),
        reduceMotion: true,
      );
      await frames(tester, 300);
      await tester.enterText(
        find.byType(TextField),
        'Morgen ich spiele Fußball',
      );
      await tester.pump();
      await tester.tap(find.text(WriteTaskView.check));
      final took = await _measure(tester, touched: () => 0, until: 3000);
      expect(took.reads, inInclusiveRange(600, _most - 1));
    });
  });
}
