// The one page every exercise stands on (2026-12-23): how large its sentence
// is, where the thumb finds the answers, that nothing jumps when one lands,
// that every edge can be seen; and how each kind looks on a big and a small
// phone, with small and large text, light and dark.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/tutor_colors.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/answer_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/deciding_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/endings_view.dart'
    show EndingsStepView;
import 'package:german_tutor_mobile/widgets/grammar/rail_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_layout.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';

import '../theme/contrast_test.dart' show contrast;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

/// How large the sentence on the paper is set: a choice's while it is open are
/// on its cards.
double lettersOf(WidgetTester tester) {
  final task = find.byType(TaskPaper).evaluate();
  if (task.isNotEmpty) {
    return (task.first.widget as TaskPaper).sheet.given.fontSize!;
  }
  final flow = find.byType(FlowSentence).evaluate();
  if (flow.isNotEmpty) return (flow.first.widget as FlowSentence).flow.size;
  final set = find.byType(SentenceWords).evaluate();
  if (set.isNotEmpty) return (set.first.widget as SentenceWords).sentence.size;
  for (final paint in tester.widgetList<CustomPaint>(
    find.byType(CustomPaint),
  )) {
    final painter = paint.painter;
    if (painter is StagePainter) return painter.measure.style.fontSize!;
    if (painter is RailPainter) return painter.rail.size;
    // (A table's rows and the words to sort: their files' own painters.)
    final name = '${painter.runtimeType}';
    if (name == '_RowsPainter') {
      return (painter as dynamic).table.measure.style.fontSize as double;
    }
    if (name == '_SheetPainter') {
      return (painter as dynamic).sheet.set.size as double;
    }
    if (name == 'SortWordPainter') {
      return (painter as dynamic).sheet.big.style.fontSize as double;
    }
  }
  fail('no sentence');
}

final _header = find.byType(ProgressDots);

/// The foot of the page to write on: the letters its keyboard hides, and the button.
final _rowOverKeys = find
    .ancestor(of: find.byType(UnsureButton), matching: find.byType(Row))
    .first;

/// Everything the learner can answer with now, without the foot.
List<Rect> answersOf(WidgetTester tester) => [
  for (final e in find.byType(AnswerPill).evaluate())
    if ((e.widget as AnswerPill).onTap != null) _rectOf(e),
  for (final e in find.byType(OptionCard).evaluate())
    if ((e.widget as OptionCard).onTap != null) _rectOf(e),
  // (A dock that doesn't show takes no taps.)
  for (final e in find.byType(Pressable).evaluate())
    if (e.findAncestorWidgetOfExactType<OptionCard>() == null &&
        !e.findAncestorWidgetOfExactType<IgnorePointer>()!.ignoring)
      _rectOf(e),
  // (The words of a sentence on its paper.)
  for (var i = 0; find.byKey(ValueKey('word-$i')).evaluate().isNotEmpty; i++)
    if (find.byType(DecidingWordView).evaluate().isNotEmpty)
      tester.getRect(find.byKey(ValueKey('word-$i'))),
];

