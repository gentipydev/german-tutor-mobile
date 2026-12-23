// How a wrong sentence becomes the right one in front of the learner
// (2026-12-23): which sentences can, which word is which, which one is carried,
// and that none runs into another on the way; and what a line to a word ends in.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/sentence_repair.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_change.dart';

import 'delivery.dart' show practiceAt, skipped;
import 'fake_grammar.dart';

/// The words of [wrong] by their places in [right]; null: it doesn't become it.
List<int>? _places(String wrong, String right) => SentenceRepair.of(
  wrong,
  right,
)?.words.map((w) => int.parse(w.id.substring(1))).toList();

/// [options], the first of them right, as a paper sets them.
List<SetSentence> _set(
  List<String> options, {
  RuleShow? show,
  double width = 302,
  double scale = 1,
}) => SetSentence.all(
  options,
  show: show,
  style: (size) => ExerciseMetrics.givenStyle(AppTheme.light.textTheme, size),
  scaler: TextScaler.linear(scale),
  width: width,
  mends: true,
  head: SentencePaper.top,
);

/// How the [wrong] one of [options] becomes the first; null: it doesn't.
StageChange? _change(List<String> options, {int wrong = 1, RuleShow? show}) {
  final set = _set(options, show: show);
  return set[wrong].mends ? set[wrong].into(set.first) : null;
}

/// The words that are carried, and those that leave and come in.
({String carried, String fades}) _moved(StageChange change) {
  String said(Iterable<String> ids) =>
      ids.map((id) => bareWord(change.to[id]!.text)).join(' ');
  return (
    carried: said([for (final f in change.plan!.flights) ...f.words]),
    fades: said(change.plan!.fading),
  );
}

RuleShow _place(int at, String word) => RuleShow(
  sign: RuleSign.place,
  words: [ShownWord(at: at, word: word, tag: '2')],
  de: 'Das Verb steht auf Position 2.',
  en: 'The verb stands in second place.',
);

