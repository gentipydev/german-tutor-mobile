// The learner's own sentences in the review (2026-12-21): not the same
// two-way choice each time, but built, written and said, as far as what was
// different between theirs and the right one allows it.
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/own_sentence.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../course/course_harness.dart';
import '../grammar/fake_grammar.dart';
import '../topics/topic_harness.dart';
import 'review_engine_test.dart' show now, order, pattern;

void main() {
  tearDown(() => UnitClips.current = UnitClips.none);

  /// "Ich ___ ___ ___. gehe/morgen/ins + x" and "word: … (cue) → answer".
  (String?, String?) ways(String rule, String said, String correct) {
    final own = OwnSentence(rule: rule, said: said, correct: correct);
    final build = own.build, task = own.task;
    return (
      build == null
          ? null
          : [
              build.sentence,
              build.tiles.join('/'),
              for (final o in build.others) '+ $o',
            ].join(' '),
      task == null
          ? null
          : '${task.kind.name}: ${task.shown}'
                '${task.cue == null ? '' : ' (${task.cue})'} → ${task.answer}',
    );
  }

  group('what can be asked', () {
    test('a word in another form: its place, and its plain form', () {
      expect(
        ways(
          'case.accusative',
          'Ich habe ein Bruder.',
          'Ich habe einen Bruder.',
        ),
        (
          'Ich ___ ___ ___. habe/einen/Bruder + ein',
          'word: Ich habe ___ Bruder. (ein) → einen',
        ),
      );
      expect(
        ways('conjugation.ending', 'Er gehe ins Kino', 'Er geht ins Kino'),
        (
          'Er ___ ___ ___ geht/ins/Kino + gehe',
          'word: Er ___ ins Kino (gehen) → geht',
        ),
      );
    });

    test('the wrong article of a noun: "ein" is asked for, not der, die, '
        'das', () {
      for (final (said, correct, asked) in const [
        (
          'Das ist eine Tisch.',
          'Das ist ein Tisch.',
          'word: Das ist ___ Tisch. (ein) → ein',
        ),
        (
          'Das ist mein Schwester.',
          'Das ist meine Schwester.',
          'word: Das ist ___ Schwester. (mein) → meine',
        ),
        (
          'Der Haus ist groß.',
          'Das Haus ist groß.',
          'word: ___ Haus ist groß. (der, die, das) → Das',
        ),
      ]) {
        expect(ways('gender.noun', said, correct).$2, asked);
      }
    });

    test('a verb that isn\'t one gives no plain form', () {
      expect(
        ways(
          'conjugation.stem_change',
          'Er gibe mir das Buch.',
          'Er gibt mir das Buch.',
        ).$2,
        'word: Er ___ mir das Buch. (geben) → gibt',
      );
    });

    test('no plain form that is certain: the whole sentence is mended', () {
      expect(
        ways(
          'case.dative_preposition',
          'Ich fahre für dem Bus.',
          'Ich fahre mit dem Bus.',
        ),
        (
          'Ich ___ ___ ___ ___. fahre/mit/dem/Bus + für',
          'fix: Ich fahre für dem Bus. → Ich fahre mit dem Bus.',
        ),
      );
    });

    test('words in another order, one missing, one too many', () {
      expect(
        ways(
          'word_order.verb_second',
          'Morgen ich gehe ins Kino.',
          'Morgen gehe ich ins Kino.',
        ),
        (
          'Morgen ___ ___ ___ Kino. gehe/ich/ins',
          'fix: Morgen ich gehe ins Kino. → Morgen gehe ich ins Kino.',
        ),
      );
      expect(
        ways(
          'article.missing_or_extra',
          'Ich habe Auto gekauft',
          'Ich habe ein Auto gekauft',
        ).$1,
        'Ich habe ___ ___ ___ ein/Auto/gekauft',
      );
      expect(
        ways(
          'article.missing_or_extra',
          'Ich bin ein Lehrer in Rom',
          'Ich bin Lehrer in Rom',
        ).$1,
        'Ich bin ___ ___ ___ Lehrer/in/Rom + ein',
      );
    });

    test('a few words by themselves: only which is right', () {
      expect(ways('case.accusative', 'ein', 'einen'), (null, null));
      expect(ways('case.accusative', 'ein Hund', 'einen Hund'), (null, null));
    });
  });

  group('the card', () {
    MistakeCard card({bool varied = true, String? said, String? correct}) =>
        reviewItems(
              units: const [],
              varied: varied,
              patterns: [
                pattern('case.accusative', 'Akkusativ', [
                  (
                    said ?? 'Ich habe ein Bruder.',
                    correct ?? 'Ich habe einen Bruder.',
                  ),
                ]),
              ],
            ).single
            as MistakeCard;

    test('is asked another way each time, and is the same card', () {
      final own = card();
      expect(
        [for (var reps = 0; reps < 5; reps++) own.kindAt(reps)],
        [
          ReviewKind.choose,
          ReviewKind.build,
          ReviewKind.write,
          ReviewKind.say,
          ReviewKind.choose,
        ],
      );
      expect(own.key, card(varied: false).key);
      // Too long to write on a phone, it is said.
      expect(
        card(
          said:
              'Ich habe gestern im Supermarkt an der Ecke ein Freund getroffen',
          correct:
              'Ich habe gestern im Supermarkt an der Ecke meinen Freund wieder '
              'getroffen',
        ).kinds,
        isNot(contains(ReviewKind.write)),
      );
    });

    test('above A2 it is the choice it always was', () {
      expect(card(varied: false).kinds, [ReviewKind.choose]);
    });

    testWidgets('each way on the review\'s page; its schedule goes on, and the '
        'answer counts for the rule', (tester) async {
      final own = card();
      for (final (reps, view) in [
        (0, SingleStepView),
        (1, SingleStepView),
        (2, WriteTaskView),
        (3, SayTaskView),
      ]) {
        final scheduler = ReviewScheduler();
        ReviewState? state;
        for (var i = 0; i < reps; i++) {
          state = scheduler.review(
            own.key,
            state,
            Recall.notYet,
            now.subtract(Duration(days: 20 - i)),
          );
        }
        final cards = {
          if (state != null) own.key: KeptCard(state.toJson(), now),
        };
        final kept = <String, Map<String, dynamic>>{};
        final learner = FakeGrammarLearner();
        await show(
          tester,
          ReviewScreen(
            plan: ReviewPlan.of(
              items: [own],
              cards: cards,
              order: order(),
              now: now,
            ),
            cards: cards,
            help: true,
            learner: learner,
            level: CefrLevel.a1,
            clock: () => now,
            onAnswered: (key, state) => kept[key] = state,
            onClose: () {},
          ),
        );
        await frames(tester, 1500);
        expect(find.byType(view), findsOneWidget, reason: '$reps');
        switch (own.stepFor(own.kindAt(reps), 1)) {
          case final TopicStep step:
            await answer(tester, step);
          case RuleAsk(:final RuleTask task):
            await answerTask(tester, task);
          default:
            fail('nothing to answer');
        }
        await frames(tester, 1000);
        expect(kept.keys, [own.key]);
        expect(kept[own.key]!['n'], reps + 1);
        expect(learner.rules, [('case.accusative', true)]);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 4000);
      }
    });

    testWidgets('a wrong one says why, whichever way it is asked', (
      tester,
    ) async {
      final own = card();
      await show(
        tester,
        ReviewScreen(
          plan: ReviewPlan.of(
            items: [own],
            cards: const {},
            order: order(),
            now: now,
          ),
          cards: const {},
          help: true,
          learner: FakeGrammarLearner(),
          level: CefrLevel.a1,
          clock: () => now,
          onAnswered: (_, _) {},
          onClose: () {},
        ),
      );
      await frames(tester, 1500);
      await answer(
        tester,
        own.stepFor(ReviewKind.choose, 1) as ChoiceStep,
        wrong: true,
      );
      await frames(tester, 1500);
      expect(find.text('„ein Bruder“ ist Nominativ.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });
  });
}
