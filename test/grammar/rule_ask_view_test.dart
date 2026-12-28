// The one page for every way to ask (2026-12-23): `RuleAskView` draws what a
// `RuleAsk` says, on a rule's card and in the review alike; and a round with
// the new ways is played from its first exercise to its end.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_memory.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/grammar/deciding_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/loose_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_parts_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart' hide marks;
import '../course/fake_sound.dart';
import '../review/review_engine_test.dart' show now, order;
import '../topics/topic_harness.dart';
import 'ask_ways_test.dart' show way;
import 'fake_grammar.dart';
import 'own_practice.dart' hide show;
import 'ways_practice.dart';

Future<List<Recall>> open(
  WidgetTester tester,
  RuleAsk ask, {
  String? rule,
  List<String>? log,
}) async {
  useSound();
  final recalls = <Recall>[];
  await show(
    tester,
    page(
      RuleAskView(
        ask: ask,
        rule: rule,
        help: true,
        seed: 3,
        cues: StepCues.alone(onNext: () => log?.add('next')),
        onRecall: recalls.add,
      ),
    ),
  );
  await frames(tester, 1300);
  return recalls;
}

void main() {
  group('each way has its page, and answers with how it went', () {
    testWidgets('as usual: the exercise\'s own page; a pick is known or '
        'not', (tester) async {
      final it = endingPractice()[1];
      for (final wrong in [false, true]) {
        final ask = RuleAsk.of(it, RuleStage.choose, rule: endingRule)!;
        final recalls = await open(tester, ask, rule: endingRule);
        expect(find.byType(SingleStepView), findsOneWidget);
        await answer(tester, ask.step!, wrong: wrong);
        expect(recalls, [wrong ? Recall.notYet : Recall.knew]);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    });

    testWidgets('Warum?: a line to the word that decides', (tester) async {
      final it = endingPractice()[1];
      for (final wrong in [false, true]) {
        final ask = RuleAsk.so(it, AskWay.why, rule: endingRule)!;
        final recalls = await open(tester, ask, rule: endingRule);
        expect(find.byType(DecidingWordView), findsOneWidget);
        expect(find.byType(SingleStepView), findsNothing);
        await answerSo(tester, ask, wrong: wrong);
        expect(recalls, [wrong ? Recall.notYet : Recall.knew]);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    });

    testWidgets('Satzbahn: a word put in its place; where people say it so '
        'as well it is nearly right', (tester) async {
      final ask = RuleAsk.so(
        perfektPractice().first,
        AskWay.rail,
        rule: perfektRule,
      )!;
      final loose = ask.loose!;
      expect(loose.word, 'gefahren');
      final nearly = loose.places.indexWhere((p) => p.counts == Recall.nearly);
      expect(nearly, greaterThanOrEqualTo(0));
      expect(loose.places[nearly].sentence, 'Wir sind gefahren mit dem Zug.');
      for (final (place, how) in [
        (loose.at, Recall.knew),
        (loose.from + nearly, Recall.nearly),
      ]) {
        final recalls = await open(tester, ask, rule: perfektRule);
        expect(find.byType(LooseWordView), findsOneWidget);
        await until(tester, find.byKey(const ValueKey('loose')));
        await tester.tap(find.byKey(const ValueKey('loose')));
        await frames(tester, 900);
        await tester.tap(find.byKey(ValueKey('dock-$place')));
        await frames(tester, 2400);
        expect(recalls, [how]);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    });

    testWidgets('Wortbau: a word built out of its parts', (tester) async {
      final it = endingPractice()[1];
      for (final wrong in [false, true]) {
        final ask = RuleAsk.so(it, AskWay.parts, rule: endingRule)!;
        final recalls = await open(tester, ask, rule: endingRule);
        expect(find.byType(WordPartsView), findsOneWidget);
        await answerSo(tester, ask, wrong: wrong);
        expect(recalls, [wrong ? Recall.notYet : Recall.knew]);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    });

    testWidgets('written and said: their own pages', (tester) async {
      final it = endingPractice()[1];
      await open(
        tester,
        RuleAsk.of(it, RuleStage.write, rule: endingRule)!,
        rule: endingRule,
      );
      expect(find.byType(WriteTaskView), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        RuleAsk.of(it, RuleStage.say, rule: endingRule)!,
        rule: endingRule,
      );
      expect(find.byType(SayTaskView), findsOneWidget);
    });

    testWidgets('a sentence of the learner\'s own whose word stood in the '
        'wrong place: that word on the rail, without a rule\'s sign', (
      tester,
    ) async {
      final own = MistakeCard(
        patternKey: finalRule,
        label: 'Verb am Ende',
        said: 'Weil ich bin erkältet, gehe ich nicht raus.',
        correct: 'Weil ich erkältet bin, gehe ich nicht raus.',
        varied: true,
      );
      final ask = own.stepFor(ReviewKind.build, 1) as RuleAsk;
      final recalls = await open(tester, ask, rule: finalRule);
      expect(find.byType(LooseWordView), findsOneWidget);
      await answerSo(tester, ask);
      expect(recalls, [Recall.knew]);
    });
  });

  group('a round on a rule\'s card', () {
    Future<(FakeGrammarLearner, List<String>)> begin(
      WidgetTester tester,
      List<PracticeItem> pool,
      String rule,
      RuleStage stage, {
      Size size = const Size(390, 844),
      double textScale = 1,
    }) async {
      useSound(sound: FakeUnitSound(canSay: true));
      final who = FakeGrammarLearner()
        ..practice[rule] = RulePractice(stage: stage);
      final log = <String>[];
      await show(
        tester,
        page(
          GrammarCardView(
            card: fixtureStages()[rule]!.practising(pool),
            help: true,
            level: pool.first.level,
            seed: 1,
            learner: who,
            cues: StepCues.alone(onNext: () => log.add('next')),
            onDone: () => log.add('done'),
          ),
        ),
        size: size,
        textScale: textScale,
      );
      await until(tester, find.text(GrammarCardView.practise));
      await tester.tap(find.text(GrammarCardView.practise).hitTestable());
      await tester.pump();
      return (who, log);
    }

    String said(Object asked) => switch (asked) {
      final RuleAsk ask => way(ask),
      BuildStep() => 'build',
      TopicStep() => 'choose',
      _ => 'task',
    };

    testWidgets('built: a pick, a Warum?, a Wortbau, a sentence to build, a '
        'Wortbau, a sentence to build; every answer is kept, and only what '
        'was known counts', (tester) async {
      final (who, log) = await begin(
        tester,
        endingPractice(),
        endingRule,
        RuleStage.build,
      );
      final asked = await playAsks(tester, wrong: {1, 2});
      expect(asked.map(said), [
        'choose', 'why', 'parts', 'build', 'parts', 'build', //
      ]);
      await frames(tester, 1500);
      expect(find.byType(RoundEnd), findsOneWidget);
      expect(log, ['done']);
      expect(who.answers, hasLength(6));
      expect(
        [for (final (_, right) in who.answers) right],
        [
          true, false, false, true, true, true, //
        ],
      );
      expect(who.marksOf(endingRule).missed, hasLength(2));
      // Two of six missed: nearly, so it stays at this stage.
      expect(who.outcomes, [Recall.nearly]);
      expect(who.practiceOf(endingRule).stage, RuleStage.build);
      // What comes back is said in the end, twice; and how it is asked then.
      expect(find.text(RoundEnd.again), findsNWidgets(2));
      expect(
        find.text(GrammarCardView.nextTime[RuleStage.build]!.$1),
        findsOneWidget,
      );
    });

    testWidgets('all of it known: the rule moves on, and next time it is '
        'written', (tester) async {
      final (who, _) = await begin(
        tester,
        endingPractice(),
        endingRule,
        RuleStage.build,
      );
      final asked = await playAsks(tester);
      expect(asked, hasLength(6));
      await frames(tester, 1500);
      expect(who.outcomes, [Recall.knew]);
      expect(who.practiceOf(endingRule).stage, RuleStage.write);
      expect(
        find.text(GrammarCardView.nextTime[RuleStage.write]!.$1),
        findsOneWidget,
      );
    });

    testWidgets('a Satzbahn that is nearly right counts as missed in a '
        'round, as a sentence written nearly right does', (tester) async {
      final (who, _) = await begin(
        tester,
        perfektPractice(),
        perfektRule,
        RuleStage.build,
      );
      await frames(tester, 1200);
      var nearly = 0;
      for (var i = 0; i < 6; i++) {
        final view = tester
            .widgetList<RuleAskView>(find.byType(RuleAskView))
            .firstWhere((v) => v.cues.active);
        final ask = view.ask;
        final place = ask.loose?.places.indexWhere(
          (p) => p.counts == Recall.nearly,
        );
        if (place != null && place >= 0 && nearly == 0) {
          nearly++;
          final tile = find.descendant(
            of: find.byWidget(view),
            matching: find.byKey(const ValueKey('loose')),
          );
          await until(tester, tile);
          await tester.tap(tile);
          await frames(tester, 900);
          await tester.tap(
            find.descendant(
              of: find.byWidget(view),
              matching: find.byKey(ValueKey('dock-${ask.loose!.from + place}')),
            ),
          );
          await frames(tester, 2400);
        } else if (ask.way == AskWay.usual) {
          await answer(tester, ask.step!);
        } else {
          await answerSo(tester, ask);
        }
        await until(tester, find.text('Weiter'));
        await tester.tap(weiter());
        await tester.pump();
        await frames(tester, 1300);
      }
      expect(nearly, 1);
      expect(who.answers, hasLength(6));
      expect(who.answers.where((a) => !a.$2), hasLength(1));
      expect(who.marksOf(perfektRule).missed, hasLength(1));
    });

    for (final (size, scale) in const [
      (Size(320, 568), 1.6),
      (Size(375, 667), 1.0),
    ]) {
      testWidgets('a round at every stage fits ${size.width.round()} × '
          '${size.height.round()} at $scale, with the new ways in it', (
        tester,
      ) async {
        for (final (pool, rule) in [
          (endingPractice(), endingRule),
          (finalPractice(), finalRule),
        ]) {
          for (final stage in RuleStage.values) {
            final (who, log) = await begin(
              tester,
              pool,
              rule,
              stage,
              size: size,
              textScale: scale,
            );
            final asked = await playAsks(tester, wrong: {1});
            final why = '$rule ${stage.name}';
            expect(tester.takeException(), isNull, reason: why);
            expect(asked, hasLength(6), reason: why);
            expect(log, ['done'], reason: why);
            expect(who.answers, hasLength(6), reason: why);
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 300);
          }
        }
      });
    }
  });

  group('in the review', () {
    testWidgets('a rule that is due is asked as a Warum?, and its answer '
        'is kept for the rule', (tester) async {
      useSound();
      final cards = practising({endingRule: endingPractice()});
      final card = RuleCard(card: cards[endingRule]!, level: TopicLevel.a1);
      final memory = const RuleMemory().recalled(
        Recall.knew,
        at: now.subtract(const Duration(days: 5)),
        today: '2026-12-12',
      );
      final plan = ReviewPlan.of(
        items: [card],
        cards: {card.key: KeptCard(memory.into(null), now)},
        order: order(),
        now: now,
      );
      expect(plan.turns, hasLength(1));
      final who = FakeGrammarLearner();
      await show(
        tester,
        ReviewScreen(
          plan: plan,
          cards: {card.key: KeptCard(memory.into(null), now)},
          help: true,
          grammar: cards,
          learner: who,
          level: CefrLevel.a1,
          clock: () => now,
          onAnswered: (_, _) {},
          onClose: () {},
        ),
      );
      await frames(tester, 1500);
      // (The first card of a session: an odd seed.)
      final view = tester.widget<RuleAskView>(find.byType(RuleAskView));
      expect(view.ask.way, AskWay.why);
      expect(find.byType(DecidingWordView), findsOneWidget);
      await answerSo(tester, view.ask);
      expect(who.recalls, [(endingRule, view.ask.item.mark, Recall.knew)]);
      expect(tester.takeException(), isNull);
    });
  });
}