Rect _rectOf(Element e) {
  final box = e.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// How much of [e] shows, by everything it lies in.
double _seen(Element e) {
  var seen = 1.0;
  for (RenderObject? r = e.renderObject; r != null; r = r.parent) {
    seen *= switch (r) {
      RenderOpacity(:final opacity) => opacity,
      RenderAnimatedOpacity(:final opacity) => opacity.value,
      _ => 1,
    };
  }
  return seen;
}

/// The lines drawn around things: their colour, and whether they lie on the
/// paper.
Iterable<(Color, bool)> edgesOf(WidgetTester tester) sync* {
  for (final e in find.byType(DecoratedBox).evaluate()) {
    final side = switch ((e.widget as DecoratedBox).decoration) {
      BoxDecoration(border: Border(:final top)) => top,
      ShapeDecoration(shape: RoundedRectangleBorder(:final side)) => side,
      ShapeDecoration(shape: LookEdge(:final side)) => side,
      _ => BorderSide.none,
    };
    if (side.style == BorderStyle.none || side.width == 0) continue;
    if (side.color.a < 0.02 || _seen(e) < 0.99) continue;
    yield (side.color, e.findAncestorWidgetOfExactType<PagePaper>() != null);
  }
}

/// What stands on each kind's paper once it is answered; the others are tables.
const _ends = {
  'gap': 'Ich fahre mit dem Bus zur Arbeit.',
  'article': 'die Schwester',
  'build': 'Meine Schwester kann schon gut schwimmen.',
  'hear_build': 'Kann ich mit Karte bezahlen?',
  'choice': 'Heute gehe ich ins Kino.',
  'change': 'Heute trinke ich Tee.',
  'write': 'Ich habe einen Bruder.',
  'say': 'Ich habe einen Bruder.',
  'why': 'Ich helfe meinem Bruder.',
  'rail': 'Er schläft, weil er krank ist.',
  'parts': 'Ich lese zwei Bücher.',
  'parts_two': 'Wir haben schon Brot eingekauft.',
  'place': 'Die Maus läuft unter dem Tisch.',
  'place_word': 'Die Katze läuft in den Garten.',
};

final _spaces = RegExp('[ \u00A0]');

/// The words on the paper, each where it is drawn now, in the order they are read:
/// line by line, from the left.
List<({String text, Rect at})> _wordsOn(WidgetTester tester) {
  final words = <({String text, Rect at})>[];
  void text(Finder from) {
    for (final e
        in find.descendant(of: from, matching: find.byType(Text)).evaluate()) {
      words.add((text: (e.widget as Text).data!, at: _rectOf(e)));
    }
  }

  final paper = tester.getRect(find.byType(PagePaper));
  text(find.byType(FlowSentence));
  // (A gap's word, and those a sentence is built of, lie over the paper.)
  for (final e in find.byType(AnswerPill).evaluate()) {
    if (e.findAncestorWidgetOfExactType<FlowSentence>() != null) continue;
    if (paper.contains(_rectOf(e).center)) {
      text(find.byElementPredicate((it) => it == e));
    }
  }
  for (final e in find.byType(CustomPaint).evaluate()) {
    final to = (e.renderObject! as RenderBox).localToGlobal(Offset.zero);
    void placed(Iterable<PlacedWord> all) => words.addAll([
      for (final word in all) (text: word.text, at: word.rect.shift(to)),
    ]);
    switch ((e.widget as CustomPaint).painter) {
      case StagePainter(:final pose, :final measure, words: true):
        for (final run in pose.letters) {
          words.add((
            text: run.text,
            at: (to + run.at) & Size(measure.width(run.text), measure.height),
          ));
        }
      case RailPainter(
        :final rail,
        :final row,
        :final place,
        :final tile,
        :final at,
      ):
        placed(
          rail
              .frame(
                row.at,
                place: place,
                bare: Rect.fromCenter(
                  center: tile!.at + at,
                  width: rail.bareAt(place!),
                  height: rail.measure.height,
                ),
              )
              .words,
        );
      case final painter? when '${painter.runtimeType}' == '_SheetPainter':
        placed((painter as dynamic).sheet.set.frame.words as List<PlacedWord>);
      default:
    }
  }
  words.sort((a, b) {
    final down = a.at.center.dy - b.at.center.dy;
    return (down.abs() > a.at.height / 2 ? down : a.at.left - b.at.left).sign
        .toInt();
  });
  return words;
}

void main() {
  for (final kind in kinds) {
    group(kind.name, () {
      for (final (:size, :scale, dark: _) in looks.where((l) => !l.dark)) {
        final on = '${size.width.round()} × ${size.height.round()} at $scale';
        testWidgets('$on: large enough to read, the answers where the thumb '
            'is, and none over another', (tester) async {
          await openKind(tester, kind, size: size, scale: scale);
          expect(tester.takeException(), isNull);
          if (kind.name != 'choice') {
            // (On the screen: a word wider than a small phone's paper at large
            // text is all that is set smaller.)
            expect(lettersOf(tester) * scale, greaterThanOrEqualTo(20));
            if (scale == 1) {
              expect(lettersOf(tester), greaterThanOrEqualTo(20));
            }
          }
          final low = size.height - (kind.write ? Kind.keyboardOn(size) : 0);
          final foot = tester.getRect(
            find.byType(PageFoot).evaluate().isEmpty
                ? _rowOverKeys
                : find.byType(PageFoot),
          );
          expect(foot.bottom, lessThanOrEqualTo(low + 0.5));
          if (kind.write) {
            // The task is there, but where large text needs its room.
            if (scale == 1 || size.height > 600) {
              final task = tester.getRect(find.byType(PageTask));
              expect(task.top, greaterThan(tester.getRect(_header).bottom));
            }
            // Over the keyboard one row; the place to write in is in sight,
            // and the line with its gap; over a tall keyboard, too.
            for (final tall in [false, true]) {
              keyboard(tester, Kind.keyboardOn(size, tall: tall));
              await frames(tester, 600);
              final row = tester.getRect(_rowOverKeys);
              expect(row.height, lessThan(60));
              final place = tester.getRect(find.byType(TextField));
              expect(place.bottom, lessThanOrEqualTo(row.top));
              final line = tester.getRect(
                find.textContaining('Ich habe', findRichText: true).first,
              );
              final window = tester.getRect(
                find
                    .ancestor(
                      of: find.byType(TaskPaper),
                      matching: find.byType(SingleChildScrollView),
                    )
                    .first,
              );
              expect(line.top, greaterThanOrEqualTo(window.top - 0.5));
            }
            keyboard(tester, Kind.keyboardOn(size));
            await frames(tester, 600);
          }
          if (kind.say) {
            // (Nothing to answer with before it is said: "Zeigen".)
            expect(foot.center.dy, greaterThan(low * 2 / 3));
          } else {
            final answers = answersOf(tester);
            final lowest = answers
                .map((r) => r.bottom)
                .reduce((a, b) => a > b ? a : b);
            if (kind.why) {
              // What one touches is on the paper: lower than another sentence, in
              // the middle of its sheet.
              if (scale == 1) {
                final paper = tester.getRect(find.byType(PagePaper));
                final sheet = tester.widget<PageSheet>(find.byType(PageSheet));
                final task = tester.getRect(find.byType(PageTask));
                final room = foot.top - task.bottom;
                expect(
                  paper.center.dy,
                  greaterThan(task.bottom + room * PageZones.third),
                );
                expect(
                  paper.center.dy,
                  lessThanOrEqualTo(task.bottom + room / 2),
                );
                if (size.height > 600) {
                  expect(
                    paper.center.dy,
                    closeTo(paper.top + (sheet.least - sheet.above) / 2, 1),
                  );
                }
              }
            } else {
              expect(lowest, greaterThan(low * 2 / 3));
            }
            for (final (i, a) in answers.indexed) {
              expect(a.left, greaterThanOrEqualTo(0));
              expect(a.right, lessThanOrEqualTo(size.width));
              // (But for what a double can't hold.)
              expect(a.height, greaterThan(ExerciseMetrics.touch - 0.1));
              expect(a.width, greaterThan(ExerciseMetrics.touch - 0.1));
              for (final b in answers.skip(i + 1)) {
                expect(a.deflate(0.5).overlaps(b.deflate(0.5)), isFalse);
              }
            }
          }
          await answerKind(tester, kind);
          expect(tester.takeException(), isNull);
          expect(lettersOf(tester) * scale, greaterThanOrEqualTo(20));
          if (!kind.say) {
            expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
            return;
          }
          // What was to be said is all there to compare with.
          final said = tester.getRect(cardOf('einen'));
          final asks = answersOf(tester);
          expect(asks, hasLength(3));
          final top = asks.map((r) => r.top).reduce((a, b) => a < b ? a : b);
          expect(said.bottom, lessThan(top));
          expect(said.top, greaterThan(tester.getRect(_header).bottom));
        });
      }

      testWidgets('a phone that is turned has it all again, however much of '
          'the page it shows', (tester) async {
        for (final scale in [1.0, 1.6]) {
          for (final answered in [false, true]) {
            await openKind(tester, kind, scale: scale);
            if (answered) await answerKind(tester, kind);
            for (final size in const [
              Size(844, 390),
              Size(390, 844),
              Size(568, 320),
              Size(320, 568),
            ]) {
              tester.view.physicalSize = size * 3;
              keyboard(tester, 0);
              await tester.pump();
              expect(tester.takeException(), isNull, reason: '$size, $scale');
              await frames(tester, 300);
            }
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 300);
          }
        }
      });

      for (final dark in [false, true]) {
        testWidgets('every edge can be seen, ${dark ? 'dark' : 'light'}', (
          tester,
        ) async {
          final theme = dark ? AppTheme.dark : AppTheme.light;
          final paper = SpeechBubble.fillFor(theme.colorScheme);
          final tutor = theme.extension<TutorColors>()!;
          int look() {
            var n = 0;
            for (final (edge, onPaper) in edgesOf(tester)) {
              n++;
              for (final under in [
                if (onPaper)
                  paper
                else ...[
                  tutor.ambientWashTop,
                  tutor.ambientWashBottom,
                ],
              ]) {
                expect(
                  contrast(Color.alphaBlend(edge, under), under),
                  greaterThanOrEqualTo(3),
                );
              }
            }
            return n;
          }

          await openKind(tester, kind, dark: dark);
          // (A sentence to say has none before it is said; one whose words are
          // touched, only the ring at its thread's end.)
          expect(look(), kind.say || kind.why ? 0 : greaterThan(0));
          if (kind.rail) {
            // (Its loose word's, and with that its docks'.)
            expect(look(), 1);
            await showDocks(tester);
            expect(look(), 5);
            await tester.tap(find.byKey(const ValueKey('loose')));
            await frames(tester, 900);
          }
          await answerKind(tester, kind);
          look();
        });
      }

      for (final state in [
        'open',
        if (kind.rail) 'docks',
        if (kind.name == 'parts_two') 'places',
        'answered',
      ]) {
        testWidgets('looks: $state', (tester) async {
          final shots = <ui.Image>[];
          for (final (:size, :scale, :dark) in looks) {
            await openKind(tester, kind, size: size, scale: scale, dark: dark);
            if (state == 'answered') await answerKind(tester, kind);
            if (state == 'docks') await showDocks(tester);
            if (state == 'places') await showPlaces(tester, kind);
            final page = tester.renderObject<RenderRepaintBoundary>(
              find
                  .ancestor(
                    of: find.byType(AmbientWash),
                    matching: find.byType(RepaintBoundary),
                  )
                  .first,
            );
            shots.add((await tester.runAsync(() => page.toImage()))!);
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 300);
          }
          final sheet = (await tester.runAsync(() => _sheet(shots)))!;
          await expectLater(
            sheet,
            matchesGoldenFile('goldens/${kind.name}_$state.png'),
          );
          await frames(tester, 9000);
        });
      }
    });
  }

  group('answered, all of the sentence stands on its paper, in its order, and no word '
      'on another:', () {
    for (final (:size, :scale, dark: _) in looks.where((l) => !l.dark)) {
      for (final help in [true, false]) {
        testWidgets('${size.width.round()} × ${size.height.round()} at $scale, '
            '${help ? 'with' : 'without'} English', (tester) async {
          for (final kind in kinds) {
            final ends = _ends[kind.name];
            if (ends == null) continue;
            await openKind(tester, kind, size: size, scale: scale, help: help);
            await answerKind(tester, kind);
            expect(tester.takeException(), isNull, reason: kind.name);
            final words = _wordsOn(tester);
            expect(
              words.map((word) => word.text).join().replaceAll(_spaces, ''),
              ends.replaceAll(_spaces, ''),
              reason: kind.name,
            );
            final paper = tester.getRect(find.byType(PagePaper));
            for (final (i, (:text, :at)) in words.indexed) {
              final why = '${kind.name}: “$text” $at on $paper';
              const beside = ExerciseMetrics.inset - 0.5;
              expect(at.left, greaterThan(paper.left + beside), reason: why);
              expect(at.right, lessThan(paper.right - beside), reason: why);
              expect(at.top, greaterThan(paper.top), reason: why);
              expect(at.bottom, lessThan(paper.bottom), reason: why);
              for (final other in words.skip(i + 1)) {
                expect(
                  at.deflate(0.5).overlaps(other.at.deflate(0.5)),
                  isFalse,
                  reason: '$why, “${other.text}” ${other.at}',
                );
              }
            }
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 300);
          }
        });
      }
    }
  });

  testWidgets('the paper stays where it is as an answer lands', (tester) async {
    for (final kind in kinds) {
      // (A choice's card becomes the paper, a written line's place goes, and a
      // deck of cards has a paper only once it is sorted.)
      if (const ['choice', 'write', 'say', 'deck'].contains(kind.name)) {
        continue;
      }
      await openKind(tester, kind);
      final before = tester.getRect(find.byType(PagePaper));
      await answerKind(tester, kind);
      expect(tester.getRect(find.byType(PagePaper)), before, reason: kind.name);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  testWidgets('with reduce motion everything stands at once', (tester) async {
    final gap = kinds.first;
    await openKind(tester, gap, reduceMotion: true);
    await tester.tap(cardOf('dem'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    final pill = tester.getRect(cardOf('dem'));
    await frames(tester, 500);
    expect(tester.getRect(cardOf('dem')), pill);
    expect(find.text('mit + Dativ'), findsOneWidget);
  });

  testWidgets('B1 and above: a long note takes the reason\'s place, and '
      'scrolls where it has to; the foot stays', (tester) async {
    const note =
        'Nach „trotzdem“ steht das Verb sofort: Trotzdem gehe ich spazieren. '
        '„Obwohl“ leitet dagegen einen Nebensatz ein, und das Verb steht am '
        'Ende: Obwohl es regnet, gehe ich spazieren.';
    const kind = Kind(
      'gap',
      step: {
        'type': 'gap',
        'sentence': 'Es regnet stark, ___ gehe ich heute spazieren.',
        'options': ['trotzdem', 'obwohl', 'weil'],
        'note': note,
      },
    );
    for (final (:size, :scale, dark: _) in looks.where((l) => !l.dark)) {
      await openKind(tester, kind, size: size, scale: scale);
      final foot = tester.getRect(find.byType(PageFoot));
      await answerKind(tester, kind);
      expect(tester.takeException(), isNull);
      final said = find.text(note);
      final window = find
          .ancestor(of: said, matching: find.byType(SingleChildScrollView))
          .first;
      // To its last line, over the foot.
      await tester.drag(window, const Offset(0, -900), warnIfMissed: false);
      await frames(tester, 600);
      expect(tester.getRect(said).bottom, lessThanOrEqualTo(foot.top + 0.5));
      expect(tester.getRect(find.byType(PageFoot)), foot);
      expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  group('the zones', () {
    const room = PageRoom(390, 640);
    test('the paper\'s middle a third of the way down, the answers over the '
        'foot', () {
      final zones = PageZones.of(room, paper: 120, answers: 52, reason: 60);
      expect(zones.paper.center.dy, closeTo(640 / 3, 0.01));
      expect(zones.answers.bottom, 640 - ExerciseMetrics.last);
      expect(zones.answers.height, 52);
      expect(zones.scrolls, isFalse);
    });

    test('where the reason would have no room the paper stands higher from '
        'the start; then both scroll, never the answers', () {
      const small = PageRoom(320, 380);
      final some = PageZones.of(small, paper: 150, answers: 52, reason: 180);
      expect(some.paper.center.dy, lessThan(380 / 3));
      expect(
        some.paper.bottom + ExerciseMetrics.under + 180,
        lessThanOrEqualTo(some.answeredEnd + 0.01),
      );
      expect(some.scrolls, isFalse);
      final more = PageZones.of(small, paper: 150, answers: 52, reason: 400);
      expect(more.paper.top, 0);
      expect(more.scrolls, isTrue);
      expect(more.answers, some.answers);
      expect(more.room.height, 380);
    });

    test('only where the answers leave nothing of the paper, and there is no '
        'more room, the page grows', () {
      const last = PageRoom(320, 380, lead: 60, last: true);
      final zones = PageZones.of(last, paper: 120, answers: 330);
      expect(zones.crowded, isTrue);
      expect(zones.room.height, greaterThan(380));
      expect(zones.answers.top, greaterThanOrEqualTo(zones.paper.bottom));
    });

    test('what is lifted has its room over the paper, where the page has none '
        'to spare', () {
      final free = PageZones.of(room, paper: 120, answers: 52, reason: 60);
      final same = PageZones.of(
        room,
        paper: 120,
        answers: 52,
        reason: 60,
        over: 16,
      );
      expect(same.paper, free.paper);
      const small = PageRoom(320, 380, lead: 60, last: true);
      final tight = PageZones.of(
        small,
        paper: 150,
        answers: 52,
        reason: 400,
        over: 16,
      );
      expect(tight.paper.top, 76);
      expect(tight.scrolls, isTrue);
      // (It would fit but for that: then it doesn't scroll for it.)
      PageZones just(double over) => PageZones.of(
        const PageRoom(320, 380),
        paper: 150,
        answers: 52,
        // (With the room around it, which the sheet has on both sides.)
        reason: 186,
        over: over,
      );
      expect(just(0).scrolls, isFalse);
      expect(just(16).scrolls, isFalse);
      expect(just(16).paper.top, inInclusiveRange(0, 10));
      // Nor is the paper cut off for it before there is an answer.
      final open = PageZones.of(
        const PageRoom(320, 380),
        paper: 60,
        answered: 150,
        answers: 280,
        reason: 400,
        over: 34,
      );
      expect(open.scrolls, isTrue);
      expect(open.paper.bottom, lessThanOrEqualTo(open.openEnd + 0.01));
    });

    test('what is told while there are answers still has its room over them, '
        'or is there to be scrolled to', () {
      PageZones told(PageRoom room, double told, {double answers = 160}) =>
          PageZones.of(
            room,
            paper: 120,
            answers: answers,
            reason: 90,
            told: told,
            whole: true,
          );
      final free = told(room, 40);
      expect(free.scrolls, isFalse);
      expect(
        free.paper.bottom + ExerciseMetrics.under + 40,
        lessThanOrEqualTo(free.openEnd + 0.01),
      );
      // (With nothing to tell it is as it always was.)
      expect(
        told(room, 0).paper,
        PageZones.of(
          room,
          paper: 120,
          answers: 160,
          reason: 90,
          whole: true,
        ).paper,
      );
      const small = PageRoom(320, 380);
      expect(told(small, 0).scrolls, isFalse);
      final tight = told(small, 60, answers: 220);
      expect(tight.scrolls, isTrue);
      expect(tight.answers.bottom, 380 - ExerciseMetrics.last);
    });

    test('with the keyboard up the paper comes down to it', () {
      final up = PageZones.of(room, paper: 160, keyboard: 1);
      expect(up.paper.bottom, closeTo(640 - ExerciseMetrics.overKeys, 0.01));
    });
  });

  group('the pills', () {
    PillRows rows(
      List<String> texts, {
      double width = 342,
      double scale = 1,
      double largest = double.infinity,
    }) => PillRows.of(
      texts,
      text: AppTheme.light.textTheme,
      scaler: TextScaler.linear(scale),
      width: width,
      most: 400,
      largest: largest,
    );

    testWidgets(
      'are never larger than their sentence; and where a word as wide '
      'as the paper made that one tiny, they have their least size',
      (tester) async {
        expect(rows(['ist'], largest: 26).size, 20);
        expect(rows(['ist'], largest: 18).size, 18);
        for (final scale in [1.0, 1.6]) {
          final tiny = rows(['zurückgekommen'], scale: scale, largest: 9);
          expect(tiny.size, scale == 1 ? 14 : 12);
          expect(tiny.pills.single.left, greaterThanOrEqualTo(0));
        }
      },
    );

    testWidgets('52 high and 12 apart, in the middle; none is left alone in a '
        'last row', (tester) async {
      final three = rows(['dem', 'den', 'der']);
      expect(three.pills.map((p) => p.height).toSet(), {ExerciseMetrics.pill});
      expect(
        three.pills[1].left - three.pills[0].right,
        closeTo(ExerciseMetrics.between, 0.01),
      );
      expect(three.pills.first.left, closeTo(342 - three.pills.last.right, 1));
      final five = rows(['um', 'sieben', 'Uhr', 'auf', 'stehen']);
      final tops = [for (final p in five.pills) p.top];
      expect(tops.toSet(), hasLength(2));
      expect(tops.where((t) => t == tops.last), hasLength(greaterThan(1)));
    });

    testWidgets('never wider than their zone, whatever the text', (
      tester,
    ) async {
      for (final width in [272.0, 342.0]) {
        for (final scale in [1.0, 1.3, 1.6]) {
          final wide = rows(
            ['Krankenversicherung', 'umsteigen', 'die Tabletten'],
            width: width,
            scale: scale,
          );
          for (final p in wide.pills) {
            expect(p.left, greaterThanOrEqualTo(-0.5));
            expect(p.right, lessThanOrEqualTo(width + 0.5));
            expect(p.height, greaterThanOrEqualTo(ExerciseMetrics.touch));
          }
        }
      }
    });
  });

  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    test('words on everything to tap, $name >= 4.5, edges >= 3', () {
      final scheme = theme.colorScheme;
      final tutor = theme.extension<TutorColors>()!;
      final paper = SpeechBubble.fillFor(scheme);
      for (final look in CardLook.values) {
        for (final article in [null, 'der', 'die', 'das']) {
          final (:fill, :edge, :ink) = exerciseLook(
            look,
            scheme: scheme,
            tutor: tutor,
            article: article,
          );
          final why = '${look.name} $article';
          expect(contrast(ink, fill), greaterThanOrEqualTo(4.5), reason: why);
          for (final under in [
            paper,
            tutor.ambientWashTop,
            tutor.ambientWashBottom,
          ]) {
            expect(
              contrast(Color.alphaBlend(edge, under), under),
              greaterThanOrEqualTo(3),
              reason: why,
            );
          }
        }
      }
      double over(Color color, Color under) =>
          contrast(Color.alphaBlend(color, under), under);
      // An empty place, over the paper and over itself; and the lines to write on, and
      // that a word goes on, which are as strong.
      final place = EmptyPlace.look(scheme.primary, 0);
      for (final under in [paper, Color.alphaBlend(place.fill, paper)]) {
        expect(over(place.line, under), greaterThanOrEqualTo(3));
      }
      // A table's rows before their turn.
      final waits = EndingsStepView.waiting(scheme.onSurfaceVariant);
      expect(over(waits.words, paper), greaterThanOrEqualTo(4.5));
      expect(over(waits.line, paper), greaterThanOrEqualTo(3));
    });
  }

  test('(the kinds of this file are what the pieces say)', () {
    for (final kind in kinds) {
      if (kind.step case final step?) {
        expect(() => Pieces.parse(step), returnsNormally, reason: kind.name);
      }
    }
  });
}

/// The pages side by side, the small phones after the big ones.
Future<ui.Image> _sheet(List<ui.Image> shots) {
  const gap = 12.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  var left = 0.0, tall = 0.0;
  for (final shot in shots) {
    canvas.drawImage(
      shot,
      Offset(left, 0),
      Paint()..filterQuality = FilterQuality.medium,
    );
    left += shot.width + gap;
    if (shot.height > tall) tall = shot.height.toDouble();
  }
  final sheet = recorder.endRecording();
  // (Smaller than they are, so the repo stays small; and on a grey ground.)
  const scale = 0.6;
  final small = ui.PictureRecorder();
  Canvas(small)
    ..drawColor(const Color(0xFF80808A), BlendMode.src)
    ..scale(scale)
    ..drawPicture(sheet);
  return small.endRecording().toImage(
    ((left - gap) * scale).round(),
    (tall * scale).round(),
  );
}
