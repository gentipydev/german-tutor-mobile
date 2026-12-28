import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/step_swipe.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import '../course/course_harness.dart' show marks, pageOf;
import 'fake_topics.dart';
import 'topic_harness.dart';

/// A topic's steps follow the finger (2026-12-27): when a page turns and when it
/// comes back, what counts meanwhile, and the sign that says so. (They did
/// before, and steps were skipped by accident; so most of this is about what
/// must not turn a page.)
void main() {
  const wide = 390.0;
  late TopicStore store;

  Future<TopicDetail> open(
    WidgetTester tester, {
    String id = 'baecker',
    int firstStep = 0,
    bool reduceMotion = false,
    bool reader = false,
  }) async {
    final detail = detailOf(id);
    store = TopicStore(FakeTopics(), ownerId: 'mia');
    addTearDown(store.dispose);
    final training = TrainingView(
      key: UniqueKey(),
      detail: detail,
      store: store,
      onClose: () {},
      random: math.Random(1),
      firstStep: firstStep,
    );
    await show(
      tester,
      page(
        !reader
            ? training
            : Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(accessibleNavigation: true),
                  child: training,
                ),
              ),
      ),
      reduceMotion: reduceMotion,
    );
    await frames(tester, 400);
    return detail;
  }

  double pager(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.offset;

  /// A finger set down in the page's middle, or [at].
  Future<_Finger> finger(WidgetTester tester, {Offset? at}) async {
    final finger = _Finger(tester, await tester.createGesture());
    await finger.gesture.down(at ?? tester.getCenter(find.byType(PageView)));
    return finger;
  }

  group('where a page lands', () {
    int lands(
      double at, {
      double speed = 0,
      double? drawn,
      int from = 2,
      int last = 5,
    }) => StepSwipe.landsOn(
      from: from,
      at: at,
      drawn: drawn ?? at - from,
      speed: speed,
      width: wide,
      last: last,
    );

    test('drawn over by a good fifth it turns, less brings it back', () {
      expect(lands(2), 2);
      expect(lands(2.21), 2);
      expect(lands(2.23), 3);
      expect(lands(2.9), 3);
      expect(lands(1.79), 2);
      expect(lands(1.77), 1);
    });

    test('thrown it turns sooner, but not by a twitch', () {
      const little = (StepSwipe.least + 0.1) / wide;
      expect(lands(2 + little, speed: StepSwipe.flick), 3);
      expect(lands(2 + little, speed: StepSwipe.flick - 1), 2);
      expect(lands(2 + little * 0.9, speed: 3000), 2);
      expect(lands(2 - little, speed: -StepSwipe.flick), 1);
    });

    test('thrown back it stays, however far it was drawn', () {
      expect(lands(2.8, speed: -StepSwipe.flick), 2);
      expect(lands(1.2, speed: StepSwipe.flick), 2);
    });

    test('caught on its way in and thrown on again, it is the next one\'s '
        'turn', () {
      // (Page 2 counts, and was still coming.)
      expect(lands(1.9, drawn: 0.4, speed: 1200), 3);
      expect(lands(1.9, drawn: 0.4), 2);
      // Caught and drawn back: the one before.
      expect(lands(1.4, drawn: -0.3), 1);
      expect(lands(1.4, drawn: -0.3, speed: -1200), 1);
    });

    test('never past a neighbour, nor past the ends', () {
      expect(lands(3.4, speed: 9000), 3);
      expect(lands(5.1, speed: 9000, from: 5), 5);
      expect(lands(-0.1, speed: -9000, from: 0), 0);
    });
  });

  group('the finger', () {
    testWidgets(
      'has the page: it goes where the finger goes, and the pill with '
      'it; nothing counts before the finger lets go',
      (tester) async {
        await open(tester);
        // How wide the pill's dot [i] is.
        double full(int i) => tester
            .getSize(
              find
                  .descendant(of: dotOf(i), matching: find.byType(DecoratedBox))
                  .first,
            )
            .width;
        expect((full(0), full(1)), (ProgressDot.pill, ProgressDot.size));

        final hand = await finger(tester);
        await hand.across(200);
        final at = pager(tester);
        expect(at, inInclusiveRange(150, 200));
        // As far as the page is over, the pill is.
        final over = at / wide * (ProgressDot.pill - ProgressDot.size);
        expect(full(0), closeTo(ProgressDot.pill - over, 0.01));
        expect(full(1), closeTo(ProgressDot.size + over, 0.01));
        expect(marks(tester).first, StepMark.current);
        // The next step can be seen, but its talk hasn't begun.
        final talk = find.byType(DialogueStepView);
        expect(tester.widget<DialogueStepView>(talk).cues.active, isFalse);

        // Back to where it came from: as if nothing had been.
        await hand.across(-190);
        await hand.rests();
        await hand.up();
        expect(pager(tester), 0);
        expect(marks(tester).first, StepMark.current);
        expect(marks(tester)[1], StepMark.waiting);
        expect((full(0), full(1)), (ProgressDot.pill, ProgressDot.size));
        expect(store.marks.swiped, isFalse);
      },
    );

    testWidgets('a little way, slowly: the page comes back; a good fifth: it '
        'turns', (tester) async {
      await open(tester);
      for (final (px, lands) in [(70.0, 0), (120.0, 1)]) {
        final hand = await finger(tester);
        await hand.across(px);
        await hand.rests();
        await hand.up();
        expect(pageOf(tester), lands);
        expect(pager(tester), lands * wide);
      }
    });

    testWidgets('a short flick turns it, too', (tester) async {
      await open(tester);
      final hand = await finger(tester);
      await hand.across(60, steps: 5, every: 8);
      await hand.up();
      expect(pageOf(tester), 1);
      expect(pager(tester), wide);
    });

    testWidgets('that changes its mind and throws the page back: it stays', (
      tester,
    ) async {
      await open(tester);
      final hand = await finger(tester);
      await hand.across(240);
      await hand.across(-90, steps: 5);
      await hand.up();
      expect(pageOf(tester), 0);
      expect(pager(tester), 0);
    });

    testWidgets('that goes more down than across scrolls, and moves no page', (
      tester,
    ) async {
      await open(tester);
      for (final way in const [Offset(0, -30), Offset(-20, -30)]) {
        final hand = await finger(tester);
        for (var i = 0; i < 10; i++) {
          await hand.goes(way);
        }
        expect(pager(tester), 0);
        await hand.up();
        expect(pageOf(tester), 0);
      }
    });

    testWidgets('one page at a time, however hard it is thrown, and never past '
        'where it lands', (tester) async {
      await open(tester);
      final hand = await finger(tester);
      await hand.across(330, steps: 6, every: 8);
      await hand.up(settle: 0);
      var before = pager(tester);
      for (var t = 0; t < 1200; t += 8) {
        await tester.pump(const Duration(milliseconds: 8));
        final now = pager(tester);
        expect(now, greaterThanOrEqualTo(before - 0.01), reason: 'at $t ms');
        expect(now, lessThanOrEqualTo(wide + 0.01), reason: 'at $t ms');
        before = now;
      }
      expect(before, wide);
      expect(pageOf(tester), 1);
    });

    testWidgets('quick ones, one after the other: a page on its way is caught, '
        'and each turns one', (tester) async {
      await open(tester);
      for (var n = 0; n < 3; n++) {
        final hand = await finger(tester);
        await hand.across(180, steps: 6, every: 12);
        await hand.up(settle: 100);
      }
      await frames(tester, 1200);
      expect(pageOf(tester), 3);
      expect(pager(tester), 3 * wide);
    });

    testWidgets('before the first step and after Fertig the page gives way a '
        'little, and comes back', (tester) async {
      final detail = await open(tester);
      var hand = await finger(tester);
      await hand.across(-300);
      expect(pager(tester), inExclusiveRange(-StepSwipePhysics.give, -10));
      await hand.up();
      expect(pager(tester), 0);
      expect(pageOf(tester), 0);

      final end = detail.steps.length;
      await open(tester, firstStep: end);
      expect(find.byType(FinishView), findsOneWidget);
      hand = await finger(tester);
      await hand.across(300);
      expect(
        pager(tester) - end * wide,
        inExclusiveRange(10, StepSwipePhysics.give),
      );
      await hand.up();
      expect(pager(tester), end * wide);
      expect(tester.takeException(), isNull);
    });

    testWidgets('goes through a whole topic to Fertig and back, answering '
        'nothing: nobody is stuck anywhere', (tester) async {
      final detail = await open(tester);
      for (var i = 1; i <= detail.steps.length; i++) {
        await drag(tester);
        expect(pageOf(tester), i, reason: '${detail.steps[i - 1]}');
      }
      expect(find.byType(FinishView).hitTestable(), findsOneWidget);
      for (var i = detail.steps.length - 1; i >= 0; i--) {
        await drag(tester, back: true);
        expect(pageOf(tester), i);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('that has taken a word in the hand carries it, and the page '
        'stays', (tester) async {
      final steps = detailOf('baecker').steps;
      final at = steps.indexWhere((s) => s is BuildStep);
      await open(tester, firstStep: at);
      await frames(tester, 1200);
      final word = cardOf((steps[at] as BuildStep).tiles.first).hitTestable();
      final lay = tester.getCenter(word.first);
      final hand = await finger(tester, at: lay);
      for (var i = 0; i < 10; i++) {
        await hand.goes(Offset(lay.dx > wide / 2 ? -14 : 14, 0));
        expect(pager(tester), at * wide);
      }
      await hand.up();
      expect(pageOf(tester), at);
      expect(pager(tester), at * wide);
    });

    testWidgets('with reduce motion the page follows it all the same', (
      tester,
    ) async {
      await open(tester, reduceMotion: true);
      await drag(tester);
      expect(pageOf(tester), 1);
      await drag(tester, back: true);
      expect(pageOf(tester), 0);
    });
  });

  group('the sign', () {
    testWidgets('says how until the learner has swiped once, on this phone; '
        'then the dot and its line are enough', (tester) async {
      await open(tester);
      await wordsLand(tester);
      final says = find.descendant(
        of: find.byType(WordsStepView, skipOffstage: false),
        matching: find.text(SwipeSign.text, skipOffstage: false),
        skipOffstage: false,
      );
      expect(says.hitTestable(), findsOneWidget);
      expect(store.marks.swiped, isFalse);
      // It goes out with its page as it is, and has no words when it comes back.
      final one = await finger(tester);
      await one.across(200);
      await one.up(settle: 60);
      expect(pageOf(tester), 1);
      expect(pager(tester), lessThan(wide - 20), reason: 'still on its way');
      expect(store.marks.swiped, isTrue);
      expect(says, findsOneWidget);
      await frames(tester, 800);
      expect(pager(tester), wide);
      expect(says, findsNothing);
      await drag(tester, back: true);
      expect(find.byType(SwipeSign).hitTestable(), findsOneWidget);
      expect(find.text(SwipeSign.text), findsNothing);
    });

    testWidgets('a tap on it goes on, but teaches nobody to swipe: its words '
        'stay', (tester) async {
      await open(tester);
      await wordsLand(tester);
      await tester.tap(weiter());
      await tester.pump();
      await frames(tester, 800);
      expect(pageOf(tester), 1);
      expect(store.marks.swiped, isFalse);
    });

    testWidgets('shows the way three times, then rests: nothing moves on the '
        'page any more', (tester) async {
      await open(tester);
      await wordsLand(tester);
      expect(tester.hasRunningAnimations, isTrue);
      await frames(
        tester,
        (SwipeSign.waits + SwipeSign.once * SwipeSign.times).inMilliseconds,
      );
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(SwipeSign).hitTestable(), findsOneWidget);
    });

    testWidgets('is at rest at once with reduce motion', (tester) async {
      await open(tester, reduceMotion: true);
      await frames(tester, 600);
      expect(find.byType(SwipeSign).hitTestable(), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is "Weiter", a button, for who uses a screen reader; and the '
        'words are there at once', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, reader: true);
      expect(find.byType(SwipeSign), findsNothing);
      final on = find.descendant(
        of: find.byType(WordsStepView),
        matching: find.byType(ContinueButton),
      );
      expect(on.hitTestable(), findsOneWidget);
      expect(find.semantics.byLabel('Weiter'), findsOne);
      await tester.tap(on);
      await tester.pump();
      await frames(tester, 800);
      expect(pageOf(tester), 1);
      handle.dispose();
    });
  });
}

/// A finger on the page, with the times a real one's events have: how fast it
/// goes counts.
class _Finger {
  _Finger(this.tester, this.gesture);

  final WidgetTester tester;
  final TestGesture gesture;
  Duration _now = Duration.zero;

  Future<void> goes(Offset way, {int every = 16}) async {
    _now += Duration(milliseconds: every);
    await gesture.moveBy(way, timeStamp: _now);
    await tester.pump(Duration(milliseconds: every));
  }

  /// [px] to the left (below 0: to the right).
  Future<void> across(double px, {int steps = 10, int every = 16}) async {
    for (var i = 0; i < steps; i++) {
      await goes(Offset(-px / steps, 0), every: every);
    }
  }

  /// It stands still for a moment: what it lets go of then isn't thrown.
  Future<void> rests() async {
    for (var i = 0; i < 12; i++) {
      await goes(Offset.zero);
    }
  }

  /// Off the page; [settle] ms later the page has landed.
  Future<void> up({int settle = 1200}) async {
    await gesture.up(timeStamp: _now);
    await tester.pump();
    await frames(tester, settle);
  }
}
