// What can be done on a page besides tapping an answer, and can't be seen there, shows
// itself (2026-12-28), once on a phone: the thread of Warum?, the loose word of the
// Satzbahn, the parts of Wortbau, the swipe deck, the endings.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/shows_once.dart';
import 'package:german_tutor_mobile/widgets/grammar/sort_base.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';
import 'finger.dart';

/// A gesture, the exercise that has it, where what can be taken is now, and what is
/// tapped there to answer.
typedef Hint = ({
  Gesture gesture,
  String kind,
  Offset Function(WidgetTester tester) at,
  Offset Function(WidgetTester tester) answer,
});

CustomPaint _paint(
  WidgetTester tester,
  bool Function(CustomPainter? painter) which,
) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .lastWhere((p) => which(p.painter));
dynamic _painter(WidgetTester tester, String name) =>
    _paint(tester, (painter) => '${painter.runtimeType}' == name).painter;

/// The card on top of the deck, which is drawn last, and its place on the page.
SortWord _card(WidgetTester tester) => _cardPaint(tester).word;
SortWordPainter _cardPaint(WidgetTester tester) =>
    _paint(tester, _isCard).painter! as SortWordPainter;
bool _isCard(CustomPainter? painter) =>
    painter is SortWordPainter && painter.word.row == null;
Offset _cardAt(WidgetTester tester) =>
    tester.getTopLeft(find.byWidget(_paint(tester, _isCard))) +
    _card(tester).body.at;

/// How strongly a column draws the card now; from 1 on it would go there.
double _opens(WidgetTester tester, int column) {
  final drawn = tester
      .widget<ValueListenableBuilder<({int? column, double strength})>>(
        find.descendant(
          of: find.byKey(ValueKey('column-$column')),
          matching: find.byType(
            ValueListenableBuilder<({int? column, double strength})>,
          ),
        ),
      )
      .valueListenable
      .value;
  return drawn.column == column ? drawn.strength : 0;
}

Offset _middle(WidgetTester tester, String key) =>
    tester.getCenter(find.byKey(ValueKey(key)));

final hints = <Hint>[
  (
    gesture: Gesture.thread,
    kind: 'why',
    at: (tester) => _painter(tester, '_SheetPainter').thread.end as Offset,
    answer: (tester) => _middle(tester, 'word-0'),
  ),
  (
    gesture: Gesture.loose,
    kind: 'rail',
    at: (tester) => _middle(tester, 'loose'),
    answer: (tester) => _middle(tester, 'dock-3'),
  ),
  (
    gesture: Gesture.parts,
    kind: 'parts',
    at: (tester) => _middle(tester, 'tile-0'),
    answer: (tester) => _middle(tester, 'tile-0'),
  ),
  (
    gesture: Gesture.deck,
    kind: 'deck',
    at: _cardAt,
    answer: (tester) => _middle(tester, 'column-0'),
  ),
  (
    gesture: Gesture.endings,
    kind: 'endings',
    at: (tester) => _middle(tester, 'ending-0'),
    answer: (tester) => _middle(tester, 'ending-0'),
  ),
];

/// [hint]'s exercise on a page of its own that has just come, and every answer that
/// was given there.
Future<List<Recall>> open(
  WidgetTester tester,
  Hint hint, {
  bool reduceMotion = false,
  bool reader = false,
  bool dark = false,
}) async {
  final answers = <Recall>[];
  await tester.pumpWidget(const SizedBox());
  await show(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
        child: RoundFrame(
          child: kinds
              .firstWhere((kind) => kind.name == hint.kind)
              .view(help: true, cues: StepCues.alone(), onAnswer: answers.add),
        ),
      ),
    ),
    reduceMotion: reduceMotion,
    theme: dark ? AppTheme.dark : AppTheme.light,
  );
  return answers;
}

/// Just before it would show itself: everything stands.
final _before = ExerciseTiming.showsAfter.inMilliseconds - 50;

/// How far it gets from [rest] in the next [ms].
Future<double> _furthest(
  WidgetTester tester,
  Hint hint,
  Offset rest,
  int ms,
) async {
  var furthest = 0.0;
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
    furthest = math.max(furthest, (hint.at(tester) - rest).distance);
  }
  return furthest;
}

Matcher _isAt(Offset there) => offsetMoreOrLessEquals(there, epsilon: 0.1);

class _Phone implements ChoiceStore {
  final kept = <String, String>{};
  bool broken = false;

  @override
  Future<String?> read(String key) async =>
      broken ? throw StateError('no store') : kept[key];
  @override
  Future<void> write(String key, String value) async =>
      broken ? throw StateError('no store') : kept[key] = value;
  @override
  Future<void> remove(String key) async => kept.remove(key);
}

