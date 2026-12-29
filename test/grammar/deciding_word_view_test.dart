// The page of "Warum?" (2026-12-23): a line drawn from the lit letters to the
// word that decides, or a tap on it; what is seen, felt and heard of that; and
// that letting go anywhere else is nothing at all.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/deciding_word.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/deciding_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';
import 'package:german_tutor_mobile/widgets/grammar/thread.dart';

import '../exercise/finger.dart';
import '../topics/topic_harness.dart';
import 'rule_line.dart';

/// "Ich helfe mein[em] Bruder.": its words by their places.
const ich = 0, helfe = 1, meinem = 2, bruder = 3;

final _helps = DecidingWord.of(
  line('Ich helfe meinem Bruder.', ['helfe', 'mein[em]'], de: 'helfen + Dativ'),
  rule: 'case.dative_verb',
)!;

/// Two of its words are lit: "bin" (1) and "gegangen" (4).
final _went = DecidingWord.of(
  line('Gestern bin ich spazieren gegangen.', [
    'Gestern',
    '[bin]',
    '[ge]gang[en]',
  ], de: 'gestern: Perfekt'),
  rule: 'tense.choice',
)!;

/// [ask]'s page, with everything on it in its place.
Future<StepRecorder> open(
  WidgetTester tester, {
  DecidingWord? ask,
  bool help = false,
  bool reduceMotion = false,
  bool reader = false,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  final log = StepRecorder();
  await show(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
        child: page(
          DecidingWordView(
            ask: ask ?? _helps,
            help: help,
            cues: log.cues,
            onAnswer: (right) => log.answer(0, right),
          ),
        ),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: scale,
    size: size,
  );
  await frames(tester, 1300);
  return log;
}

/// What draws the sentence, its thread and an answer.
CustomPaint _drawn(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .singleWhere((p) => '${p.painter.runtimeType}' == '_SheetPainter');
dynamic painter(WidgetTester tester) => _drawn(tester).painter;
Offset _origin(WidgetTester tester) =>
    tester.getTopLeft(find.byWidget(_drawn(tester)));

/// Word [i] on the page, without the room around it.
Rect wordAt(WidgetTester tester, int i) =>
    (painter(tester).sheet.boxes[i] as Rect).shift(_origin(tester));

/// Where the thread ends; and where it does when nobody has it.
Offset endOf(WidgetTester tester) =>
    _origin(tester) + (painter(tester).thread.end as Offset);
Offset restOf(WidgetTester tester) =>
    _origin(tester) +
    Thread.restOf(
      (painter(tester).sheet.hangs as List<Rect>)[painter(tester).of as int],
    );

/// The word the thread is drawn to, or the finger is on.
int? on(WidgetTester tester) => painter(tester).on as int?;

/// How far the picture of an answer has come, in ms.
double played(WidgetTester tester) =>
    (painter(tester).tells.value as double) *
    (painter(tester).answer.all as Duration).inMilliseconds;

bool told(WidgetTester tester) =>
    tester.widget<PageReason>(find.byType(PageReason)).shown;
Finder get _weiter => find.text('Weiter').hitTestable();

/// The next frame, with what was to come after no time at all.
Future<void> atOnce(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump();
}

/// [there], but for a rounding hair.
Matcher isAt(Offset there) => offsetMoreOrLessEquals(there, epsilon: 0.1);

void main() {
  group('a line drawn to the word that decides', () {
    testWidgets('from anywhere on the lit one: right, and on it goes by '
        'itself', (tester) async {
      for (final from in [
        (Rect r) => r.centerLeft + const Offset(2, 0),
        (Rect r) => r.centerRight - const Offset(2, 0),
        (Rect r) => r.bottomCenter + const Offset(0, 6),
      ]) {
        await tester.pumpWidget(const SizedBox());
        final log = await open(tester);
        final start = from(wordAt(tester, meinem));
        final finger = await carry(
          tester,
          start,
          wordAt(tester, helfe).center - start,
        );
        expect(on(tester), helfe);
        expect(log.answers, isEmpty);
        await letGo(tester, finger);
        expect(log.answers, {0: true});
        await tester.pump(const Duration(milliseconds: 300));
        expect(_weiter, findsOneWidget);
        await frames(tester, 1000);
        expect(verdictOf(tester), Verdict.right);
        expect(told(tester), isTrue);
        expect(log.firsts, isEmpty);
        await frames(tester, 6000);
        expect(log.firsts, [true]);
      }
    });

    testWidgets('its end is where the finger is, and a word draws it from '
        '44 pt on', (tester) async {
      await open(tester);
      final start = wordAt(tester, meinem).center;
      final under = wordAt(tester, helfe).bottomCenter;
      // (From below: once drawn, it is let go of a little later.)
      final finger = await carry(
        tester,
        start,
        under + const Offset(0, 150) - start,
      );
      await move(
        tester,
        finger,
        const Offset(0, DecidingWordView.reach + 4 - 150),
      );
      await frames(tester, 700);
      expect(on(tester), isNull);
      expect(
        endOf(tester),
        isAt(under + const Offset(0, DecidingWordView.reach + 4)),
      );
      await move(tester, finger, const Offset(0, -8));
      expect(on(tester), helfe);
      await frames(tester, 700);
      final to = under + const Offset(0, RuleLines.gap);
      expect((endOf(tester) - to).distance, inExclusiveRange(4, 14));
      await letGo(tester, finger);
      await frames(tester, 7000);
    });

    testWidgets('let go in empty room it goes back, and nothing has happened', (
      tester,
    ) async {
      final log = await open(tester);
      final start = wordAt(tester, meinem).center;
      final finger = await carry(tester, start, const Offset(20, 150));
      expect(on(tester), isNull);
      await letGo(tester, finger);
      await frames(tester, 1300);
      expect(log.answers, isEmpty);
      expect(endOf(tester), isAt(restOf(tester)));
      expect(find.text('Weiß nicht').hitTestable(), findsOneWidget);
      expect(_weiter, findsNothing);
      // So does a finger that the system takes away, even on a word.
      final other = await carry(
        tester,
        start,
        wordAt(tester, ich).center - start,
      );
      expect(on(tester), ich);
      await other.cancel();
      await frames(tester, 1300);
      expect(log.answers, isEmpty);
      expect(on(tester), isNull);
      expect(endOf(tester), isAt(restOf(tester)));
    });

    testWidgets('back over the lit word itself it isn\'t drawn anywhere', (
      tester,
    ) async {
      final log = await open(tester);
      final box = wordAt(tester, meinem);
      final finger = await carry(
        tester,
        box.centerLeft + const Offset(2, 0),
        Offset(box.width - 4, 0),
      );
      expect(on(tester), isNull);
      await letGo(tester, finger);
      await frames(tester, 1300);
      expect(log.answers, isEmpty);
    });

    testWidgets('of two lit words from either; both lines are there then', (
      tester,
    ) async {
      for (final (n, lit) in [(0, 1), (1, 4)]) {
        await tester.pumpWidget(const SizedBox());
        final log = await open(tester, ask: _went);
        final start = wordAt(tester, lit).center;
        final finger = await carry(
          tester,
          start,
          wordAt(tester, 0).center - start,
        );
        expect(painter(tester).of, n);
        expect(on(tester), 0);
        await letGo(tester, finger);
        expect(log.answers, {0: true});
        expect(painter(tester).sheet.lines, hasLength(2));
        await frames(tester, 7000);
      }
    });

    testWidgets('and what else is right about it counts, too', (tester) async {
      final ask = DecidingWord.of(
        line('Sie hat den Ball gefunden.', ['gefunden', 'd[en]']),
        rule: 'case.accusative',
      )!;
      final log = await open(tester, ask: ask);
      await tester.tapAt(wordAt(tester, 1).center);
      expect(log.answers, {0: true});
      await frames(tester, 7000);
    });
  });

  group('a tap', () {
    testWidgets('on a word is an answer as well', (tester) async {
      final log = await open(tester);
      await tester.tapAt(wordAt(tester, helfe).center);
      expect(log.answers, {0: true});
      await frames(tester, 7000);
      expect(log.firsts, [true]);
    });

    testWidgets('on the lit word is none, nor on the empty paper', (
      tester,
    ) async {
      final log = await open(tester);
      await tester.tapAt(wordAt(tester, meinem).center);
      await tester.pump();
      final paper = tester.getRect(find.byType(PagePaper));
      await tester.tapAt(paper.bottomRight - const Offset(12, 6));
      await frames(tester, 1300);
      expect(log.answers, isEmpty);
      expect(on(tester), isNull);
      expect(endOf(tester), isAt(restOf(tester)));
    });

    testWidgets('that slides off its word is none', (tester) async {
      final log = await open(tester);
      final finger = await tester.startGesture(wordAt(tester, helfe).center);
      await tester.pump(const Duration(milliseconds: 150));
      expect(on(tester), helfe);
      await finger.moveBy(const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 16));
      expect(on(tester), isNull);
      await finger.up();
      await frames(tester, 500);
      expect(log.answers, isEmpty);
    });

    testWidgets('comes too late once it is answered', (tester) async {
      final log = await open(tester);
      await tester.tapAt(wordAt(tester, ich).center);
      await tester.pump();
      await tester.tapAt(wordAt(tester, helfe).center);
      await frames(tester, 1500);
      expect(log.answers, {0: false});
      expect(painter(tester).answer.word, ich);
    });
  });

  group('what an answer shows', () {
    testWidgets('right: the line stands in time, then the rule', (
      tester,
    ) async {
      await open(tester);
      await tester.tapAt(wordAt(tester, helfe).center);
      await tester.pump();
      final answer = painter(tester).answer;
      // The finished sentence with its sign, 1.6 s after the finger at most.
      expect(answer.stands, lessThanOrEqualTo(const Duration(seconds: 1)));
      expect(answer.all, lessThanOrEqualTo(const Duration(milliseconds: 1600)));
      expect(verdictOf(tester), isNull);
      await frames(tester, 400);
      expect(verdictOf(tester), Verdict.right);
      expect(told(tester), isFalse);
      await frames(tester, 400);
      expect(told(tester), isTrue);
      await frames(tester, 800);
      expect(played(tester), (answer.all as Duration).inMilliseconds);
      await frames(tester, 6000);
    });

    testWidgets('right: the lit letters dip once, one after the other, and '
        'stand again', (tester) async {
      await open(tester);
      await tester.tapAt(wordAt(tester, helfe).center);
      await tester.pump();
      final answer = painter(tester).answer;
      final stands = (answer.stands as Duration).inMilliseconds;
      final all = (answer.all as Duration).inMilliseconds;
      for (final count in [1, 2, 6]) {
        var before = double.negativeInfinity;
        for (var k = 0; k < count; k++) {
          var deepest = 0.0, at = 0;
          for (var ms = 0; ms <= all; ms++) {
            final down = answer.dipAt(ms.toDouble(), k, count) as double;
            if (down > deepest) (deepest, at) = (down, ms);
          }
          expect(deepest, closeTo(1, 0.01));
          expect(at, greaterThan(stands));
          expect(at, greaterThan(before));
          before = at.toDouble();
          expect(answer.dipAt(all.toDouble(), k, count), 0);
        }
      }
      await frames(tester, 7000);
    });

    testWidgets('wrong: the right line draws itself, the rule comes, and the '
        'page waits', (tester) async {
      final log = await open(tester);
      await tester.tapAt(wordAt(tester, ich).center);
      expect(log.answers, {0: false});
      await tester.pump(const Duration(milliseconds: 300));
      expect(_weiter, findsOneWidget);
      await frames(tester, 900);
      expect(told(tester), isTrue);
      // The paper stays as it is: nothing is red, nothing shakes.
      expect(verdictOf(tester), Verdict.missed);
      await frames(tester, 20000);
      expect(log.nexts, isEmpty);
      await tester.tap(_weiter);
      expect(log.firsts, [false]);
    });

    testWidgets('drawn to a wrong word it goes back, and so it does for '
        '"Weiß nicht"', (tester) async {
      final log = await open(tester);
      final start = wordAt(tester, meinem).center;
      final finger = await carry(
        tester,
        start,
        wordAt(tester, bruder).center - start,
      );
      await letGo(tester, finger);
      expect(log.answers, {0: false});
      await frames(tester, 1300);
      expect(endOf(tester), isAt(restOf(tester)));

      await tester.pumpWidget(const SizedBox());
      final other = await open(tester);
      await tester.tap(find.text('Weiß nicht'));
      expect(other.answers, {0: false});
      await tester.pump();
      expect(painter(tester).answer.word, isNull);
      // (Nothing was picked, so nothing has to go first.)
      expect(
        painter(tester).answer.begins,
        lessThan(const Duration(milliseconds: 100)),
      );
      await frames(tester, 1300);
      expect(told(tester), isTrue);
    });

    testWidgets('a finger on the paper keeps the page', (tester) async {
      final log = await open(tester);
      await tester.tapAt(wordAt(tester, helfe).center);
      await frames(tester, 1200);
      await tester.tapAt(wordAt(tester, bruder).center);
      await frames(tester, 9000);
      expect(log.nexts, isEmpty);
      await tester.tap(_weiter);
      expect(log.firsts, [true]);
    });
  });

  group('what the hand feels:', () {
    const click = 'HapticFeedbackType.selectionClick';
    const light = 'HapticFeedbackType.lightImpact';
    const well = 'HapticFeedbackType.successNotification';

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final right = platform == TargetPlatform.iOS ? well : light;
      testWidgets(
        'taken, a word draws it, and it is right (${platform.name})',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          final felt = recordHaptics(tester);
          await open(tester);
          felt.clear();
          final start = wordAt(tester, meinem).center;
          final finger = await carry(
            tester,
            start,
            wordAt(tester, helfe).center - start,
          );
          expect(felt, [click, click]);
          await letGo(tester, finger);
          await frames(tester, 900);
          expect(felt, [click, click, right]);
          await frames(tester, 6000);
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets('nothing for a wrong one', (tester) async {
      final felt = recordHaptics(tester);
      await open(tester);
      felt.clear();
      await tester.tapAt(wordAt(tester, ich).center);
      await frames(tester, 2000);
      expect(felt, [click]);
    });
  });

  group('with reduce motion', () {
    testWidgets('it can still be drawn, and everything is there at once', (
      tester,
    ) async {
      final log = await open(tester, reduceMotion: true);
      final start = wordAt(tester, meinem).center;
      var finger = await carry(tester, start, const Offset(10, 130));
      expect(endOf(tester), isAt(start + const Offset(10, 130)));
      await letGo(tester, finger);
      expect(endOf(tester), isAt(restOf(tester)));
      expect(log.answers, isEmpty);
      finger = await carry(tester, start, wordAt(tester, helfe).center - start);
      await letGo(tester, finger);
      expect(log.answers, {0: true});
      expect(painter(tester).tells.value, 1);
      await atOnce(tester);
      expect(verdictOf(tester), Verdict.right);
      expect(told(tester), isTrue);
      await frames(tester, 6000);
      expect(log.firsts, [true]);
    });

    testWidgets(
      'and a wrong one is seen to be wrong, then the right line stands '
      'at once',
      (tester) async {
        await open(tester, reduceMotion: true);
        await tester.tapAt(wordAt(tester, bruder).center);
        await tester.pump();
        final wrong = painter(tester).tells.value;
        expect(wrong, lessThan(0.5));
        expect(verdictOf(tester), Verdict.missed);
        await tester.pump(const Duration(milliseconds: 680));
        expect(painter(tester).tells.value, wrong);
        expect(told(tester), isFalse);
        await tester.pump(const Duration(milliseconds: 40));
        expect(painter(tester).tells.value, 1);
        await atOnce(tester);
        expect(told(tester), isTrue);
      },
    );
  });

  testWidgets('for a screen reader every word is a button, the lit one is '
      'said to be that, and the rule is said once it is answered', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final log = await open(tester, reader: true, help: true);
    expect(find.bySemanticsLabel('Ich helfe meinem Bruder.'), findsOneWidget);
    for (final word in ['Ich', 'helfe', 'Bruder']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(word)),
        isSemantics(isButton: true, hasTapAction: true),
        reason: word,
      );
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('meinem')),
      isSemantics(isButton: false, isSelected: true),
    );
    expect(
      find.bySemanticsLabel(RegExp('Welches Wort braucht hier den Dativ')),
      findsOneWidget,
    );
    tester.semantics.tap(find.semantics.byLabel('helfe'));
    await frames(tester, 1500);
    expect(log.answers, {0: true});
    expect(find.bySemanticsLabel(RegExp(r'helfen \+ Dativ')), findsWidgets);
    expect(find.bySemanticsLabel('Bruder'), findsNothing);
    // It doesn't go on by itself: one would lose the thread of what is said.
    await frames(tester, 9000);
    expect(log.nexts, isEmpty);
    handle.dispose();
  });

  testWidgets('a page that has to scroll stays while the thread is in the '
      'hand', (tester) async {
    final ask = DecidingWord.of(
      line(
        'Ich möchte dir morgen Abend in der Stadt einen neuen Mantel '
        'kaufen.',
        ['kaufen', 'ein[en]'],
      ),
      rule: 'case.accusative',
    )!;
    await open(
      tester,
      ask: ask,
      help: true,
      scale: 1.6,
      size: const Size(320, 568),
    );
    final before = wordAt(tester, 0);
    final start = wordAt(tester, 8).center;
    final page = tester.getRect(find.byType(ExercisePage));
    expect(page.contains(start), isTrue);
    final finger = await carry(tester, start, const Offset(0, -120));
    expect(wordAt(tester, 0), before);
    expect(endOf(tester).dy, lessThan(start.dy - 40));
    await letGo(tester, finger);
    await frames(tester, 1300);
  });
}
