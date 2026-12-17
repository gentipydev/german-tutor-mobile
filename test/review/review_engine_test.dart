// Wiederholen's engine (the course, phase 4): cards from each source, how
// each is asked, what today's session holds, and the schedules (FSRS) over
// simulated weeks, beside a simple box system.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../topics/fake_topics.dart';

final now = DateTime(2026, 12, 17, 18);

ReviewUnit unit(String id, Set<Station> done) {
  final detail = TopicDetail.fromJson(detailJson(id));
  return (topic: detail.topic.withReported(done), detail: detail);
}

const dialogueToo = {Station.words, Station.dialogue};
const all = {Station.words, Station.dialogue, Station.exercises};

PracticePattern pattern(
  String key,
  String label,
  List<(String, String)> examples,
) => PracticePattern(
  key: key,
  labelDe: label,
  lastSeenAt: now,
  examples: [
    for (final (said, correct) in examples)
      PracticeExample(said: said, correct: correct),
  ],
);

PersonalOrder order([CourseLearner learner = const CourseLearner()]) =>
    PersonalOrder(learner, now: now);

KeptCard kept(ReviewState s) => KeptCard(s.toJson(), now);

void main() {
  setUp(() => UnitClips.current = FakeUnitClips());
  tearDown(() => UnitClips.current = UnitClips.none);

  group('the cards', () {
    test('a unit\'s words come with its Wörter, its lines with its Dialog', () {
      expect(reviewItems(units: [unit('baecker', {})]), isEmpty);
      final words = reviewItems(
        units: [
          unit('baecker', {Station.words}),
        ],
      );
      expect(words, everyElement(isA<UnitWordCard>()));
      expect(words, hasLength(8));
      final all = reviewItems(units: [unit('baecker', dialogueToo)]);
      final lines = all.whereType<UnitLineCard>().toList();
      // Only what the learner says themselves.
      final own = unit(
        'baecker',
        {},
      ).detail.dialogue!.lines.where((l) => !l.partner);
      expect(lines.map((l) => l.line.id), own.map((l) => l.id));
      expect(all.map((i) => i.key).toSet(), hasLength(all.length));
    });

    test('the notebook\'s words, but none a unit already brings', () {
      final items = reviewItems(
        units: [
          unit('baecker', {Station.words}),
        ],
        words: const [
          NotebookReviewWord(
            id: 7,
            lemma: 'Termin',
            pos: 'noun',
            article: 'der',
            gloss: 'appointment',
          ),
          NotebookReviewWord(id: 8, lemma: 'Brot', pos: 'noun', gloss: 'bread'),
          NotebookReviewWord(id: 9, lemma: 'doch', pos: 'other'), // no meaning
        ],
      );
      final mine = items.whereType<NotebookWordCard>().toList();
      expect(mine.map((i) => i.key), ['nb:7']);
      expect(mine.single.kinds, [ReviewKind.recall, ReviewKind.article]);
      final front = mine.single.stepFor(ReviewKind.recall, 1) as RecallPrompt;
      expect((front.german, front.english), ('der Termin', 'appointment'));
    });

    test('their own patterns ask which is right, and never say whose', () {
      final items = reviewItems(
        units: const [],
        patterns: [
          pattern('case.accusative', 'Akkusativ', [
            ('Ich habe ein Bruder', 'Ich habe einen Bruder'),
            ('Ich sehe der Mann', 'Ich sehe den Mann'),
            ('Ich habe ein Hund', 'Ich habe einen Hund'), // a third: not yet
          ]),
          pattern('gender.noun', 'der, die oder das?', [('das', 'das')]),
        ],
      );
      expect(items, hasLength(2));
      final step = items.first.stepFor(ReviewKind.choose, 1) as ChoiceStep;
      expect(step.prompt, 'Was ist richtig?');
      expect(step.options, ['Ich habe einen Bruder', 'Ich habe ein Bruder']);
      expect(items.first.pattern, 'case.accusative');
      expect(items.first.key, matches(RegExp(r'^fix:case\.accusative/\w{8}$')));
    });

    test('every card of every unit can be asked in each of its ways', () {
      for (final level in ['A0', 'A1', 'A2']) {
        for (final id in unitsOf(level)) {
          final u = unit(id, all);
          for (final item in reviewItems(units: [u])) {
            expect(item.key, matches(RegExp(r'^[a-z]{1,8}:\S{1,200}$')));
            expect(item.kinds, isNotEmpty, reason: item.key);
            for (final kind in item.kinds) {
              final step = item.stepFor(kind, 3);
              switch (step) {
                case GapStep(:final sentence, :final options):
                  expect('___'.allMatches(sentence), hasLength(1));
                  expect(options.toSet(), hasLength(3), reason: item.key);
                  // Hand-written ones only (a made one often fits twice).
                  expect(item, isA<UnitExerciseCard>());
                case BuildStep(:final sentence, :final tiles):
                  expect('___'.allMatches(sentence), hasLength(tiles.length));
                  expect(tiles.length, inInclusiveRange(2, 6));
                  var said = sentence;
                  for (final t in tiles) {
                    said = said.replaceFirst('___', t);
                  }
                  if (item is UnitLineCard) {
                    expect(tiles.length, greaterThanOrEqualTo(3));
                    expect(said, item.line.said);
                  }
                case HearPickStep(:final options):
                  expect(options.toSet(), hasLength(3), reason: item.key);
                  expect(options.first, (item as UnitLineCard).line.said);
                case HearWordStep(:final options):
                  expect(options.toSet(), hasLength(3));
                  expect(options.every((w) => w.drawing != null), isTrue);
                case ArticleStep(:final article):
                  expect(const {'der', 'die', 'das'}, contains(article));
                case RecallPrompt(:final german, :final english):
                  expect((german, english), isNot(('', '')));
                default:
                  fail('$kind of ${item.key} is a ${step.runtimeType}');
              }
            }
          }
        }
      }
    });

    test('a line is built only where its words fit one way', () {
      UnitLineCard line(String unitId, String id) =>
          reviewItems(units: [unit(unitId, dialogueToo)])
              .whereType<UnitLineCard>()
              .firstWhere((l) => l.line.id == id);
      final build =
          line('wochenende', 'l2').stepFor(ReviewKind.build, 1) as BuildStep;
      // Only its own sentence; what's around it stays.
      expect(build.sentence, '___ ___ ___ ___ ___. Und du?');
      expect(build.tiles, ['Am', 'Samstag', 'fahre', 'ich', 'Fahrrad']);
      // "Gut, ich mache das." would be right too; "auch" moves about.
      expect(line('arzt', 'l10').kinds, isNot(contains(ReviewKind.build)));
      final hell =
          line('wohnung', 'l4').stepFor(ReviewKind.build, 1) as BuildStep;
      expect(hell.tiles, ['Die', 'Küche', 'ist', 'schön', 'hell']);
      expect(hell.sentence, endsWith('Gibt es auch einen Balkon?'));
      // Too long to be kind.
      expect(line('bahnhof', 'l10').kinds, isNot(contains(ReviewKind.build)));
      expect(line('bahnhof', 'l10').kinds, contains(ReviewKind.recall));
    });

    test('the units\' own gaps and builds come with their Übungen', () {
      final items = reviewItems(units: [unit('baecker', all)]);
      final mine = items.whereType<UnitExerciseCard>().toList();
      final steps = unit('baecker', {}).detail.steps;
      expect(
        mine,
        hasLength(steps.where((s) => s is GapStep || s is BuildStep).length),
      );
      expect(mine.map((i) => i.kinds.single).toSet(), {
        ReviewKind.gap,
        ReviewKind.build,
      });
      expect(
        reviewItems(units: [unit('baecker', dialogueToo)])
            .whereType<UnitExerciseCard>(),
        isEmpty,
      );
    });

    test(
      'a card is asked in turn in each of its ways; unheard without sound',
      () {
        final word = reviewItems(
          units: [
            unit('baecker', {Station.words}),
          ],
        ).first;
        expect(word.kindAt(0), ReviewKind.recall);
        expect({
          for (var i = 0; i < 6; i++) word.kindAt(i),
        }, word.kinds.toSet());
        expect(word.kinds, contains(ReviewKind.listen));
        UnitClips.current = UnitClips.none;
        final silent = reviewItems(units: [unit('baecker', dialogueToo)]);
        expect(
          silent.expand((i) => i.kinds),
          isNot(contains(ReviewKind.listen)),
        );
        expect(silent.every((i) => i.kinds.isNotEmpty), isTrue);
      },
    );
  });

  group('today\'s session', () {
    final items = reviewItems(
      units: [for (final id in unitsOf('A1')) unit(id, dialogueToo)],
    );
    final scheduler = ReviewScheduler();

    test('nothing met yet: a few new cards, in course order', () {
      final plan = ReviewPlan.of(
        items: items,
        cards: const {},
        order: order(),
        now: now,
      );
      expect((plan.due, plan.fresh), (0, 6));
      expect(
        plan.turns.map((t) => t.item.key),
        items.take(6).map((i) => i.key),
      );
      expect(plan.turns.every((t) => t.fresh), isTrue);
    });

    test('nothing to review: an empty plan', () {
      final plan = ReviewPlan.of(
        items: const [],
        cards: const {},
        order: order(),
        now: now,
      );
      expect(plan.isEmpty, isTrue);
    });

    test('the due come first, the longest due first; sized by the goal', () {
      final cards = {
        for (final (i, item) in items.take(30).indexed)
          item.key: kept(
            scheduler.review(
              item.key,
              null,
              Recall.notYet,
              now.subtract(Duration(days: 40 - i)),
            ),
          ),
      };
      ReviewPlan planFor(int? goal) => ReviewPlan.of(
        items: items,
        cards: cards,
        order: order(CourseLearner(dailyGoal: goal)),
        now: now,
      );
      final plan = planFor(null);
      expect((plan.due, plan.fresh), (12, 0));
      expect(plan.turns.first.item.key, items.first.key);
      expect(plan.minutes, 2);
      expect(planFor(15).turns, hasLength(15));
      expect(planFor(30).turns, hasLength(18));
      expect(planFor(30).minutes, 3);
    });

    test('new cards are a few a day, not a few a session', () {
      final met = {
        for (final item in items.take(4))
          item.key: kept(scheduler.review(item.key, null, Recall.knew, now)),
      };
      final plan = ReviewPlan.of(
        items: items,
        cards: met,
        order: order(),
        now: now.add(const Duration(hours: 1)),
      );
      expect((plan.due, plan.fresh), (0, 2));
    });

    test('a card not known comes once more at the end, unscored', () {
      final plan = ReviewPlan.of(
        items: items,
        cards: const {},
        order: order(),
        now: now,
      );
      final run = ReviewRun(plan, cards: const {});
      final first = run.now!;
      final out = run.answer(Recall.notYet, now)!;
      expect(out.key, first.item.key);
      // A second answer to the same card changes nothing.
      expect(run.answer(Recall.knew, now), isNull);
      expect(run.length, 7);
      for (var i = 0; i < 6; i++) {
        run.next();
        if (i < 5) expect(run.answer(Recall.knew, now), isNotNull);
      }
      expect(run.now!.again, isTrue);
      expect(run.now!.item.key, first.item.key);
      expect(run.answer(Recall.notYet, now), isNull);
      expect(run.length, 7);
      run.next();
      expect(run.finished, isTrue);
      expect(run.now, isNull);
    });
  });

  group('the schedules', () {
    final scheduler = ReviewScheduler();

    test('survive being kept (whole numbers too)', () {
      final s = scheduler.review('word:a/b', null, Recall.knew, now);
      final json = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
      final back = ReviewState.fromJson(json)!;
      expect(back.due, s.due);
      expect(back.reps, 1);
      expect(back.toJson(), s.toJson());
      json['s'] = 3;
      expect(ReviewState.fromJson(json)!.card.stability, 3.0);
      expect(ReviewState.fromJson({'due': 'never'}), isNull);
      expect(ReviewState.fromJson(const {}), isNull);
    });

    test('grow while a card is known, and start again when it is not', () {
      var at = now;
      ReviewState? s;
      final gaps = <int>[];
      for (var i = 0; i < 5; i++) {
        s = scheduler.review('word:a/b', s, Recall.knew, at);
        gaps.add(s.due.difference(at.toUtc()).inDays);
        at = s.due.toLocal();
      }
      for (var i = 1; i < gaps.length; i++) {
        expect(gaps[i], greaterThan(gaps[i - 1]), reason: '$gaps');
      }
      final lapse = scheduler.review('word:a/b', s, Recall.notYet, at);
      expect(lapse.due.difference(at.toUtc()).inDays, lessThan(gaps.last));
      // Nothing comes back the same minute: days, not minutes.
      expect(lapse.due.difference(at.toUtc()).inDays, greaterThanOrEqualTo(1));
    });

    test('known well, nearly and not yet differ from the first day', () {
      int days(Recall r) => scheduler
          .review('word:a/b', null, r, now)
          .due
          .difference(now.toUtc())
          .inDays;
      expect(days(Recall.notYet), lessThanOrEqualTo(days(Recall.nearly)));
      expect(days(Recall.nearly), lessThanOrEqualTo(days(Recall.knew)));
      expect(days(Recall.notYet), lessThan(days(Recall.knew)));
    });

    test('a card is due on its day, at any hour', () {
      final s = scheduler.review('word:a/b', null, Recall.knew, now);
      final day = s.due.toLocal();
      final morning = DateTime(day.year, day.month, day.day, 6);
      expect(ReviewScheduler.isDue(s, morning), isTrue);
      expect(
        ReviewScheduler.isDue(s, morning.subtract(const Duration(days: 1))),
        isFalse,
      );
    });

    test('eight simulated weeks: every card comes back, and the load stays '
        'small; beside a box system', () {
      // A learner whose memory of a card lasts longer each time it is
      // recalled, some cards being harder than others.
      ({int reviews, double recalled, int worstDay, int left}) simulate(
        int Function(int card, bool knew, int day) schedule,
      ) {
        final random = math.Random(5);
        const cards = 60;
        final strength = [
          for (var i = 0; i < cards; i++) 2.0 + 6 * random.nextDouble(),
        ];
        final grows = [
          for (var i = 0; i < cards; i++) 1.4 + 1.4 * random.nextDouble(),
        ];
        final last = List.filled(cards, 0);
        final due = [for (var i = 0; i < cards; i++) i ~/ 5];
        var reviews = 0, recalled = 0, worst = 0;
        for (var day = 0; day < 56; day++) {
          var today = 0;
          for (var c = 0; c < cards; c++) {
            if (due[c] > day) continue;
            final first = day == c ~/ 5;
            final knew =
                first ||
                random.nextDouble() <
                    math.pow(0.9, (day - last[c]) / strength[c]);
            if (!first) {
              reviews++;
              if (knew) recalled++;
            }
            today++;
            strength[c] = knew
                ? strength[c] * grows[c]
                : math.max(1.5, strength[c] * 0.5);
            last[c] = day;
            due[c] = day + math.max(1, schedule(c, knew, day));
          }
          worst = math.max(worst, today);
        }
        return (
          reviews: reviews,
          recalled: recalled / reviews,
          worstDay: worst,
          left: due.where((d) => d > 56 + 365).length,
        );
      }

      final states = <int, ReviewState>{};
      final start = DateTime.utc(2026, 1, 1, 18);
      final fsrs = simulate((card, knew, day) {
        final at = start.add(Duration(days: day));
        final s = states[card] = scheduler.review(
          'word:x/$card',
          states[card],
          knew ? Recall.knew : Recall.notYet,
          at,
        );
        return s.due.difference(at).inDays;
      });
      final boxes = <int, int>{};
      final leitner = simulate((card, knew, day) {
        const steps = [1, 2, 4, 8, 16];
        final box = boxes[card] = knew
            ? math.min(4, (boxes[card] ?? -1) + 1)
            : 0;
        return steps[box];
      });
      // ignore: avoid_print
      print('FSRS: $fsrs\nBoxes: $leitner');
      expect(fsrs.reviews, lessThan(leitner.reviews));
      expect(fsrs.recalled, greaterThan(0.8));
      expect(fsrs.worstDay, lessThanOrEqualTo(18));
      expect(fsrs.left, 0);
    });
  });
}