void main() {
  /// A phone to which every gesture is new.
  void isNew() {
    KnownGestures.current = KnownGestures();
    addTearDown(() => KnownGestures.current = KnownGestures(Gesture.values));
  }

  for (final hint in hints) {
    final Hint(:gesture, :kind, :at) = hint;

    group(kind, () {
      testWidgets('shows itself a moment after the page came, goes back and is '
          'known; nothing is answered or felt', (tester) async {
        isNew();
        final haptics = recordHaptics(tester);
        final answers = await open(tester, hint);
        await frames(tester, _before);
        final rest = at(tester);
        expect(KnownGestures.current.has(gesture), isFalse);

        expect(
          await _furthest(tester, hint, rest, 700),
          greaterThan(0.8 * ExerciseMetrics.shows),
        );
        expect(KnownGestures.current.has(gesture), isTrue);
        await frames(tester, 2400);
        expect(at(tester), _isAt(rest));
        expect(answers, isEmpty);
        expect(haptics, isEmpty);

        // And that was that: the next page doesn't any more.
        await open(tester, hint);
        await frames(tester, _before);
        expect(await _furthest(tester, hint, rest, 2400), lessThan(0.1));
      });

      testWidgets('the first touch ends it, wherever that is', (tester) async {
        isNew();
        await open(tester, hint);
        await frames(tester, _before);
        final rest = at(tester);
        await frames(tester, 400);
        final there = (at(tester) - rest).distance;
        expect(there, greaterThan(10));
        // (Over the page, in the empty corner of the round's head.)
        await tester.tapAt(const Offset(200, 20));
        // (As it was on its way it may go on by a hair before it turns back.)
        expect(await _furthest(tester, hint, rest, 1300), lessThan(there + 12));
        expect(at(tester), _isAt(rest));
      });

      testWidgets('an answer in the middle of it counts', (tester) async {
        isNew();
        await open(tester, hint);
        await frames(tester, _before);
        final rest = at(tester);
        await frames(tester, 600);
        final card = gesture == Gesture.deck ? _card(tester) : null;
        await tester.tapAt(hint.answer(tester));
        await frames(tester, 1600);
        // (What was asked is somewhere else by now, or the thread is the rule's.)
        switch (gesture) {
          case Gesture.thread:
            expect(_painter(tester, '_SheetPainter').answer, isNotNull);
          case Gesture.endings:
            // (Its pill stays: it is the second row's turn.)
            final rows = _painter(tester, '_RowsPainter').lines as List;
            expect(rows.lastIndexWhere((row) => row.open.value > 0), 1);
            expect(at(tester), _isAt(rest));
          case Gesture.deck:
            expect(card!.there, isTrue);
            expect(at(tester), _isAt(rest));
          case Gesture.loose || Gesture.parts:
            expect((at(tester) - rest).distance, greaterThan(20));
        }
        await frames(tester, 3000);
      });

      testWidgets('a finger that takes it meanwhile has it; let go, it goes '
          'home', (tester) async {
        isNew();
        final answers = await open(tester, hint);
        await frames(tester, _before);
        final rest = at(tester);
        await frames(tester, 300);
        // (The thread is drawn from its word; and an ending's copy from its pill.)
        final from = switch (gesture) {
          Gesture.thread =>
            tester.getRect(find.byKey(const ValueKey('word-2'))).center,
          _ => at(tester),
        };
        final finger = await carry(tester, from, const Offset(0, 40));
        await frames(tester, 1200);
        switch (gesture) {
          case Gesture.thread:
            expect(_painter(tester, '_SheetPainter').thread.held, isTrue);
          case Gesture.endings:
            expect(at(tester), _isAt(rest));
          case Gesture.loose || Gesture.parts || Gesture.deck:
            expect(at(tester), _isAt(from + const Offset(0, 40)));
        }
        await letGo(tester, finger);
        await frames(tester, 1600);
        expect(at(tester), _isAt(rest));
        expect(answers, isEmpty);
      });

      testWidgets(
        'who was quicker sees it the next time; who found it, never',
        (tester) async {
          isNew();
          await open(tester, hint);
          await frames(tester, _before);
          final rest = at(tester);
          // Another page before it could begin.
          await tester.pumpWidget(const SizedBox());
          expect(KnownGestures.current.has(gesture), isFalse);

          await open(tester, hint);
          await frames(tester, 900);
          final from = switch (gesture) {
            Gesture.thread => _middle(tester, 'word-2'),
            _ => at(tester),
          };
          final finger = await carry(tester, from, const Offset(0, 40));
          expect(KnownGestures.current.has(gesture), isTrue);
          await letGo(tester, finger);
          await frames(tester, 900);
          expect(await _furthest(tester, hint, rest, 2400), lessThan(0.1));
        },
      );

      testWidgets('with less motion it stands there at once, and is back at '
          'once', (tester) async {
        isNew();
        await open(tester, hint, reduceMotion: true);
        await frames(tester, _before);
        final rest = at(tester), places = <Offset>{rest};
        for (var t = 0; t < 2400; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          places.add(at(tester));
        }
        // (Its place, and one or two others.)
        expect(places.length, inInclusiveRange(2, 3));
        expect(at(tester), rest);
      });

      testWidgets('nothing moves by itself for a screen reader', (
        tester,
      ) async {
        isNew();
        await open(tester, hint, reader: true);
        await frames(tester, _before);
        final rest = at(tester);
        expect(await _furthest(tester, hint, rest, 2400), lessThan(0.1));
        expect(KnownGestures.current.has(gesture), isFalse);
      });

      testWidgets('its picture', (tester) async {
        isNew();
        await open(tester, hint);
        await frames(tester, _before + 650);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/shows_$kind.png'),
        );
        await frames(tester, 3000);
      });
    });
  }

  group(
    'the card leans by itself, and that is no part of the learner\'s way',
    () {
      final hint = hints.firstWhere((hint) => hint.kind == 'deck');

      /// The card on top, as it leans furthest to the right; and where it lay.
      Future<({List<Recall> answers, SortWord card, Offset home, Offset at})>
      leaning(WidgetTester tester) async {
        isNew();
        final answers = await open(tester, hint);
        await frames(tester, _before);
        final home = _cardAt(tester);
        await frames(tester, 2 * ExerciseTiming.showsFor.inMilliseconds);
        final at = _cardAt(tester);
        expect(at.dx - home.dx, greaterThan(50));
        return (answers: answers, card: _card(tester), home: home, at: at);
      }

      int? drawn(WidgetTester tester) => [
        for (var i = 0; i < 2; i++)
          if (_opens(tester, i) >= 1) i,
      ].firstOrNull;

      testWidgets('a little further, and let go, it goes home', (tester) async {
        final (:answers, :card, :home, :at) = await leaning(tester);
        final finger = await carry(tester, at, const Offset(40, 0));
        // (It stays under the finger.)
        expect(_cardAt(tester), _isAt(at + const Offset(40, 0)));
        expect(drawn(tester), isNull);
        await letGo(tester, finger);
        await frames(tester, 1600);
        expect(card.row, isNull);
        expect(_cardAt(tester), _isAt(home));
        expect(answers, isEmpty);
      });

      testWidgets('carried to a side as far as ever, it goes there', (
        tester,
      ) async {
        for (final (by, column) in [(-95.0, 0), (95.0, 1)]) {
          final (answers: _, :card, home: _, :at) = await leaning(tester);
          final finger = await carry(tester, at, Offset(by, 0));
          expect(drawn(tester), column);
          await letGo(tester, finger);
          await frames(tester, 1600);
          expect(card.row, isNotNull);
          expect(card.right, card.item.column == column);
        }
      });

      testWidgets('thrown back over the deck, it goes to that side', (
        tester,
      ) async {
        final (answers: _, :card, home: _, :at) = await leaning(tester);
        await tester.flingFrom(at, const Offset(-50, 0), 800);
        await frames(tester, 1600);
        expect(card.row, isNotNull);
        expect(card.right, card.item.column == 0);
      });
    },
  );

  testWidgets('answered without a touch while it shows, nothing stays lit', (
    tester,
  ) async {
    isNew();
    await open(tester, hints.firstWhere((hint) => hint.kind == 'deck'));
    await frames(tester, _before + 600);
    final card = _card(tester);
    expect(_opens(tester, 0), greaterThan(0.5));
    // (A switch, or a key.)
    tester.widget<PageFoot>(find.byType(PageFoot)).onUnsure!();
    await frames(tester, 1600);
    expect(card.there, isTrue);
    expect(card.lift.value, 0);
    for (var i = 0; i < 2; i++) {
      expect(_opens(tester, i), 0, reason: '$i');
    }
    await frames(tester, 3000);
  });

  group('a phone remembers', () {
    test('what has shown itself, and nothing else', () async {
      final phone = _Phone();
      final known = await KnownGestures.load(phone);
      expect(Gesture.values.where(known.has), isEmpty);
      known
        ..add(Gesture.deck)
        ..add(Gesture.thread)
        ..add(Gesture.deck);
      final next = await KnownGestures.load(phone);
      expect(Gesture.values.where(next.has), {Gesture.thread, Gesture.deck});
    });

    test('and if it can’t, a gesture shows itself once more, no more than '
        'that', () async {
      final known = await KnownGestures.load(_Phone()..broken = true);
      expect(known.has(Gesture.deck), isFalse);
      known.add(Gesture.deck);
      expect(known.has(Gesture.deck), isTrue);
    });
  });
}
