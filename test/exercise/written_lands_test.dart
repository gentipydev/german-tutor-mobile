// What the learner has written goes into the sentence it was written for, as every
// other answer goes to its gap (2026-12-28: until then the asked sentence and the
// finished one faded into each other, and the paper sank and came back). While the
// keyboard leaves, the paper goes straight to its place.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../grammar/task_views_test.dart' as tasks;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

void main() {
  /// [task] as it is asked, with the keyboard up.
  Future<void> open(
    WidgetTester tester,
    RuleTask task, {
    Size size = const Size(390, 844),
    double scale = 1,
    bool reduceMotion = false,
  }) async {
    await show(
      tester,
      RoundFrame(
        child: WriteTaskView(
          task: task,
          rule: task.kind == TaskKind.word
              ? tasks.rule
              : 'word_order.verb_second',
          help: true,
          seed: 3,
          cues: StepCues.alone(),
          onAnswer: (_) {},
        ),
      ),
      size: size,
      textScale: scale,
      reduceMotion: reduceMotion,
    );
    keyboard(tester, Kind.keyboardOn(size));
    await frames(tester, 1300);
  }

  /// [typed] and checked ("Weiß nicht" without it); then the keyboard leaves as a
  /// phone's does, and [each] frame is looked at.
  Future<void> send(
    WidgetTester tester,
    String? typed, {
    double up = 291,
    void Function(int ms)? each,
  }) async {
    if (typed == null) {
      await tester.tap(find.text(PageFoot.unsure).hitTestable());
    } else {
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump();
      // (With the keyboard's own key: on a small phone the caret's handle may lie
      // over the button.)
      await tester.testTextInput.receiveAction(TextInputAction.done);
    }
    for (var ms = 0; ms <= 1200; ms += 16) {
      await tester.pump(Duration(milliseconds: ms == 0 ? 0 : 16));
      each?.call(ms);
      final gone = Curves.easeOutCubic.transform(math.min(1, ms / 280));
      keyboard(tester, up * (1 - gone));
    }
    await frames(tester, 2000);
  }

  /// How much shows of [text], which is on the page once.
  double shows(WidgetTester tester, Finder text) {
    if (text.evaluate().isEmpty) return 0;
    var seen = 1.0;
    text.evaluate().single.visitAncestorElements((one) {
      if (one.widget case FadeTransition(:final opacity)) seen *= opacity.value;
      if (one.widget case Opacity(:final opacity)) seen *= opacity;
      return true;
    });
    return seen;
  }

  for (final (size, up) in [
    (const Size(390, 844), 291.0),
    (const Size(320, 568), Kind.keyboardOn(const Size(320, 568))),
  ]) {
    testWidgets(
      'the keys leave on the keyboard, and only then "Weiter" is there: '
      '$size',
      (tester) async {
        await open(tester, tasks.gap, size: size);
        final keys = find.text('ä'), next = find.text('Weiter');
        final foot = find.byType(FootTurn);
        final tall = tester.getSize(foot).height;
        var height = tall, least = 1.0;
        await send(
          tester,
          'einen',
          up: up,
          each: (ms) {
            if (ms == 0) {
              // (Until 2026-12-29 all of it was gone here, with the line.)
              expect(shows(tester, keys), 1);
              expect(shows(tester, next), 0);
              expect(tester.getSize(foot).height, tall);
            }
            expect(keys.hitTestable(), findsNothing, reason: '$ms ms');
            final both = math.min(shows(tester, keys), shows(tester, next));
            expect(both, lessThan(0.2), reason: '$ms ms');
            if (ms > 320) expect(keys, findsNothing);
            // (On a small phone "Weiter" needs more room than the keys had.)
            final now = tester.getSize(foot).height;
            expect((now - height).abs(), lessThan(4), reason: '$ms ms');
            height = now;
            least = math.min(least, shows(tester, keys));
          },
        );
        expect(least, 0);
        expect(shows(tester, next), 1);
        expect(next.hitTestable(), findsOneWidget);
      },
    );
  }

  testWidgets('with less motion the keys are gone at once', (tester) async {
    await open(tester, tasks.gap, reduceMotion: true);
    await tester.enterText(find.byType(TextField), 'einen');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump();
    expect(find.text('ä'), findsNothing);
    expect(shows(tester, find.text('Weiter')), 1);
  });

  Finder pill() => find.byKey(const ValueKey('pill'));

  testWidgets('a word goes from its line into its gap, and the words around it '
      'make room; none of them is there twice', (tester) async {
    await open(tester, tasks.gap);
    final line = tester.getRect(find.byType(EditableText));
    final asked = [
      for (final word in ['Ich', 'habe', 'Bruder.'])
        _wordIn(tester, find.textContaining('(ein)', findRichText: true), word),
    ];
    var last = double.infinity;
    final ways = <double>[];
    await send(
      tester,
      'einen',
      each: (ms) {
        final at = tester.getRect(
          find.descendant(of: pill(), matching: find.text('einen')),
        );
        final now = [
          for (var i = 0; i < 3; i++)
            tester.getRect(
              find.descendant(
                of: find.byKey(ValueKey('word-$i')),
                matching: find.byType(Text),
              ),
            ),
        ];
        if (ms == 0) {
          // Its letters are where they were typed, the others where they stood.
          expect(at.left, closeTo(line.left, 1));
          expect(at.center.dy, closeTo(line.center.dy, 1));
          for (final (i, word) in now.indexed) {
            expect(word.left, closeTo(asked[i].left, 0.6));
            expect(word.center.dy, closeTo(asked[i].center.dy, 1.5));
          }
          // (The asked sentence is under them only for its gap.)
          final under = tester.widget<RichText>(
            find.textContaining('(ein)', findRichText: true),
          );
          expect(
            (under.text as TextSpan).children!.single.style!.color,
            Colors.transparent,
          );
        }
        final way = now.first.center.dy - at.center.dy;
        expect(way.abs(), lessThanOrEqualTo(last + 0.1), reason: '$ms');
        ways.add(last = way.abs());
        expect(now[1].overlaps(now[2]), isFalse);
      },
    );
    expect(ways.first, greaterThan(60));
    expect(ways.last, lessThan(1));
    // It is a way, not a jump.
    for (var i = 1; i < ways.length; i++) {
      expect(ways[i - 1] - ways[i], lessThan(ways.first * 0.16));
    }
  });

  testWidgets(
    'a whole sentence goes from its line to where the asked one stood, '
    'and what it means steps aside for it',
    (tester) async {
      for (final (task, typed) in [
        (tasks.change, 'Morgen spiele ich Fußball'),
        (tasks.change, 'Morgen ich spiele Fußball'),
        (tasks.words, 'gehe ich ins Kino'),
      ]) {
        await open(tester, task);
        final line = tester.getRect(find.byType(EditableText));
        final means = find.byType(Meaning);
        Finder sentence() => find.byWidgetPredicate(
          (w) => w is SentenceWords || w is MendingSentence,
        );
        await send(
          tester,
          typed,
          each: (ms) {
            final at = tester.getRect(sentence());
            if (ms == 0) {
              expect(at.left, closeTo(line.left, 1), reason: typed);
              expect(at.top, closeTo(line.top, 1), reason: typed);
            }
            final over = at.intersect(tester.getRect(means));
            if (over.height > 0.5 * tester.getSize(means).height) {
              final seen = tester.widget<Opacity>(
                find.ancestor(of: means, matching: find.byType(Opacity)).first,
              );
              expect(seen.opacity, lessThan(0.5), reason: '$typed $ms');
            }
          },
        );
        expect(
          tester.getRect(sentence()).overlaps(tester.getRect(means)),
          isFalse,
        );
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'the paper goes straight to its place while the keyboard leaves',
    (tester) async {
      for (final (size, scale) in const [
        (Size(390, 844), 1.0),
        (Size(390, 844), 1.6),
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
      ]) {
        for (final (task, slip, typed) in [
          (tasks.gap, null, 'einen'),
          (tasks.gap, null, 'ein'),
          (tasks.gap, null, null),
          (tasks.change, null, 'Morgen spiele ich Fußball'),
          (tasks.change, null, 'Morgen ich spiele Fußball'),
          (tasks.words, null, null),
          // (With the second try: over the hint the paper is scrolled up.)
          (tasks.gap, 'eien', 'einen'),
          (tasks.gap, 'eien', 'ein'),
          (tasks.gap, 'eien', null),
          (tasks.change, 'Fußball spiele ich', 'Morgen spiele ich Fußball'),
          (tasks.words, 'gehe ich ins Kno', 'gehe ich ins Kino'),
        ]) {
          await open(tester, task, size: size, scale: scale);
          if (slip != null) {
            await tester.enterText(find.byType(TextField), slip);
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await frames(tester, 1500);
            expect(find.text(task.look(slip).de), findsOneWidget);
            // ("Weiß nicht" is there while nothing is written.)
            if (typed == null) {
              await tester.enterText(find.byType(TextField), '');
              await frames(tester, 300);
            }
          }
          double top() => tester.getTopLeft(find.byType(PagePaper)).dy;
          final tops = [top()];
          await send(
            tester,
            typed,
            up: Kind.keyboardOn(size),
            each: (_) => tops.add(top()),
          );
          final way = tops.last - tops.first;
          // (One that ends where it began goes nowhere in between, either.)
          final sign = way.abs() < 1 ? 1 : way.sign;
          var most = 0.0;
          for (var i = 1; i < tops.length; i++) {
            final on = (tops[i] - tops.first) * sign;
            // It never leaps, and once it is on its way it doesn't turn back. (Where
            // the task leaves as well, that begins three frames later: until then it
            // may go a little the other way.)
            expect(
              (tops[i] - tops[i - 1]).abs() < 24 &&
                  on > -8 &&
                  (most < 8 || on > most - 2),
              isTrue,
              reason:
                  '$size $scale ${task.shown} $slip $typed: '
                  '${[for (final t in tops.take(40)) t.round()]}',
            );
            most = math.max(most, on);
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    },
  );

  testWidgets('with a hint for the second try the line to write on is in sight '
      'with it, and the sentence where there is any room for that', (
    tester,
  ) async {
    for (final (size, scale) in const [
      (Size(390, 844), 1.0),
      (Size(390, 844), 1.6),
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      for (final (task, typed) in [
        (tasks.gap, 'eien'),
        (tasks.change, 'Fußball spiele ich morgen'),
        (tasks.words, 'gehe ich ins Kno'),
      ]) {
        final where = '$size $scale ${task.shown}';
        await open(tester, task, size: size, scale: scale);
        await tester.enterText(find.byType(TextField), typed);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await frames(tester, 1500);
        // (The window of the paper. (Until 2026-12-29 the small phone's scrolled on
        // to the end of the hint, and the line went out of it.))
        final window = tester.getRect(
          find
              .ancestor(
                of: find.byType(PagePaper),
                matching: find.byType(SingleChildScrollView),
              )
              .first,
        );
        void inSight(Rect it) {
          expect(it.top, greaterThanOrEqualTo(window.top - 0.5), reason: where);
          expect(it.bottom, lessThanOrEqualTo(window.bottom), reason: where);
        }

        inSight(tester.getRect(find.byType(TextField)));
        inSight(tester.getRect(find.text(task.look(typed).de)));
        // The task is there or it isn't, but never cut in half.
        final asks = tester.getRect(find.byType(PageTask));
        if (asks.bottom > window.top + 0.5) {
          expect(asks.top, greaterThanOrEqualTo(40), reason: where);
          expect(find.byType(PageTask).hitTestable(), findsOneWidget);
        }
        // (A whole sentence over a line for a whole one has none, where the text is
        // large or the phone small.)
        final change = task.kind == TaskKind.change;
        if (scale == 1
            ? size.width > 320 || !change
            : size.width > 320 && !change) {
          final asked = find.textContaining(
            task.shown.split('___').first.trim(),
            findRichText: true,
          );
          inSight(tester.getRect(asked.first));
          inSight(tester.getRect(find.text(task.look(typed).en)));
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the sentence is as large from the start as it is once the '
      'keyboard is up, though that may be a taller one', (tester) async {
    for (final (size, most) in const [
      (Size(390, 844), 336.0),
      (Size(402, 874), 336.0),
      (Size(440, 956), 346.0),
    ]) {
      for (final task in [tasks.gap, tasks.change, tasks.words]) {
        double letters() => tester
            .widget<EditableText>(find.byType(EditableText))
            .style
            .fontSize!;
        await open(tester, task, size: size);
        keyboard(tester, 0);
        await tester.pump();
        final first = letters();
        // (One size less, at the most, for a hint that has its room under it.)
        expect(first, greaterThanOrEqualTo(ExerciseMetrics.sentence[1]));
        for (var up = 0.0; up <= most; up += 8) {
          keyboard(tester, up);
          await tester.pump();
          expect(letters(), first, reason: '$size ${task.shown} $up');
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('less motion: it is there at once', (tester) async {
    for (final (task, typed) in [
      (tasks.gap, 'einen'),
      (tasks.change, 'Morgen spiele ich Fußball'),
    ]) {
      await open(tester, task, reduceMotion: true);
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump();
      await tester.tap(find.text(WriteTaskView.check).hitTestable());
      keyboard(tester, 0);
      await tester.pump();
      await tester.pump();
      Rect at() => tester.getRect(
        task.kind == TaskKind.word ? pill() : find.byType(SentenceWords),
      );
      final first = at();
      expect(verdictOf(tester), isNotNull);
      await frames(tester, 1500);
      expect(at(), first);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

/// Where [word] stands in the sentence [text] shows.
Rect _wordIn(WidgetTester tester, Finder text, String word) {
  final all = tester.renderObject<RenderParagraph>(text.first);
  final at = all.text.toPlainText().indexOf(word);
  return all
      .getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + word.length),
      )
      .first
      .toRect()
      .shift(all.localToGlobal(Offset.zero));
}
