// Wohin oder wo? (2026-12-23), without anything that draws: the rule a thing in
// the learner's hand follows, the one place in which the two sentences differ,
// and the step the catalog's pieces are read into.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/place.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/round_line.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'place_pieces.dart';

const rule = placeRule;

Map<String, Json> examples() => placeExamples();
PlaceStep stepOf(String name) => placeStep(name);

void main() {
  group('the case follows the edge, not the movement', () {
    // A table: inside from 162 to 270 of its 342 points.
    PlaceWalk walk() => PlaceWalk(from: 162, to: 270, at: 52);

    test('outside there is no article, however far it moves', () {
      final w = walk();
      for (var x = 52.0; x <= 160; x += 4) {
        expect(w.move(x), isFalse);
      }
      for (var x = 160.0; x >= 24; x -= 4) {
        w.move(x);
      }
      expect(w.now, PlaceCase.none);
      expect(w.seen, isEmpty);
      expect(w.now.way, isNull);
    });

    test('the accusative as soon as its middle is over the edge', () {
      final w = walk()..move(161);
      expect(w.now, PlaceCase.none);
      expect(w.move(163), isTrue);
      expect(w.now, PlaceCase.accusative);
      expect(w.now.way, PlaceWay.into);
      expect(w.cameFromLeft, isTrue);
      expect(w.inside, isTrue);
    });

    test('the dative after 86 points more inside in the same go, to and fro '
        'counted alike', () {
      final w = walk()..move(163);
      // 85 further: still the accusative.
      expect(w.move(248), isFalse);
      expect(w.now, PlaceCase.accusative);
      expect(w.move(250), isTrue);
      expect(w.now, PlaceCase.dative);
      expect(w.now.way, PlaceWay.inside);
      // To and fro: 40 there, 40 back, 10 there.
      final back = walk()..move(163);
      for (final x in [203.0, 163.0]) {
        back.move(x);
      }
      expect(back.now, PlaceCase.accusative);
      back.move(171);
      expect(back.now, PlaceCase.dative);
    });

    test('or after 14 points, once it was let go inside', () {
      final w = walk()
        ..move(170)
        ..rest();
      expect(w.now, PlaceCase.accusative);
      w.move(183);
      expect(w.now, PlaceCase.accusative);
      expect(w.move(185), isTrue);
      expect(w.now, PlaceCase.dative);
      // (Let go outside, nothing is counted.)
      final out = walk()
        ..move(100)
        ..rest()
        ..move(163);
      expect(out.now, PlaceCase.accusative);
      out.move(200);
      expect(out.now, PlaceCase.accusative);
    });

    test('once it is the dative it stays that inside, and outside the article '
        'is gone again', () {
      final w = walk()..move(163);
      w.move(260);
      expect(w.now, PlaceCase.dative);
      for (final x in [200.0, 165.0, 269.0]) {
        expect(w.move(x), isFalse);
        expect(w.now, PlaceCase.dative);
      }
      expect(w.move(150), isTrue);
      expect(w.now, PlaceCase.none);
      // In again: the accusative first, as if it were the first time.
      expect(w.move(170), isTrue);
      expect(w.now, PlaceCase.accusative);
      w.move(200);
      expect(w.now, PlaceCase.accusative);
      expect(w.seen, {PlaceCase.accusative, PlaceCase.dative});
    });

    test('it can leave on the far side, and come in from there', () {
      final w = walk()
        ..move(163)
        ..move(271);
      expect(w.now, PlaceCase.none);
      expect(w.move(268), isTrue);
      expect(w.now, PlaceCase.accusative);
      expect(w.cameFromLeft, isFalse);
      // A place that ends there has no far side.
      final room = PlaceWalk(from: 162, at: 52)..move(400);
      expect(room.inside, isTrue);
    });

    test('carried over the edge in one long step, it is still the accusative '
        'first', () {
      final w = walk();
      expect(w.move(260), isTrue);
      expect(w.now, PlaceCase.accusative);
    });
  });

  group('where the two sentences differ', () {
    test('in the article alone', () {
      final gap = PlaceGap.of(
        'Die Maus läuft unter den Tisch.',
        'Die Maus läuft unter dem Tisch.',
      )!;
      expect(gap.before, ['Die', 'Maus', 'läuft', 'unter']);
      expect(gap.after, ['Tisch.']);
      expect(gap.pillOf(PlaceWay.into), 'den');
      expect(gap.pillOf(PlaceWay.inside), 'dem');
      expect(gap.sentence, 'Die Maus läuft unter ___ Tisch.');
      expect(gap.outside(PlaceRelation.under), ['…']);
    });

    test('or in the one word that holds it: in den and im, ins and im', () {
      final two = PlaceGap.of(
        'Die Katze läuft in den Garten.',
        'Die Katze läuft im Garten.',
      )!;
      expect(two.pillOf(PlaceWay.into), 'in den');
      expect(two.pillOf(PlaceWay.inside), 'im');
      expect(two.sentence, 'Die Katze läuft ___ Garten.');
      // (The preposition belongs to the place there: it stays while the
      // article is three dots.)
      expect(two.outside(PlaceRelation.inside), ['in', '…']);
      final one = PlaceGap.of(
        'Das Kind läuft ins Haus.',
        'Das Kind läuft im Haus.',
      )!;
      expect(one.pillOf(PlaceWay.into), 'ins');
      expect(one.pillOf(PlaceWay.inside), 'im');
      expect(one.outside(PlaceRelation.inside), ['in', '…']);
    });

    test('two sentences that differ in more, or in nothing, have none', () {
      expect(
        PlaceGap.of(
          'Die Maus läuft unter den Tisch.',
          'Die Maus sitzt unter dem Tisch.',
        ),
        isNull,
      );
      expect(
        PlaceGap.of(
          'Die Maus läuft unter den Tisch.',
          'Die Maus läuft unter den Tisch.',
        ),
        isNull,
      );
      expect(
        PlaceGap.of('Die Maus läuft unter den Tisch.', 'Sie ist da.'),
        isNull,
      );
      // One that only goes on where the other ends has nothing to choose
      // between, whichever of them it is.
      expect(PlaceGap.of('Die Maus läuft dort', 'Die Maus läuft'), isNull);
      expect(PlaceGap.of('Die Maus läuft', 'Die Maus läuft dort'), isNull);
    });
  });

  group('a piece of the catalog', () {
    test('every valid example is read whole: its drawing, both sentences with '
        'their signs, what it asks', () {
      final all = examples();
      expect(all.length, greaterThanOrEqualTo(5));
      for (final MapEntry(key: name, value: json) in all.entries) {
        final step = Pieces.parse(json) as PlaceStep;
        expect(Pieces.ofStep(step).name, 'grammar.place@1');
        expect(step.questions, 1);
        expect(step.place.parts, contains(step.relation), reason: name);
        for (final way in PlaceWay.values) {
          final sentence = step.sentenceOf(way);
          expect(sentence.de, contains(step.thing.noun), reason: name);
          expect(sentence.de, contains(step.place.noun), reason: name);
          expect(sentence.en, isNotEmpty);
          // (A sign that didn't fit its sentence would have been left out.)
          final show = sentence.show!.under(rule);
          expect(show.de, startsWith(way == PlaceWay.into ? 'Wohin?' : 'Wo?'));
          // A line to the accusative ends in an arrow, to the dative in a
          // point: the same sign as everywhere.
          if (show.sign == RuleSign.link) {
            expect(
              show.end,
              way == PlaceWay.into ? LineEnd.arrow : LineEnd.point,
              reason: name,
            );
          }
          // The sign ends on the word that differs.
          final words = sentenceWords(sentence.de);
          final last = show.words.last;
          expect(
            step.gap.wordsOf(way).map(bareWord),
            contains(bareWord(words[last.at])),
            reason: name,
          );
        }
        expect(step.asked, same(step.sentenceOf(step.answer)));
      }
      // Both ways to ask, each for both cases at least once among them.
      final steps = [for (final json in all.values) Pieces.parse(json)];
      expect({
        for (final s in steps.cast<PlaceStep>()) (s.picture, s.answer),
      }, hasLength(4));
    });

    test('as a gap to fill: the sentence that is right, open where the two '
        'differ, and both words for it', () {
      final step = stepOf('a2_cat_into_garden');
      expect(step.picture, isFalse);
      expect(step.answer, PlaceWay.inside);
      final gap = step.asGap;
      expect(gap.sentence, 'Die Katze läuft ___ Garten.');
      expect(gap.options, ['im', 'in den']);
      expect(gap.en, 'The cat is running around in the garden.');
      expect(StepsV1.filled(gap.sentence, gap.options.take(1)), step.inside.de);
      expect(gap.show!.fits(step.inside.de), isTrue);
      final other = stepOf('a2_cat_on_cupboard').asGap;
      expect(other.options, ['den', 'dem']);
      expect(other.sentence, 'Die Katze springt auf ___ Schrank.');
    });

    test('one the app can\'t draw is refused, not drawn wrongly', () {
      final json = examples()['a2_mouse_under_table']!;
      Matcher refused = throwsA(isA<FormatException>());
      expect(() => Pieces.parse({...json, 'thing': 'dog'}), refused);
      expect(() => Pieces.parse({...json, 'place': 'cellar'}), refused);
      expect(() => Pieces.parse({...json, 'relation': 'neben'}), refused);
      expect(() => Pieces.parse({...json, 'ask': 'sound'}), refused);
      expect(() => Pieces.parse({...json, 'answer': 'both'}), refused);
      expect(() => Pieces.parse({...json}..remove('inside')), refused);
      // A place without that part: nothing is under a kitchen.
      expect(() => Pieces.parse({...json, 'place': 'kitchen'}), refused);
      // Two sentences that differ in more than the article.
      expect(
        () => Pieces.parse({
          ...json,
          'inside': {
            ...json['inside'] as Json,
            'de': 'Die Maus sitzt unter dem Tisch.',
          },
        }),
        refused,
      );
      // A sign that doesn't fit is left out; the piece is still asked.
      final loose = Pieces.parse({
        ...json,
        'into': {
          ...json['into'] as Json,
          'show': {'sign': 'link', 'words': <Object>[], 'de': 'x'},
        },
      }) as PlaceStep;
      expect(loose.into.show, isNull);
      expect(loose.inside.show, isNotNull);
      // And one of a later version isn't this app's.
      expect(Pieces.of('grammar.place', 2), isNull);
    });

    test('a place has only the parts its drawing has', () {
      expect(PlaceSite.table.parts, {
        PlaceRelation.on,
        PlaceRelation.under,
        PlaceRelation.over,
      });
      expect(PlaceSite.kitchen.parts, {PlaceRelation.inside});
      expect(
        {for (final r in PlaceRelation.values) r.wire},
        {'in', 'auf', 'unter', 'über', 'hinter'},
      );
      expect(PlaceRelation.fromWire('unter'), PlaceRelation.under);
      expect(PlaceRelation.fromWire('an'), isNull);
      // Every part is some place's, and every place has one.
      expect({
        for (final site in PlaceSite.values) ...site.parts,
      }, PlaceRelation.values.toSet());
      expect(PlaceSite.values.every((s) => s.parts.isNotEmpty), isTrue);
    });

    test(
      'and they are the parts the catalog says it has (the backend\'s checks '
      'hold their table to the same sentence)',
      () {
        final meta = jsonDecode(
          File('catalog/types/grammar.place/v1/meta.json').readAsStringSync(),
        ) as Json;
        final text =
            (meta['rules'] as List).cast<Json>().firstWhere(
                  (r) => r['name'] == 'the_place_has_that_part',
                )['text']
                as String;
        // "…: table auf, unter, über; garden in, über; …"
        final said = {
          for (final m in RegExp(
            r'([a-z]+) ((?:[a-zäöü]+(?:, )?)+)[;.]',
          ).allMatches(text.split(': ').last))
            m.group(1)!: m.group(2)!.split(', ').toSet(),
        };
        expect(said, {
          for (final site in PlaceSite.values)
            site.name: {for (final part in site.parts) part.wire},
        });
      },
    );

    test('the task names the thing as it is moved: den Ball, die Katze', () {
      expect(
        {for (final t in PlaceThing.values) t.name: (t.moved, t.movedEn)},
        {
          'ball': ('den Ball', 'the ball'),
          'cat': ('die Katze', 'the cat'),
          'child': ('das Kind', 'the child'),
          'mouse': ('die Maus', 'the mouse'),
          'bird': ('den Vogel', 'the bird'),
        },
      );
    });
  });

  group('in a rule\'s practice', () {
    PracticeItem item(String name) => placeItem(name);

    test('it is one exercise, no table, and asks for no one word', () {
      final it = item('a2_mouse_under_table');
      expect(it.kind, 'grammar.place');
      expect(it.step, isA<PlaceStep>());
      expect(it.table, isFalse);
      expect(it.answer, isNull);
      expect(Pieces.exercises, contains('grammar.place'));
    });

    test('it is asked at the first stage only, and found there from every '
        'other', () {
      final it = item('a2_mouse_under_table');
      expect(RuleAsk.of(it, RuleStage.choose, rule: rule)!.step, same(it.step));
      for (final stage in RuleStage.values.skip(1)) {
        expect(RuleAsk.of(it, stage, rule: rule), isNull, reason: stage.name);
        final near = RuleAsk.near(it, stage, rule: rule)!;
        expect(near.stage, RuleStage.choose);
        expect(near.step, same(it.step));
      }
      expect(RuleTask.of(it.step!, rule: rule), isNull);
    });

    test('at the end of a round it is its sentence, with its sign', () {
      final step = stepOf('a2_mouse_under_table');
      final line = RoundLine.of(step: step, rule: rule);
      expect(line.text, 'Die Maus läuft unter dem Tisch.');
      expect(line.en, 'The mouse is running around under the table.');
      expect(line.show!.end, LineEnd.point);
      expect(line.opens, isTrue);
      expect(RoundLine.sentenceOf(step), step.inside.de);
      final into = RoundLine.of(step: stepOf('a2_cat_on_cupboard'), rule: rule);
      expect(into.text, 'Die Katze springt auf den Schrank.');
      expect(into.show!.end, LineEnd.arrow);
    });
  });
}
