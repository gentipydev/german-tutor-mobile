// A rule in the review (2026-12-21): once its grammar card was practised it
// comes back days later like every card, by the same schedule, each time with
// another of its exercises; sooner when it goes wrong elsewhere.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_memory.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';

import '../course/course_harness.dart';
import '../course/fake_course_state.dart';
import '../grammar/fake_grammar.dart';
import '../grammar/own_practice.dart' hide show;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'review_engine_test.dart' show now, order;

const rule = 'case.accusative';
final cards = practising({rule: accusativePractice()});

extension on RuleMemory {
  RuleMemory at(DateTime at, Recall recall) =>
      this.recalled(recall, at: at, today: PracticeDay.nameOf(at));
}

RuleMemory recalled(Recall recall, {int daysAgo = 0}) =>
    const RuleMemory().at(now.subtract(Duration(days: daysAgo)), recall);

RuleCard card({PracticeMarks marks = PracticeMarks.none, DateTime? slipped}) =>
    RuleCard(
      card: cards[rule]!,
      level: TopicLevel.a1,
      marks: marks,
      slipped: slipped,
    );

ReviewPlan planOf(RuleCard card, RuleMemory memory) => ReviewPlan.of(
  items: [card],
  cards: {card.key: KeptCard(memory.into(null), now)},
  order: order(),
  now: now,
);

