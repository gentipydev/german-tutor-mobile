// A paper that is longer than its window (small phone, large text), and what goes onto it
// as an answer lands (2026-12-29). Until then a word was cut from the start as if it had
// been there already: one whose place is out of sight was gone in one frame, and one that
// was struck through never seen to step down.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/edge_fade.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';

import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

void main() {
  /// [name] on a small phone with large text, answered [how]; then [each] frame, from the
  /// one it lands in.
  Future<void> answer(
    WidgetTester tester,
    String name,
    LabAnswer how,
    void Function(int ms) each,
  ) async {
    final kind = kinds.firstWhere((kind) => kind.name == name);
    await openKind(tester, kind, size: const Size(320, 568), scale: 1.6);
    final stage = tester.element(find.byType(RoundFrame));
    final done = LabHand(() => stage).answer(how);
    ExercisePage page() => tester.widget(find.byType(ExercisePage));
    while (!page().answered) {
      await tester.pump(const Duration(milliseconds: 8));
    }
    for (var t = 0; t < 3000; t += 16) {
      each(t);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await done;
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 300);
  }

  /// The paper's window, as tall as it is by now or will be.
  Rect window(WidgetTester tester) =>
      tester.getRect(find.byType(EdgeFade).last);

  testWidgets(
    'a word from the foot is all there as it sets off, and then shows as '
    'far as its place does',
    (tester) async {
      // (Its place is under the window's edge.)
      final word = cardOf('schwimmen');
      final shows = <double>[];
      await answer(tester, 'build', LabAnswer.unsure, (ms) {
        final its = tester.getRect(word), window_ = windowOf(tester, word)!;
        if (ms == 0) {
          expect(its.bottom, lessThan(window(tester).bottom));
          expect(
            window_.bottom,
            greaterThanOrEqualTo(its.bottom + EdgeFade.reach - 0.5),
          );
        }
        shows.add((window_.bottom - its.top) / its.height);
      });
      // (Then the paper goes up for what is said, and all of it is there.)
      expect(
        shows.reduce(math.min),
        inExclusiveRange(0.1, 0.9),
        reason: 'its place is cut',
      );
      // (Until 2026-12-29 all of that was gone from one frame to the next.)
      for (var i = 1; i < shows.length; i++) {
        expect(
          shows[i],
          greaterThan(shows[i - 1] - 0.15),
          reason: '${i * 16} ms',
        );
      }
    },
  );

  testWidgets(
    'one that only makes room on it shows as far as the paper does, all the '
    'time',
    (tester) async {
      await answer(tester, 'build', LabAnswer.wrong, (ms) {
        // (The last ones may still be on their way there.)
        if (ms < 600) return;
        for (final word in ['kann', 'schon', 'gut', 'schwimmen']) {
          expect(
            windowOf(tester, cardOf(word))!.bottom,
            moreOrLessEquals(window(tester).bottom, epsilon: 1),
            reason: '$word, $ms ms',
          );
        }
      });
    },
  );

  testWidgets('the bar that says there is more comes in, and is not there at '
      'once', (tester) async {
    double shows() {
      for (final e in find.byType(CustomPaint).evaluate()) {
        if ((e.widget as CustomPaint).foregroundPainter case ScrollbarPainter(
          :final fadeoutOpacityAnimation,
        )) {
          if (fadeoutOpacityAnimation.value > 0) {
            return fadeoutOpacityAnimation.value;
          }
        }
      }
      return 0;
    }

    var before = 0.0;
    await answer(tester, 'rail', LabAnswer.right, (ms) {
      final now = shows();
      if (ms == 0) expect(now, 0);
      // (It takes 300 ms.)
      expect(now - before, lessThan(0.2), reason: '$ms ms');
      before = now;
    });
    expect(before, 1);
  });

  testWidgets('new answers under it come once it has left their place', (
    tester,
  ) async {
    // ("Laut sagen": they are how it went.)
    final first = cardOf('Noch nicht');
    var stood = 0.0, shown = 0.0;
    final under = <int>[];
    await answer(tester, 'say', LabAnswer.right, (ms) {
      final fade = tester.widget<EdgeFade>(find.byType(EdgeFade).last);
      final its = window(tester);
      final edge = fade.edge(its.height);
      if (ms == 0) stood = edge;
      if (first.evaluate().isEmpty) return;
      final shows = tester
          .widgetList<FadeTransition>(
            find.ancestor(of: first, matching: find.byType(FadeTransition)),
          )
          .fold(1.0, (all, one) => all * one.opacity.value);
      if (shows > shown) shown = shows;
      if (shows > 0.02 && edge > its.height) under.add(ms);
    });
    expect(shown, 1);
    expect(stood, greaterThan(300));
    expect(under, isEmpty);
  });

  testWidgets('a word that was wrong is seen to step down', (tester) async {
    var steps = 0;
    await answer(tester, 'place_word', LabAnswer.wrong, (ms) {
      final word = cardOf('im');
      if (lookOf(tester, 'im') != CardLook.struck) return;
      final its = tester.getRect(word), seen = windowOf(tester, word)!;
      expect(seen.bottom, moreOrLessEquals(window(tester).bottom, epsilon: 1));
      if (its.bottom < seen.bottom) steps++;
    });
    // (For as long as it takes to step down, at least.)
    expect(steps * 16, greaterThan(300));
  });
}
