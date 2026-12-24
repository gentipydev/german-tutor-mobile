// The new ways come into the rounds (2026-12-23): one place says how an
// exercise is asked ([RuleAsk]: as usual, Warum?, Satzbahn, Wortbau), and a
// round of six has them where its rule has an exercise for them. The review
// uses them for rules that are due, and for a sentence of the learner's own in
// which only a word's place was wrong.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../exercise/exercise_kinds.dart';
import 'own_practice.dart';
import 'ways_practice.dart';

const _choose = RuleStage.choose, _build = RuleStage.build;
const _write = RuleStage.write, _say = RuleStage.say;

/// How [ask] is put, in a word: its way, and of the usual one its stage.
String way(RuleAsk ask) =>
    ask.way == AskWay.usual ? ask.stage.name : ask.way.name;

List<RuleAsk> round(
  List<PracticeItem> pool,
  String rule,
  RuleStage stage, {
  int seed = 1,
  PracticeMarks marks = PracticeMarks.none,
}) => RuleAsk.round(
  pool,
  rule: rule,
  level: pool.first.level,
  stage: stage,
  marks: marks,
  seed: seed,
);

/// One of the kinds every exercise page is tested with, as an exercise of a
/// card's practice.
PracticeItem kindItem(String name, {String level = 'A1'}) {
  final step = kinds.firstWhere((k) => k.name == name).step!;
  return item('test.kind.$name', step['type']! as String, step, level: level);
}