void main() {
  tearDown(() => GrammarSet.current = GrammarSet.none);

  group('what is kept of a rule', () {
    test('a round puts it into the review: known, days later; not known, '
        'tomorrow; and its practice stays beside', () {
      final knew = recalled(Recall.knew);
      expect(
        knew.schedule!.due.difference(now.toUtc()).inDays,
        inInclusiveRange(2, 4),
      );
      final not = recalled(Recall.notYet);
      expect(not.schedule!.due.difference(now.toUtc()).inHours, 24);
      final both = knew
          .answered(right: true, at: now, today: '2026-12-17')
          .into(const {'later': 1});
      expect(both.keys, containsAll(['later', 'p', 'due', 's', 'n']));
      final back = RuleMemory.fromState(both);
      expect(back.practice.right, 1);
      expect(back.schedule!.toJson(), knew.schedule!.toJson());
    });

    test('each time it is known it stays away longer', () {
      var memory = const RuleMemory();
      var at = now;
      final gaps = <int>[];
      for (var i = 0; i < 4; i++) {
        memory = memory.at(at, Recall.knew);
        gaps.add(memory.schedule!.due.difference(at.toUtc()).inDays);
        at = memory.schedule!.due;
      }
      expect(gaps, orderedEquals([...gaps]..sort()));
      expect(gaps.last, greaterThan(gaps.first * 5));
    });

    test('a wrong answer elsewhere brings it back by tomorrow; a right one '
        'leaves it where it is', () {
      final far = recalled(Recall.knew, daysAgo: 1).at(now, Recall.knew);
      expect(
        ReviewScheduler.isDue(far.schedule!, now.add(const Duration(days: 1))),
        isFalse,
      );
      RuleMemory after(RuleMemory m, bool right) =>
          m.answered(right: right, at: now, today: '2026-12-17');
      expect(after(far, true).schedule!.due, far.schedule!.due);
      final soon = after(far, false).schedule!;
      expect(ReviewScheduler.isDue(soon, now), isFalse);
      expect(
        ReviewScheduler.isDue(soon, now.add(const Duration(days: 1))),
        isTrue,
      );
      // What it knows of the learner's memory stays.
      expect(soon.card.stability, far.schedule!.card.stability);
      expect(soon.reps, far.schedule!.reps);
      // One that is due already isn't put off, and one that was never
      // practised has nothing to recall.
      final due = recalled(Recall.notYet, daysAgo: 3);
      expect(after(due, false).schedule!.due, due.schedule!.due);
      expect(after(const RuleMemory(), false).schedule, isNull);
    });
  });

  group('its card', () {
    test('asks another exercise each time, no tables', () {
      final all = {for (final i in accusativePractice()) i.mark: i};
      var marks = PracticeMarks.none;
      final asked = <String>[];
      for (var day = 0; day < 8; day++) {
        final item = card(marks: marks)
            .askedWith(ReviewKind.choose, day * 53)
            .item;
        expect(item.table, isFalse);
        asked.add(item.mark);
        marks = marks.answered(item.mark, right: true);
      }
      // Eight gaps, eight reviews: each once; then the first again.
      expect(asked.toSet(), hasLength(8));
      expect(
        card(marks: marks).askedWith(ReviewKind.choose, 5).item.mark,
        asked.first,
      );
      expect(all[asked.first]!.kind, 'gap');
    });

    test('asks the same again as the page is built again, another one when '
        'the card comes a second time', () {
      final once = card();
      final first = once.askedWith(ReviewKind.choose, 1).item;
      expect(once.askedWith(ReviewKind.choose, 1).item, same(first));
      for (var seed = 2; seed < 8; seed++) {
        expect(
          once.askedWith(ReviewKind.choose, seed).item,
          isNot(same(first)),
        );
      }
    });

    test('what was missed waits for the next round', () {
      final marks = [for (final i in accusativePractice()) i.mark]
          .fold(PracticeMarks.none, (m, mark) => m.answered(mark, right: true));
      final missed = marks.answered(marks.right.first, right: false);
      expect(
        card(marks: missed).askedWith(ReviewKind.choose, 3).item.mark,
        isNot(missed.missed.single),
      );
    });
  });

  group('in today\'s session', () {
    test('it comes when it is due', () {
      expect(planOf(card(), recalled(Recall.knew)).isEmpty, isTrue);
      final due = planOf(card(), recalled(Recall.knew, daysAgo: 5));
      expect((due.due, due.fresh), (1, 0));
      expect(due.turns.single.item.key, 'rule:$rule');
    });

    test('a round done today takes nothing from today\'s new cards', () {
      final words = [
        for (var i = 0; i < 8; i++)
          NotebookWordCard(
            NotebookReviewWord(id: i, lemma: 'w$i', pos: 'verb', gloss: 'x'),
          ),
      ];
      final plan = ReviewPlan.of(
        items: [card(), ...words],
        cards: {card().key: KeptCard(recalled(Recall.knew).into(null), now)},
        order: order(),
        now: now,
      );
      expect((plan.due, plan.fresh), (0, order().newPerSession));
    });

    test('it comes at once when it slipped in a conversation since', () {
      final memory = recalled(Recall.knew, daysAgo: 1);
      final before = now.subtract(const Duration(days: 2));
      final after = now.subtract(const Duration(hours: 3));
      expect(planOf(card(slipped: before), memory).isEmpty, isTrue);
      expect(planOf(card(slipped: after), memory).due, 1);
      // Reviewed since: its schedule goes on.
      final again = memory.at(now, Recall.knew);
      expect(planOf(card(slipped: after), again).isEmpty, isTrue);
    });
  });

  group('for a learner', () {
    Future<CourseDesk> desk(
      CefrLevel level, {
      Map<String, Map<String, dynamic>> kept = const {},
      List<PracticePattern> patterns = const [],
    }) async {
      GrammarSet.current = practising({
        rule: accusativePractice(),
        'conjugation.ending': accusativePractice(),
        'gender.noun': accusativePractice(),
      });
      final store = TopicStore(FakeTopics(), ownerId: 'mia')..setCourse(true);
      addTearDown(store.dispose);
      await store.load();
      return CourseDesk(
        topics: store,
        state: FakeCourseState(
          cards: {
            for (final MapEntry(:key, :value) in kept.entries)
              key: KeptCard(value, now),
          },
          patterns: patterns,
        ),
        learner: const CourseLearner(),
        level: level,
        now: now,
      );
    }

    List<String> rules(CourseDesk desk) => [
      for (final turn in desk.review.turns)
        if (turn.item is RuleCard) turn.item.key,
    ];

    test(
      'the rules they practised come back at A0 to A2, never above',
      () async {
        final kept = {
          'rule:$rule': recalled(Recall.knew, daysAgo: 5).into(null),
        };
        for (final level in CefrLevel.values) {
          expect(
            rules(await desk(level, kept: kept)),
            level.index <= CefrLevel.a2.index ? ['rule:$rule'] : isEmpty,
            reason: '$level',
          );
        }
      },
    );

    test('answers in a unit alone don\'t bring a rule nobody has explained '
        'yet', () async {
      final unit = const RuleMemory().answered(
        right: false,
        at: now,
        today: '2026-12-17',
      );
      expect(
        rules(await desk(CefrLevel.a1, kept: {'rule:$rule': unit.into(null)})),
        isEmpty,
      );
    });

    test(
      'what was practised before rules came back joins, two a day',
      () async {
        final kept = <String, Map<String, dynamic>>{
          for (final key in [rule, 'conjugation.ending', 'gender.noun'])
            'g:$key': {'n': 1},
        };
        expect(rules(await desk(CefrLevel.a1, kept: kept)), hasLength(2));
        // One of them recalled: one more today, and none after the second.
        kept['rule:$rule'] = recalled(Recall.knew, daysAgo: 0).into(null);
        expect(rules(await desk(CefrLevel.a1, kept: kept)), hasLength(1));
        kept['rule:gender.noun'] = recalled(
          Recall.nearly,
          daysAgo: 0,
        ).into(null);
        expect(rules(await desk(CefrLevel.a1, kept: kept)), isEmpty);
        // Those of another day don't count.
        kept['rule:gender.noun'] = recalled(Recall.knew, daysAgo: 2).into(null);
        expect(rules(await desk(CefrLevel.a1, kept: kept)), hasLength(1));
      },
    );

    test('their own sentences are asked in several ways at A0 to A2, above it '
        'as they were', () async {
      final own = [
        PracticePattern(
          key: rule,
          labelDe: 'Akkusativ',
          lastSeenAt: now,
          examples: const [
            PracticeExample(
              said: 'Ich habe ein Bruder.',
              correct: 'Ich habe einen Bruder.',
            ),
          ],
        ),
      ];
      for (final (level, ways) in [
        (CefrLevel.a0, 4),
        (CefrLevel.a2, 4),
        (CefrLevel.b1, 1),
      ]) {
        final its = await desk(level, patterns: own);
        final card = its.review.turns
            .map((t) => t.item)
            .whereType<MistakeCard>();
        expect(card.single.kinds, hasLength(ways), reason: '$level');
      }
    });

    test('a slip in a conversation brings it back', () async {
      final memory = recalled(Recall.knew, daysAgo: 1).into(null);
      PracticePattern slip(PatternStatus status) => PracticePattern(
        key: rule,
        labelDe: 'Akkusativ',
        status: status,
        lastSeenAt: now.subtract(const Duration(hours: 2)),
      );
      for (final (status, back) in [
        (PatternStatus.active, true),
        (PatternStatus.improving, false),
      ]) {
        final its = await desk(
          CefrLevel.a1,
          kept: {'rule:$rule': memory},
          patterns: [slip(status)],
        );
        expect(rules(its), back ? ['rule:$rule'] : isEmpty, reason: '$status');
      }
    });
  });

  testWidgets('on the review\'s page: the rule\'s name over its exercise; the '
      'answer goes to the rule, and one missed comes again with another '
      'sentence', (tester) async {
    final learner = FakeGrammarLearner();
    final kept = <String>[];
    final its = card();
    await show(
      tester,
      ReviewScreen(
        plan: planOf(its, recalled(Recall.knew, daysAgo: 5)),
        cards: const {},
        help: true,
        grammar: cards,
        learner: learner,
        level: CefrLevel.a1,
        seed: 1,
        clock: () => now,
        onAnswered: (key, _) => kept.add(key),
        onClose: () {},
      ),
    );
    await frames(tester, 1500);
    expect(find.text(cards[rule]!.titleDe), findsOneWidget);
    final first = its.askedWith(ReviewKind.choose, 1).item;
    await answer(tester, first.step!, wrong: true);
    await frames(tester, 1500);
    expect(learner.recalls, [(rule, first.mark, Recall.notYet)]);
    expect(kept, isEmpty, reason: 'the rule keeps its own card');
    await tester.tap(find.text('Weiter').hitTestable());
    await frames(tester, 1500);
    final second = its.askedWith(ReviewKind.choose, 1 + 53).item;
    expect(second, isNot(same(first)));
    await answer(tester, second.step!);
    await frames(tester, 4500);
    expect(learner.recalls, hasLength(1));
    expect(find.text(ReviewScreen.finished), findsOneWidget);
  });
}
