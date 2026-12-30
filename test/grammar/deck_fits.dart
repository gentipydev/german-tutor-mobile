import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/sort_base.dart';
import 'package:german_tutor_mobile/widgets/grammar/sort_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_layout.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';
import 'ink.dart';

/// The words of a sort, each drawn over all of the page's room.
final sortWords = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is SortWordPainter,
);
Iterable<SortWordPainter> sortPainters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(sortWords)
    .map((paint) => paint.painter! as SortWordPainter);

/// Each of [decks] (a sort into two columns) on a small phone at large text:
/// from the first card to the last one, all of what is asked is in sight over
/// the columns, and large enough to read; every third time one is wrong; and in
/// the end the columns hold them all, and the rule is in sight over them.
Future<void> everyDeckFits(
  WidgetTester tester,
  Iterable<SortStep> decks, {
  required bool help,
}) async {
  const scale = 1.6;
  for (final (n, step) in decks.indexed) {
    final answers = <bool>[], why = step.prompt;
    await show(
      tester,
      page(
        SortStepView(
          key: ValueKey(n),
          step: step,
          help: help,
          seed: n,
          cues: StepCues.alone(),
          onAnswer: answers.add,
        ),
      ),
      textScale: scale,
      size: const Size(320, 568),
      reduceMotion: true,
    );
    await tester.pump();
    Rect column(int c) => tester.getRect(find.byKey(ValueKey('column-$c')));
    for (var i = 0; i < step.items.length; i++) {
      final painter = sortPainters(tester).lastWhere((p) => !p.sorted);
      final SortWordPainter(:word, :sheet, :scroll) = painter;
      final room = tester.getTopLeft(sortWords.first);
      final card = word.body.rect.shift(room - Offset(0, scroll.offset));
      expect(word.item.de, sortedNow(tester), reason: why);
      expect(card.left, greaterThanOrEqualTo(0), reason: why);
      expect(card.right, lessThanOrEqualTo(320), reason: why);
      expect(card.top, greaterThanOrEqualTo(room.dy - 0.5), reason: why);
      expect(card.bottom, lessThanOrEqualTo(column(0).top), reason: why);
      expect(
        sheet.big.style.fontSize! * scale,
        greaterThanOrEqualTo(20),
        reason: why,
      );
      final to = n % 3 == 0 && i == 0 ? 1 - word.item.column : word.item.column;
      await tester.tap(find.byKey(ValueKey('column-$to')));
      await tester.pump();
      // (Sooner, the next tap would be a slip.)
      await tester.pump(const Duration(milliseconds: 260));
      expect(tester.takeException(), isNull, reason: why);
    }
    expect(answers, [n % 3 != 0], reason: why);
    final room = tester.getTopLeft(sortWords.first);
    for (final SortWordPainter(:word) in sortPainters(tester)) {
      final row = word.body.rect.shift(room), its = column(word.item.column);
      expect(its.expandToInclude(row), its, reason: '$why ${word.item.de}');
    }
    final foot = tester.getRect(find.byType(PageFoot));
    expect(column(0).bottom, lessThanOrEqualTo(foot.top), reason: why);
    expect(find.text('Weiter').hitTestable(), findsOneWidget, reason: why);
    await ruleComesInSight(tester, reason: why);
  }
  await tester.pumpWidget(const SizedBox());
  await frames(tester, 200);
}

/// On its way from its tile to its row, and as it turns into its finished form,
/// no word of any of [sorts] runs into another one, whether both have it on as
/// many lines or not; on each of [phones], given with the size of its text.
/// How many of them have a word that changes its line.
Future<int> everyWordKeepsApart(
  WidgetTester tester,
  Iterable<SortStep> sorts, {
  List<(Size, double)> phones = const [
    (Size(320, 568), 1),
    (Size(320, 568), 1.6),
    (Size(375, 667), 1),
    (Size(390, 844), 1),
    (Size(390, 844), 1.6),
  ],
}) async {
  final inks = <TextStyle, TextInk>{};
  final changing = <SortStep>{};
  for (final (n, step) in sorts.indexed) {
    for (final (size, scale) in phones) {
      await show(
        tester,
        page(
          SortStepView(
            key: ValueKey((n, size, scale)),
            step: step,
            help: true,
            seed: n,
            cues: StepCues.alone(),
            onAnswer: (_) {},
          ),
        ),
        textScale: scale,
        size: size,
        reduceMotion: true,
      );
      await tester.pump();
      Future<Rect> inkOf(StageMeasure measure, String text) async {
        final ink = inks[measure.style] ??= TextInk(measure.style);
        final box = ink[text] ?? (await tester.runAsync(() => ink.look(text)))!;
        return Offset(box.left, box.top) * scale & box.size * scale;
      }

      void apart(Map<Object, Rect> words, String when) {
        final all = words.entries.toList();
        for (var x = 1; x < all.length; x++) {
          for (var y = 0; y < x; y++) {
            expect(
              covers(all[x].value, all[y].value),
              lessThan(0.1),
              reason: '${all[y].key} and ${all[x].key} $when, $size $scale',
            );
          }
        }
      }

      // (Those that aren't drawn yet too.)
      final sheet = sortPainters(tester).first.sheet;
      final SortSheet(:big, :small) = sheet;
      for (final word in sheet.words) {
        final texts = [for (final w in word.frames.first.words) w.text];
        final home = sheet.lettersAtHome(word), row = sheet.lettersInRow(word);
        if (home.lines.join() != row.lines.join()) changing.add(step);
        // (It begins and ends exactly where it stands.)
        for (final (way, at) in [(0.0, home.at), (1.0, row.at)]) {
          for (final l in sheet.lettersAt(word, way)) {
            final off = (l.at - at[l.word]).distance;
            expect(off, lessThan(0.01), reason: '${word.item.de} $way');
            expect(l.seen, 1);
          }
        }
        for (var way = 0.0; way <= 1; way += 0.025) {
          final k = sheet.sizeAt(word, way) / big.style.fontSize!;
          final words = <Object, Rect>{};
          for (final l in sheet.lettersAt(word, way)) {
            if (l.seen <= 0.5) continue;
            final box = await inkOf(big, texts[l.word]);
            words['${texts[l.word]} (${l.word})'] =
                l.at + box.topLeft * k & box.size * k;
          }
          apart(words, 'at $way of the way');
        }
        // (A card turns as it leaves, a word on the paper once it has arrived.)
        sheet.begins(word, step.columns.length == 2 ? home : row);
        final change = sheet.turnOf(word).change;
        for (var t = 0.0; t <= 1; t += 0.025) {
          final pose = change.poseAt(t), words = <Object, Rect>{};
          for (final l in [
            ...pose.letters,
            for (final f in pose.flying) ...f.letters,
          ]) {
            if (l.opacity <= 0.5) continue;
            final box = (await inkOf(small, l.text)).shift(l.at);
            words[l.word] = words[l.word]?.expandToInclude(box) ?? box;
          }
          apart(words, 'at $t of its turn');
        }
      }
    }
  }
  await tester.pumpWidget(const SizedBox());
  await frames(tester, 200);
  return changing.length;
}
