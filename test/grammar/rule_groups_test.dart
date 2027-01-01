// The page of the rules (2026-12-24): each live rule's group and its example,
// read from its scene; and how far a rule is.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';

import 'fake_grammar.dart';

void main() {
  final cards = fixtureStages().cards;

  RuleExample of(String rule) =>
      RuleExample.of(rule, cards.firstWhere((c) => c.key == rule).scene)!;

  test('the page has an entry for every live rule, and for no other', () {
    final live = {for (final card in cards) card.key};
    expect(live, hasLength(42));
    // (Four of B1 wait for approval, with the unit "Wohnen".)
    const waiting = {
      'relative.pronoun',
      'passive.werden',
      'passive.modal',
      'case.genitive_preposition',
    };
    expect(live.intersection(waiting), isEmpty);
    expect(RuleGroup.known.toSet(), {...live, ...waiting});
    for (final rule in live) {
      expect(RuleExample.knows(rule), isTrue, reason: rule);
    }
  });

  test('every live rule\'s example is a whole sentence of its scene, marked as '
      'the scene marks it, and something is marked in it', () {
    for (final card in cards) {
      final scene = card.scene!, example = of(card.key);
      final frame = scene.frames[example.state];
      expect(example.text, sentenceWords(frame.text).join(' '));
      expect(example.places, {
        for (var i = 0; i < example.words.length; i++) i,
      });
      expect(
        example.words.where((w) => w.lit.isNotEmpty),
        isNotEmpty,
        reason: card.key,
      );
      for (final word in example.words) {
        final shown = frame.show?.words
            .where((w) => w.at == word.place)
            .firstOrNull;
        // (What is marked is the scene's, or nothing: never something else.)
        if (word.lit.isNotEmpty) {
          expect(
            [for (final r in word.lit) word.text.substring(r.from, r.to)],
            [for (final r in shown!.lit) shown.bare.substring(r.from, r.to)],
            reason: card.key,
          );
        }
      }
    }
  });

  test('where part of a word is marked, whole words beside it aren\'t; at a '
      'line both ends are; the full stop never is', () {
    // (The scene marks "Du" as well: here only the ending.)
    expect(of('conjugation.ending').written, 'Du wohn[st] in Köln.');
    // A line from "rufe" to "an".
    expect(of('separable.prefix').written, 'Ich [rufe] dich morgen [an].');
    expect(of('gender.noun').state, 0);
    expect(of('conjugation.ending').state, 1);
  });

  group('a rule the page has no entry for', () {
    final scene = RuleScene(
      frames: [
        SceneFrame.of('Das ist neu.'),
        SceneFrame.of(
          'Das ist ganz neu hier.',
          show: const RuleShow(
            sign: RuleSign.light,
            words: [
              ShownWord(at: 3, word: 'n[eu]'),
              ShownWord(at: 2, word: 'ganz'),
            ],
            de: 'x',
            en: 'x',
          ),
        ),
      ],
    );

    test('has the first sentence of its scene that has a sign', () {
      final example = RuleExample.of('something.new', scene)!;
      expect(RuleExample.knows('something.new'), isFalse);
      expect(example.state, 1);
      expect(example.written, 'Das ist ganz n[eu] hier.');
    });

    test('so does one whose entry names a state the scene no longer has', () {
      // ("time.clock_date" reads state 2.)
      expect(RuleExample.of('time.clock_date', scene)!.state, 1);
    });

    test('without a sign the first sentence, unmarked; without a scene '
        'none', () {
      final plain = RuleExample.of(
        'something.new',
        RuleScene(frames: [SceneFrame.of('Ja.'), SceneFrame.of('Nein.')]),
      )!;
      expect((plain.state, plain.written), (0, 'Ja.'));
      expect(RuleExample.of('something.new', null), isNull);
    });

    test('goes by how its key begins, else to "Wörter und Wendungen"', () {
      expect(RuleGroup.of('tense.future'), RuleGroup.tenses);
      expect(RuleGroup.of('conjugation.new'), RuleGroup.verbs);
      expect(RuleGroup.of('case.genitive'), RuleGroup.cases);
      expect(RuleGroup.of('word_order.new'), RuleGroup.order);
      expect(RuleGroup.of('article.new'), RuleGroup.nouns);
      expect(RuleGroup.of('something.new'), RuleGroup.words);
      expect(RuleGroup.of(''), RuleGroup.words);
    });
  });

  test('the groups at each level, by the cards\' own levels: A1 has 26 rules '
      'in all six, A2 has 13 in five, one alone in "Verben"', () {
    Map<RuleGroup, int> at(String level) {
      final by = <RuleGroup, int>{};
      for (final card in cards.where((c) => c.level.code == level)) {
        by.update(RuleGroup.of(card.key), (n) => n + 1, ifAbsent: () => 1);
      }
      return by;
    }

    expect(at('A0').values.fold(0, (a, b) => a + b), 3);
    expect(at('A1'), {
      RuleGroup.verbs: 5,
      RuleGroup.tenses: 3,
      RuleGroup.nouns: 5,
      RuleGroup.cases: 3,
      RuleGroup.order: 5,
      RuleGroup.words: 5,
    });
    expect(at('A2'), {
      RuleGroup.verbs: 1,
      RuleGroup.tenses: 2,
      RuleGroup.nouns: 3,
      RuleGroup.cases: 5,
      RuleGroup.order: 2,
    });
  });

  group('how far a rule is', () {
    RuleStanding of(RuleStage stage, {String lately = '', int right = 0}) =>
        RuleStanding.of(
          RulePractice(
            stage: stage,
            lately: lately,
            right: right,
            wrong: '0'.allMatches(lately).length,
          ),
        );
    test('nothing practised: an empty ring', () {
      final s = RuleStanding.of(RulePractice.none);
      expect(s, RuleStanding.none);
      expect(s.unmet, isTrue);
      expect(s.share, 0);
      expect((s.de, s.en), ('noch nicht geübt', 'not practised yet'));
    });

    test('a quarter of the ring for each way behind it, half a quarter for the '
        'one it is at', () {
      for (final (stage, share, de, en) in [
        (RuleStage.choose, 0.125, 'wählen', 'choose'),
        (RuleStage.build, 0.375, 'bauen', 'build'),
        (RuleStage.write, 0.625, 'schreiben', 'write'),
      ]) {
        final s = of(stage, lately: '11', right: 2);
        expect(s.share, share, reason: '$stage');
        expect((s.de, s.en, s.sits, s.unmet), (de, en, false, false));
      }
    });

    test('it sits once it is asked the last way and doesn\'t go wrong: the '
        'ring is closed', () {
      final s = of(RuleStage.say, lately: '1111', right: 4);
      expect(s.sits, isTrue);
      expect(s.share, 1);
      expect((s.de, s.en), ('sitzt', 'mastered'));
    });

    test('at the last way but in trouble, it doesn\'t sit', () {
      final s = of(RuleStage.say, lately: '1110', right: 3);
      expect(s.sits, isFalse);
      expect(s.share, 0.875);
      expect(s.de, 'sagen');
      // Two of the last five wrong is trouble too.
      expect(of(RuleStage.say, lately: '01011', right: 3).sits, isFalse);
    });

    test(
      'a group is as far as its rules are together; closed once all sit',
      () {
        final sits = of(RuleStage.say, lately: '1111', right: 4);
        expect(RuleStanding.shareOf([sits, RuleStanding.none]), 0.5);
        expect(RuleStanding.shareOf([sits, sits]), 1);
        expect(RuleStanding.shareOf(const []), 0);
      },
    );
  });
}
