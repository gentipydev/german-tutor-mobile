import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart' show RuleStage;
import 'package:german_tutor_mobile/lab/lab_rounds.dart' show endLines;
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/place/place_scene.dart';
import 'package:german_tutor_mobile/widgets/grammar/place_play_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase_foot.dart'
    show FootLink;
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/topics/step_swipe.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import '../grammar/own_practice.dart' hide show;
import '../grammar/place_pieces.dart';
import 'fake_topics.dart';
import 'topic_harness.dart';

/// A round of exercises within one step of a topic, its Grammatik, under a
/// finger (2026-12-27): answered, a swipe to the left goes on to the round's
/// next exercise; as long as it asks, and back, the finger has the topic's
/// steps.
void main() {
  /// The exercise that shows.
  TopicStep asked(WidgetTester tester) => tester
      .widgetList<SingleStepView>(find.byType(SingleStepView))
      .where((view) => view.cues.active)
      .last
      .step;

  group('in a topic', () {
    // (Its gaps alone, eight of them: nothing to take in the hand.)
    setUp(
      () => GrammarSet.current = practising({
        'case.accusative': accusativePractice().take(8).toList(),
      }),
    );
    tearDown(() => GrammarSet.current = GrammarSet.none);

    /// Beim Bäcker at its Grammatik, in its first exercise.
    Future<int> open(WidgetTester tester) async {
      final source = FakeTopics()..stations['baecker'] = {...allThree};
      await openCourse(tester, source: source, level: CefrLevel.a1);
      await openUnit(tester, 'baecker');
      await until(tester, find.text(GrammarCardView.practise));
      await tester.tap(find.text(GrammarCardView.practise).hitTestable());
      await tester.pump();
      await frames(tester, 1200);
      return pageOf(tester);
    }

    testWidgets('an exercise that asks keeps no finger: on to Fertig, back to '
        'it as it was, and to the step before', (tester) async {
      final at = await open(tester);
      final first = asked(tester);
      expect(wayOn(), findsNothing);
      await drag(tester);
      expect(find.byType(FinishView).hitTestable(), findsOneWidget);
      await drag(tester, back: true);
      expect(pageOf(tester), at);
      expect(asked(tester), same(first));
      await drag(tester, back: true);
      expect(pageOf(tester), at - 1);
      await drag(tester);
      expect(pageOf(tester), at);
      expect(asked(tester), same(first));
      expect(tester.takeException(), isNull);
    });

    testWidgets('answered, a swipe goes to the round\'s next one, and the '
        'topic\'s page stays; a little way only leans it', (tester) async {
      final at = await open(tester);
      final first = asked(tester);
      await answer(tester, first, wrong: true);
      await until(tester, wayOn());
      // It gives way a little, and stands straight again.
      final task = find.byType(RoundLeaf);
      final stood = tester.getTopLeft(
        find.descendant(of: task, matching: find.byType(SingleStepView)).first,
      );
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      for (var i = 0; i < 4; i++) {
        await finger.moveBy(const Offset(-15, 0));
        await tester.pump(const Duration(milliseconds: 100));
      }
      final leans =
          tester
              .getTopLeft(
                find
                    .descendant(of: task, matching: find.byType(SingleStepView))
                    .first,
              )
              .dx -
          stood.dx;
      expect(leans, inExclusiveRange(-RoundSwipe.give, -5));
      await tester.pump(const Duration(milliseconds: 300));
      await finger.up();
      await tester.pump();
      await frames(tester, 900);
      expect(asked(tester), same(first));
      expect(
        tester.getTopLeft(
          find
              .descendant(of: task, matching: find.byType(SingleStepView))
              .first,
        ),
        stood,
      );

      await drag(tester);
      await frames(tester, 1200);
      expect(pageOf(tester), at);
      expect(asked(tester), isNot(same(first)));
      // The next one asks again: the finger has the topic's steps.
      final second = asked(tester);
      await drag(tester, back: true);
      expect(pageOf(tester), at - 1);
      await drag(tester);
      expect(pageOf(tester), at);
      expect(asked(tester), same(second));
      expect(tester.takeException(), isNull);
    });

    testWidgets('and an answered one lets a finger go back, too', (
      tester,
    ) async {
      final at = await open(tester);
      final first = asked(tester);
      await answer(tester, first, wrong: true);
      await until(tester, wayOn());
      await drag(tester, back: true);
      expect(pageOf(tester), at - 1);
      await drag(tester);
      expect(pageOf(tester), at);
      expect(asked(tester), same(first));
    });

    testWidgets(
      'a card of a deck that is swiped to its column is not the page: '
      'the topic stays where it is',
      (tester) async {
        GrammarSet.current = practising({
          'case.accusative': accusativePractice().skip(8).toList(),
        });
        final at = await open(tester);
        expect(asked(tester), isA<SortStep>());
        for (final back in [false, true]) {
          final word = sortedNow(tester);
          await drag(tester, back: back);
          await frames(tester, 1500);
          expect(pageOf(tester), at);
          expect(sortedNow(tester), isNot(word));
        }
      },
    );

    testWidgets('at its end a swipe goes on to Fertig', (tester) async {
      await open(tester);
      await playRound(tester);
      expect(find.byType(RoundEnd).hitTestable(), findsOneWidget);
      expect(wayOn(), findsOneWidget);
      await drag(tester);
      expect(find.byType(FinishView).hitTestable(), findsOneWidget);
    });

    testWidgets(
      'at its end the sign and "Noch eine Runde" have their own room',
      (tester) async {
        for (final (size, scale) in const [
          (Size(390, 844), 1.0),
          (Size(390, 844), 1.6),
          (Size(320, 568), 1.0),
          (Size(320, 568), 1.6),
        ]) {
          for (final learned in [false, true]) {
            await show(
              tester,
              page(
                SwipesOn(
                  learned: learned,
                  help: true,
                  onSwiped: () {},
                  child: RoundEnd(
                    lines: endLines,
                    missed: const {1},
                    help: true,
                    dots: [
                      for (final _ in endLines)
                        (place: const Rect.fromLTWH(200, 80, 7, 7), full: 1.0),
                    ],
                    shares: (before: 0.4, now: 0.7),
                    says: GrammarCardView.nextTime[RuleStage.build],
                    doneText: 'Weiter',
                    onDone: () {},
                    againText: GrammarCardView.anotherRound,
                    onAgain: () {},
                  ),
                ),
              ),
              size: size,
              textScale: scale,
            );
            await frames(tester, 2000);
            final sign = tester.getRect(find.byType(SwipeSign));
            final link = tester.getRect(find.byType(FootLink));
            final where = '$size $scale $learned: $sign, $link';
            expect(sign.overlaps(link), isFalse, reason: where);
            // It has its whole width there, and is where every page has its way on.
            expect(sign.center.dx, closeTo(size.width / 2, 0.5), reason: where);
            expect(
              link.right,
              lessThanOrEqualTo(size.width - 20),
              reason: where,
            );
            expect(
              find.text(SwipeSign.text),
              learned ? findsNothing : findsOne,
            );
            await tester.pumpWidget(const SizedBox());
          }
        }
      },
    );
  });

  group('the picture to play with', () {
    Future<({List<int> swiped, List<String> log})> open(
      WidgetTester tester, {
      bool topic = true,
    }) async {
      useSound();
      final swiped = <int>[], log = <String>[];
      final card = GrammarCardView(
        card: fixtureStages()[placeRule]!.practising([
          ...accusativePractice(level: 'A2'),
          placeItem('a2_mouse_under_table'),
          placeItem('a2_cat_on_cupboard'),
        ]),
        help: false,
        level: TopicLevel.a2,
        seed: 1,
        learner: FakeGrammarLearner(),
        cues: StepCues.alone(onNext: () => log.add('next')),
        onDone: () => log.add('done'),
      );
      await show(
        tester,
        page(
          topic
              ? SwipesOn(
                  learned: false,
                  help: false,
                  onSwiped: () => swiped.add(1),
                  child: card,
                )
              : card,
        ),
      );
      await until(tester, find.text(GrammarCardView.practise));
      await tester.tap(find.text(GrammarCardView.practise).hitTestable());
      await tester.pump();
      await frames(tester, 1200);
      expect(find.byType(PlacePlayView), findsOneWidget);
      return (swiped: swiped, log: log);
    }

    /// Across the page, from its sentence (not from the picture).
    Future<void> across(WidgetTester tester, {Offset? from}) async {
      final finger = await tester.startGesture(from ?? const Offset(300, 180));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(-20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await tester.pump();
      await frames(tester, 1500);
    }

    testWidgets('a swipe over the page begins the round', (tester) async {
      final run = await open(tester);
      await across(tester);
      expect(find.byType(PlacePlayView), findsNothing);
      expect(find.byType(SingleStepView), findsWidgets);
      expect(run.swiped, hasLength(1));
      expect(run.log, isEmpty);
    });

    testWidgets(
      'one on the picture carries what is in it, and the page stays',
      (tester) async {
        final run = await open(tester);
        final picture = tester.getRect(
          find.byKey(const ValueKey('place-play')),
        );
        await across(
          tester,
          from: Offset(
            picture.left +
                PlaceScene.start * picture.width / PlaceScene.box.width,
            picture.center.dy,
          ),
        );
        expect(find.byType(PlacePlayView), findsOneWidget);
        expect(run.swiped, isEmpty);
      },
    );

    testWidgets('outside of a topic (the Grammatik page) a swipe does nothing: '
        'there it has its "Weiter"', (tester) async {
      final run = await open(tester, topic: false);
      await across(tester);
      expect(find.byType(PlacePlayView), findsOneWidget);
      expect(run.log, isEmpty);
      expect(find.byType(SwipeSign), findsNothing);
      expect(find.text('Weiter').hitTestable(), findsOneWidget);
    });
  });
}