void main() {
  group('which wrong sentences become the right one', () {
    test('the same words in another order', () {
      expect(_places('Heute ich gehe ins Kino.', 'Heute gehe ich ins Kino.'), [
        0,
        2,
        1,
        3,
        4,
      ]);
      expect(_places('Müde du bist?', 'Bist du müde?'), [2, 1, 0]);
    });

    test('one word in another form, or another one', () {
      expect(_places('Ich helfe der Mann.', 'Ich helfe dem Mann.'), [
        0,
        1,
        2,
        3,
      ]);
      expect(_places('Er haben Zeit.', 'Er hat Zeit.'), [0, 1, 2]);
    });

    test('one in another form and out of its place', () {
      expect(_places('Heute ich gehen ins Kino.', 'Heute gehe ich ins Kino.'), [
        0,
        2,
        1,
        3,
        4,
      ]);
    });

    test('written as people type: no capital, no full stop, ue for ü', () {
      expect(_places('heute ich gehe ins kino', 'Heute gehe ich ins Kino.'), [
        0,
        2,
        1,
        3,
        4,
      ]);
      expect(_places('ich muede bin', 'Ich bin müde.'), [0, 2, 1]);
    });

    test('of two that say the same, each has its own place', () {
      expect(_places('der Mann sieht Hund der', 'der Mann sieht der Hund'), [
        0,
        1,
        2,
        4,
        3,
      ]);
      final all = _places('der der Mann sieht Hund', 'der Mann sieht der Hund');
      expect(all, [0, 3, 1, 2, 4]);
      expect(all!.toSet(), hasLength(5));
    });

    test('not where a word is missing or too many, two are others, nothing is '
        'wrong, or it is a single word', () {
      const right = 'Ich gehe heute ins Kino.';
      for (final wrong in [
        'Ich gehe ins Kino.',
        'Ich gehe heute in das Kino.',
        'Ich fahre morgen ins Kino.',
        right,
        'ich gehe heute ins kino',
        'Kino.',
        '',
      ]) {
        expect(_places(wrong, right), isNull, reason: wrong);
      }
      expect(_places('Geh!', 'Gehen!'), isNull);
    });

    test('on the live cards: the choices whose words are all there, and those '
        'with one other word', () {
      var mend = 0, other = 0;
      for (final card in fixtureStages().cards) {
        for (final step in card.exercises.whereType<ChoiceStep>()) {
          for (final wrong in step.options.skip(1)) {
            SentenceRepair.of(wrong, step.options.first) == null
                ? other++
                : mend++;
          }
        }
      }
      expect((mend, other), (40, 14));
    });
  });

  group('which word is carried', () {
    const options = ['Heute gehe ich ins Kino.', 'Heute ich gehe ins Kino.'];

    test('the one the rule is about', () {
      expect(_moved(_change(options, show: _place(1, 'gehe'))!), (
        carried: 'gehe',
        fades: '',
      ));
      // (Without a rule, the lighter of the two.)
      expect(_moved(_change(options)!), (carried: 'ich', fades: ''));
    });

    test('but only where as many others could go instead', () {
      // "gehe" and "ich" stand as they belong: it is "heute" that has to go.
      expect(
        _moved(
          _change([
            'Heute gehe ich ins Kino.',
            'Gehe ich ins Kino heute.',
          ], show: _place(1, 'gehe'))!,
        ),
        (carried: 'Heute', fades: ''),
      );
    });

    test('and not where another would leave and come in again for it', () {
      // (On a phone this wide "er" stands at the end of the first line.)
      final change = _change([
        'Er ist krank, trotzdem arbeitet er heute.',
        'Er ist krank, trotzdem er arbeitet heute.',
      ], show: _place(4, 'arbeitet'))!;
      expect(change.from!['w5']!.line, isNot(change.to['w5']!.line));
      expect(_moved(change), (carried: 'er', fades: ''));
    });

    test('what flies goes past the paper as far as the page has room there, '
        'and never further', () {
      for (final (width, scale) in [(302.0, 1.0), (232.0, 1.0), (232.0, 1.6)]) {
        final [right, wrong] = _set(
          options,
          show: _place(1, 'gehe'),
          width: width,
          scale: scale,
        );
        // (The sentence itself has no more room over it than it had.)
        expect(right.frame.words.first.rect.top, 0);
        expect(wrong.over, inInclusiveRange(10, 40));
        final change = wrong.into(right);
        expect(change.plan!.flights.single.side, -1);
        var highest = double.infinity;
        for (var i = 0; i <= 50; i++) {
          for (final f in change.poseAt(i / 50).flying) {
            if (f.tile.top < highest) highest = f.tile.top;
          }
        }
        expect(highest, lessThan(-SentencePaper.top));
        expect(highest, greaterThan(-SentencePaper.top - wrong.over));
      }
    });

    test(
      'in every sentence of the delivery something is seen to move or turn',
      () {
        var n = 0;
        for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
          for (final MapEntry(key: rule, value: items) in practiceAt(
            level,
          ).entries) {
            for (final item in items) {
              if (item.step case final ChoiceStep step) {
                for (var wrong = 1; wrong < step.options.length; wrong++) {
                  final change = _change(
                    step.options,
                    wrong: wrong,
                    show: step.show?.under(rule),
                  );
                  if (change == null) continue;
                  n++;
                  final (:carried, :fades) = _moved(change);
                  final turns = change.to.words.any(
                    (w) => change.from![w.id]!.text != w.text,
                  );
                  expect(
                    carried.isNotEmpty || fades.isNotEmpty || turns,
                    isTrue,
                    reason: step.options[wrong],
                  );
                }
              }
            }
          }
        }
        expect(n, greaterThan(110));
      },
      skip: skipped,
    );
  });

  group('what a line ends in', () {
    test('at an accusative in an arrow, at a dative in a point', () {
      for (final (rule, reason, end) in [
        ('case.accusative', 'Akkusativ: der Hund, den Hund', LineEnd.arrow),
        ('case.accusative', '', LineEnd.arrow),
        ('case.accusative_preposition', 'für + Akkusativ', LineEnd.arrow),
        ('phrase.es_gibt', 'es gibt + Akkusativ', LineEnd.arrow),
        ('phrase.es_gibt', 'Immer: es gibt', LineEnd.arrow),
        ('case.dative_preposition', 'mit + Dativ', LineEnd.point),
        ('case.dative_verb', 'helfen + Dativ', LineEnd.point),
        ('case.dative_verb', '', LineEnd.point),
        // These have both: what is said names it.
        ('case.pronoun', 'Akkusativ: ich, mich', LineEnd.arrow),
        ('case.pronoun', 'Dativ: ich, mir', LineEnd.point),
        ('case.pronoun', '', LineEnd.none),
        ('case.two_way_preposition', 'Wohin? + Akkusativ', LineEnd.arrow),
        ('case.two_way_preposition', 'Wo? + Dativ', LineEnd.point),
        ('preposition.verb', 'warten auf + Akkusativ', LineEnd.arrow),
        ('preposition.verb', 'fahren mit + Dativ', LineEnd.point),
        ('preposition.verb', 'warten auf', LineEnd.none),
      ]) {
        expect(LineEnd.of(rule, reason), end, reason: '$rule, "$reason"');
      }
    });

    test('at any other word in nothing, whatever is said about it', () {
      for (final (rule, reason) in [
        ('conjugation.ending', 'gehen: er geht'),
        ('adjective.ending', 'der Dativ: dem kleinen Hund'),
        ('gender.noun', 'die Schwester'),
        ('article.dieser', 'Akkusativ: diesen'),
        ('reflexive.pronoun', 'ich, mich'),
      ]) {
        expect(LineEnd.of(rule, reason), LineEnd.none, reason: rule);
      }
    });

    test('where no rule is known, what is said decides', () {
      expect(LineEnd.of(null, 'mit + Dativ'), LineEnd.point);
      expect(LineEnd.of(null, 'Akkusativ: den'), LineEnd.arrow);
      expect(LineEnd.of(null, 'er geht'), LineEnd.none);
    });

    test('on the live stage: the rules of the cases have one, no other', () {
      final ends = <LineEnd, Set<String>>{};
      for (final card in fixtureStages().cards) {
        for (final frame in card.scene!.frames) {
          if (frame.show?.sign != RuleSign.link) continue;
          (ends[frame.under(card.key).show!.end] ??= {}).add(card.key);
        }
      }
      const cases = {
        'case.accusative',
        'case.accusative_preposition',
        'phrase.es_gibt',
        'case.dative_preposition',
        'case.dative_verb',
        'case.pronoun',
        'case.two_way_preposition',
        'preposition.verb',
      };
      expect(ends[LineEnd.arrow]!.difference(cases), isEmpty);
      expect(ends[LineEnd.point]!.difference(cases), isEmpty);
      expect(ends[LineEnd.none]!.intersection(cases), isEmpty);
      expect(ends[LineEnd.none], contains('pronoun.subject'));
    });
  });
}