void main() {
  group('how an exercise is asked is said in one place', () {
    test('each new way stands for one of the four stages: Warum? for a pick, '
        'Satzbahn and Wortbau for a sentence to build', () {
      expect(AskWay.usual.stage, isNull);
      expect(AskWay.why.stage, _choose);
      expect(AskWay.rail.stage, _build);
      expect(AskWay.parts.stage, _build);
    });

    test('an exercise is put in a new way only where it can be: with what '
        'that page asks for, the stage it counts as, and its own mark', () {
      final ending = endingPractice()[1];
      final why = RuleAsk.so(ending, AskWay.why, rule: endingRule)!;
      expect((why.way, why.stage), (AskWay.why, _choose));
      expect(why.why!.sentence, 'Wir kochen heute Abend.');
      expect(why.step, same(ending.step));
      expect(why.mark, ending.mark);
      expect((why.loose, why.parts, why.task), (null, null, null));
      final parts = RuleAsk.so(ending, AskWay.parts, rule: endingRule)!;
      expect((parts.way, parts.stage), (AskWay.parts, _build));
      expect(parts.parts!.word, 'kochen');
      expect(RuleAsk.so(ending, AskWay.rail, rule: endingRule), isNull);

      final last = finalPractice().first;
      final rail = RuleAsk.so(last, AskWay.rail, rule: finalRule)!;
      expect((rail.way, rail.stage), (AskWay.rail, _build));
      expect(rail.loose!.word, 'ist');
      expect(RuleAsk.so(last, AskWay.why, rule: finalRule), isNull);
      expect(RuleAsk.so(last, AskWay.parts, rule: finalRule), isNull);
      // (The usual way is asked for by its stage.)
      expect(RuleAsk.so(last, AskWay.usual, rule: finalRule), isNull);
      expect(RuleAsk.of(last, _choose, rule: finalRule)!.way, AskWay.usual);
    });

    test('a table, a picture and an article have no new way', () {
      for (final name in ['sort', 'deck', 'endings', 'place', 'article']) {
        final it = kindItem(name);
        for (final w in AskWay.values) {
          expect(
            RuleAsk.so(it, w, rule: 'case.two_way_preposition'),
            isNull,
            reason: '$name ${w.name}',
          );
        }
      }
    });

    test('an exercise that is none of a card\'s practice has no mark', () {
      final step = accusativePractice().first.step!;
      final plain = RuleAsk.plain(step);
      expect(
        (plain.way, plain.stage, plain.mark),
        (AskWay.usual, _choose, null),
      );
      expect(plain.step, same(step));
    });
  });

  group('a round with the new ways', () {
    test('built: a pick, a Warum?, then four to build, two of them Wortbau '
        'and never side by side', () {
      for (var seed = 0; seed < 30; seed++) {
        expect(
          round(endingPractice(), endingRule, _build, seed: seed).map(way),
          ['choose', 'why', 'parts', 'build', 'parts', 'build'],
          reason: '$seed',
        );
      }
    });

    test('written: a Warum?, a Wortbau, one to build, three to write', () {
      for (var seed = 0; seed < 30; seed++) {
        expect(
          round(endingPractice(), endingRule, _write, seed: seed).map(way),
          ['why', 'parts', 'build', 'write', 'write', 'write'],
          reason: '$seed',
        );
      }
    });

    test('said: a Warum?, a Wortbau, two to write, two to say', () {
      for (var seed = 0; seed < 30; seed++) {
        expect(round(endingPractice(), endingRule, _say, seed: seed).map(way), [
          'why',
          'parts',
          'write',
          'write',
          'say',
          'say',
        ], reason: '$seed');
      }
    });

    test('picked: the round as it is drawn, the first as usual, and one of '
        'the others as a Warum?', () {
      for (var seed = 0; seed < 30; seed++) {
        final pool = endingPractice();
        final asks = round(pool, endingRule, _choose, seed: seed);
        final drawn = PracticeRound.draw(
          pool,
          level: TopicLevel.a1,
          seed: seed,
        );
        expect([for (final a in asks) a.item], drawn);
        expect(asks.every((a) => a.stage == _choose), isTrue);
        expect(asks.first.way, AskWay.usual, reason: '$seed');
        expect(asks.where((a) => a.way == AskWay.why), hasLength(1));
        expect(
          asks.every((a) => a.way == AskWay.usual || a.way == AskWay.why),
          isTrue,
        );
      }
    });

    test('Satzbahn for a rule that has that: in the place of a sentence to '
        'build, and where there is none of those, with a pick between two '
        'of them', () {
      for (var seed = 0; seed < 30; seed++) {
        final why = '$seed';
        // (Its sentences can\'t be built as usual, and have no Warum?: those
        // places are asked as picks, as they always were.)
        expect(round(finalPractice(), finalRule, _build, seed: seed).map(way), [
          'choose',
          'choose',
          'choose',
          'rail',
          'choose',
          'rail',
        ], reason: why);
        expect(round(finalPractice(), finalRule, _write, seed: seed).map(way), [
          'choose',
          'choose',
          'rail',
          'write',
          'write',
          'write',
        ], reason: why);
        expect(round(finalPractice(), finalRule, _say, seed: seed).map(way), [
          'choose',
          'rail',
          'write',
          'write',
          'say',
          'say',
        ], reason: why);
        // Picked: nothing new, since a Satzbahn stands for a sentence to
        // build.
        expect(
          round(finalPractice(), finalRule, _choose, seed: seed).map(way),
          everyElement('choose'),
        );
      }
    });

    test('a rule that can\'t be asked in a new way is asked as it always '
        'was', () {
      // (The same gaps under a rule about words: no line to draw, nothing to
      // build a word of, no place to find.)
      const rule = 'word_choice.other';
      for (final it in accusativePractice()) {
        for (final w in AskWay.values) {
          expect(RuleAsk.so(it, w, rule: rule), isNull);
        }
      }
      for (var seed = 0; seed < 20; seed++) {
        for (final stage in RuleStage.values) {
          final asks = round(accusativePractice(), rule, stage, seed: seed);
          expect(asks, hasLength(6));
          expect(asks.map((a) => a.way), everyElement(AskWay.usual));
          // The hardest of them are as many as they were.
          expect(asks.where((a) => a.stage == stage).length, switch (stage) {
            RuleStage.choose => 6,
            RuleStage.write => 3,
            RuleStage.say => 2,
            RuleStage.build => anyOf(0, 4),
          }, reason: '${stage.name} $seed');
        }
      }
    });

    test('six at every stage, each exercise once, no sentence twice, no new '
        'way twice in a row, and the same again for the same seed', () {
      for (final (pool, rule) in [
        (endingPractice(), endingRule),
        (finalPractice(), finalRule),
        (accusativePractice(), 'case.accusative'),
        (accusativePractice(), 'word_choice.other'),
      ]) {
        for (final stage in RuleStage.values) {
          for (var seed = 0; seed < 25; seed++) {
            final asks = round(pool, rule, stage, seed: seed);
            final why = '$rule ${stage.name} $seed';
            expect(asks, hasLength(6), reason: why);
            expect({for (final a in asks) a.item.mark}, hasLength(6));
            expect(
              {for (final a in asks) a.item.sentence},
              hasLength(6),
              reason: why,
            );
            for (var i = 1; i < asks.length; i++) {
              if (asks[i].way == AskWay.usual) continue;
              expect(asks[i].way, isNot(asks[i - 1].way), reason: why);
            }
            // From the easier ways to the harder ones; only a pick may stand
            // between two of the same new way.
            final stages = [for (final a in asks) a.stage.index];
            for (var i = 1; i < stages.length; i++) {
              expect(
                stages[i] >= stages[i - 1] ||
                    asks[i].way == AskWay.usual && i + 1 < asks.length,
                isTrue,
                reason: why,
              );
            }
            final again = round(pool, rule, stage, seed: seed);
            expect(
              [for (final a in again) (a.item.mark, a.way, a.stage)],
              [for (final a in asks) (a.item.mark, a.way, a.stage)],
              reason: why,
            );
          }
        }
      }
    });

    test('what was missed comes first, in whichever way it can be asked', () {
      final pool = endingPractice();
      for (final missed in pool) {
        var marks = PracticeMarks.none;
        for (final item in pool) {
          marks = marks.answered(item.mark, right: item != missed);
        }
        for (final stage in RuleStage.values) {
          for (var seed = 0; seed < 6; seed++) {
            final asks = round(
              pool,
              endingRule,
              stage,
              seed: seed,
              marks: marks,
            );
            expect(
              [for (final a in asks) a.item.mark],
              contains(missed.mark),
              reason: '${missed.info.id} ${stage.name} $seed',
            );
          }
        }
      }
      // One that has no new way and was missed still has its place: before
      // one that could be asked the new way.
      final table = kindItem('sort'), picture = kindItem('place');
      for (final only in [table, picture]) {
        final all = [...pool, only];
        final marks = all.fold(
          PracticeMarks.none,
          (m, i) => m.answered(i.mark, right: i != only),
        );
        for (final stage in RuleStage.values) {
          final asks = round(all, endingRule, stage, marks: marks);
          expect(asks, hasLength(6));
          expect(asks.where((a) => a.item == only).map(way), [
            'choose',
          ], reason: '${only.kind} ${stage.name}');
        }
      }
    });

    test('an exercise that was just right rests before it is asked the new '
        'way again: a rule with only two words to build doesn\'t have them '
        'built in every round', () {
      // Two that can be built, among sixteen gaps that say nothing of their
      // rule.
      final pool = [
        ...endingPractice().take(2),
        for (var i = 0; i < 16; i++)
          item('test.plain.$i', 'gap', {
            'sentence': 'Satz $i ist ___.',
            'options': ['gut$i', 'schlecht', 'neu'],
          }),
      ];
      expect(
        pool.where(
          (i) => RuleAsk.so(i, AskWay.parts, rule: endingRule) != null,
        ),
        hasLength(2),
      );
      var marks = PracticeMarks.none;
      final built = <int>[];
      for (var n = 0; n < 6; n++) {
        final asks = round(pool, endingRule, _build, seed: n, marks: marks);
        expect(asks, hasLength(6));
        // (One of the two as a Warum?, the other as a Wortbau.)
        built.add(asks.where((a) => a.way != AskWay.usual).length);
        for (final a in asks) {
          marks = marks.answered(a.item.mark, right: true);
        }
        marks = marks.finished();
      }
      // The first round has both in a new way; then they rest, and come again
      // later.
      expect(built.first, 2);
      expect(built[1], 0);
      expect(built.skip(2).any((n) => n > 0), isTrue, reason: '$built');
      // One of them missed: it comes back at once, the new way.
      final missed = pool.first;
      final asks = round(
        pool,
        endingRule,
        _build,
        marks: marks.answered(missed.mark, right: false),
      );
      expect(
        asks.where((a) => a.item == missed).map((a) => a.way),
        isNot(contains(AskWay.usual)),
      );
    });

    test('two exercises about the same sentence never meet in a round', () {
      // Each of the ten once more, under another name.
      final twice = [
        ...endingPractice(),
        for (final (i, it) in endingPractice().indexed)
          item('test.again.$i', 'gap', {
            'sentence': (it.step! as GapStep).sentence,
            'options': (it.step! as GapStep).options,
          }),
      ];
      expect(twice, hasLength(20));
      for (final stage in RuleStage.values) {
        for (var seed = 0; seed < 25; seed++) {
          final asks = round(twice, endingRule, stage, seed: seed);
          expect(asks, hasLength(6));
          expect(
            {for (final a in asks) a.item.sentence},
            hasLength(6),
            reason: '${stage.name} $seed',
          );
        }
      }
      // And where there are too few sentences, the round is shorter rather
      // than asking about one twice.
      final few = twice.where((i) => i.info.id.endsWith('.0')).toList();
      expect(few, hasLength(2));
      for (final stage in RuleStage.values) {
        expect(round(few, endingRule, stage), hasLength(1));
      }
    });

    test('one whole table and one picture at most, at every stage, while '
        'there is anything else', () {
      final pool = [
        ...endingPractice(),
        for (final name in ['sort', 'deck', 'endings', 'place', 'place_word'])
          kindItem(name),
      ];
      for (final stage in RuleStage.values) {
        var tables = 0, pictures = 0;
        for (var seed = 0; seed < 40; seed++) {
          final asks = round(pool, endingRule, stage, seed: seed);
          final why = '${stage.name} $seed';
          expect(asks, hasLength(6), reason: why);
          final t = asks.where((a) => a.item.table).length;
          final p = asks.where((a) => a.item.picture).length;
          expect(t, lessThanOrEqualTo(1), reason: why);
          expect(p, lessThanOrEqualTo(1), reason: why);
          // (Never a table first.)
          expect(asks.first.item.table, isFalse, reason: why);
          tables += t;
          pictures += p;
        }
        // At the first stage they are there; later a table isn't, and a
        // picture only in the place of a pick.
        if (stage == _choose) {
          expect(tables, greaterThan(20));
          expect(pictures, greaterThan(20));
        } else {
          expect(tables, 0, reason: stage.name);
        }
      }
      // Nothing but tables and pictures: the round has what there is.
      final only = pool.where((i) => i.once != null).toList();
      final asks = round(only, endingRule, _choose);
      expect(asks, hasLength(5));
      expect({for (final a in asks) a.item.sentence}, hasLength(5));
    });
  });

  group('in the review', () {
    RuleCard card(
      List<PracticeItem> pool,
      String rule,
      RuleStage stage, {
      PracticeMarks marks = PracticeMarks.none,
    }) => RuleCard(
      card: practising({rule: pool})[rule]!,
      level: pool.first.level,
      stage: stage,
      marks: marks,
    );

    test('a rule that is due is asked in a new way every second time: Warum? '
        'where it is picked, Wortbau or Satzbahn where it is built', () {
      for (var seed = 0; seed < 40; seed++) {
        final picked = card(
          endingPractice(),
          endingRule,
          _choose,
        ).askedWith(ReviewKind.choose, seed);
        expect(picked.way, seed.isOdd ? AskWay.why : AskWay.usual);
        expect(picked.stage, _choose);
        final built = card(
          endingPractice(),
          endingRule,
          _build,
        ).askedWith(ReviewKind.build, seed);
        expect(built.way, seed.isOdd ? AskWay.parts : AskWay.usual);
        expect(built.stage, _build);
        final placed = card(
          finalPractice(),
          finalRule,
          _build,
        ).askedWith(ReviewKind.build, seed);
        expect(
          placed.way,
          seed.isOdd ? AskWay.rail : AskWay.usual,
          reason: '$seed',
        );
        // Written and said stay as they are.
        for (final kind in [ReviewKind.write, ReviewKind.say]) {
          final task = card(
            endingPractice(),
            endingRule,
            _say,
          ).askedWith(kind, seed);
          expect(task.way, AskWay.usual);
          expect(task.task, isNotNull);
        }
      }
    });

    test('a rule without such an exercise is asked as it always was', () {
      for (var seed = 0; seed < 20; seed++) {
        for (final (kind, stage) in [
          (ReviewKind.choose, _choose),
          (ReviewKind.build, _build),
        ]) {
          final ask = card(
            accusativePractice(),
            'word_choice.other',
            stage,
          ).askedWith(kind, seed);
          expect(ask.way, AskWay.usual);
        }
      }
      // (For the accusative itself a word can be built: "ein" and "en".)
      expect(
        card(
          accusativePractice(),
          'case.accusative',
          _build,
        ).askedWith(ReviewKind.build, 1).way,
        AskWay.parts,
      );
    });

    test('never the same exercise twice in a session, in a new way or not; '
        'and the same one again as the page is built again', () {
      final once = card(endingPractice(), endingRule, _choose);
      final asked = [
        for (var seed = 1; seed <= 8; seed++)
          once.askedWith(ReviewKind.choose, seed),
      ];
      expect({for (final a in asked) a.item.mark}, hasLength(8));
      expect(once.askedWith(ReviewKind.choose, 3), same(asked[2]));
      expect(asked.map((a) => a.way).toSet(), {AskWay.usual, AskWay.why});
    });

    test('a sentence of the learner\'s own in which only a word\'s place was '
        'wrong: that word is put where it belongs', () {
      MistakeCard own(String said, String correct, {bool varied = true}) =>
          MistakeCard(
            patternKey: finalRule,
            label: 'Verb am Ende',
            said: said,
            correct: correct,
            varied: varied,
          );
      final order = own(
        'Weil ich bin erkältet, gehe ich nicht raus.',
        'Weil ich erkältet bin, gehe ich nicht raus.',
      );
      expect(order.kinds, contains(ReviewKind.build));
      final ask = order.stepFor(ReviewKind.build, 1) as RuleAsk;
      expect((ask.way, ask.stage), (AskWay.rail, _build));
      expect(ask.loose!.word, 'bin');
      expect(ask.mark, isNull);
      // Which one is right stays its first question.
      expect(order.kinds.first, ReviewKind.choose);
      expect(order.stepFor(ReviewKind.choose, 1), isA<ChoiceStep>());
      // Another mistake is built from its words, as it was.
      final word = own('Ich habe ein Bruder.', 'Ich habe einen Bruder.');
      expect(word.stepFor(ReviewKind.build, 1), isA<BuildStep>());
      // Above A2 it is the choice of two it always was.
      expect(own(order.said, order.correct, varied: false).kinds, [
        ReviewKind.choose,
      ]);
    });
  });
}
