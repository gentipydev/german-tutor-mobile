// The page of the rules (2026-12-24): each live rule's group and its smallest
// example, read from its scene; and the four marks of a rule.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';

import 'fake_grammar.dart';

/// What each rule shows, with what lights in brackets, by its group.
const shows = {
  RuleGroup.verbs: {
    'conjugation.sein_haben': 'Ich [bin]',
    'conjugation.ending': 'Du wohn[st]',
    'conjugation.stem_change': 'Du f[ä]hrst',
    'conjugation.modal': 'Ich [kann]',
    'conjugation.imperative': '[Komm] … mit',
    'separable.prefix': '[rufe] … [an]',
    'reflexive.pronoun': 'freue [mich]',
  },
  RuleGroup.tenses: {
    'tense.war_hatte': '[Gestern] [war]',
    'tense.perfekt_auxiliary': '[bin] · [habe]',
    'tense.participle': '[ge]mach[t]',
    'tense.choice': '[Gestern] [habe]',
    'tense.modal_past': 'Ich k[o]nn[te]',
  },
  RuleGroup.nouns: {
    'pronoun.subject': '[Max] … [Er]',
    'gender.noun': '[Der] · [Die] · [Das]',
    'plural.noun': 'zwei Kind[er]',
    'article.missing_or_extra': '[einen] Hund',
    'negation.nicht_kein': '[k]ein Auto',
    'article.possessive': '[mein] Bruder',
    'comparison.form': 'gr[ö]ß[er] als',
    'adjective.ending': 'neue[r] Tisch',
    'article.dieser': 'Dies[er] Tisch',
  },
  RuleGroup.cases: {
    'case.accusative': 'de[n] Hund',
    'case.dative_preposition': '[mit] de[m]',
    'phrase.es_gibt': '[gibt] es',
    'case.pronoun': 'mi[ch] · mi[r]',
    'case.two_way_preposition': '[in] d[ie] · [in] d[er]',
    'case.accusative_preposition': '[für] de[n]',
    'case.dative_verb': '[helfe] di[r]',
    'preposition.verb': '[warte] [auf]',
  },
  RuleGroup.order: {
    'question.word': '[Wer] · [Wann]',
    'word_order.question': '[Kommst] du',
    'word_order.second_verb_end': '[will] … [lernen]',
    'word_order.verb_second': 'Heute [gehe]',
    'connector.main': '[aber] [ich] [bin]',
    'negation.nicht_position': '[nicht] [müde]',
    'word_order.verb_final': 'weil … [bin]',
    'connector.adverb': '[deshalb] [bleibe]',
  },
  RuleGroup.words: {
    'word_choice.other': '[Termin]',
    'phrase.polite_request': '[hätte] [gern]',
    'preposition.choice': '[am] Montag',
    'time.clock_date': '[halb] [neun]',
    'word_choice.false_friend': '[Chef]',
  },
};

void main() {
  final cards = fixtureStages().cards;

  test('every live rule is in exactly one group, and the page knows no rule '
      'that isn\'t live', () {
    final live = {for (final card in cards) card.key};
    expect(live, hasLength(42));
    expect(RuleGroup.known.toSet(), live);
    final listed = [for (final rules in shows.values) ...rules.keys];
    expect(listed, hasLength(42));
    expect(listed.toSet(), live);
    for (final MapEntry(key: group, value: rules) in shows.entries) {
      for (final rule in rules.keys) {
        expect(RuleGroup.of(rule), group, reason: rule);
      }
    }
  });

  test('every live rule has its words, and they are in its scene: the word '
      'at that place of that state, lit as the scene lights it', () {
    for (final card in cards) {
      final scene = card.scene!, glimpse = RuleGlimpse.of(card.key, scene);
      expect(glimpse, isNotNull, reason: card.key);
      expect(RuleGlimpse.knows(card.key), isTrue, reason: card.key);
      expect(glimpse!.words.length, inInclusiveRange(1, 4), reason: card.key);
      for (final word in glimpse.words) {
        final frame = scene.frames[word.state];
        final there = bareWord(sentenceWords(frame.text)[word.place]);
        expect(word.text, there, reason: card.key);
        final shown = frame.show?.words
            .where((w) => w.at == word.place)
            .firstOrNull;
        // (What lights is the scene's, or nothing: never something else.)
        if (word.lit.isNotEmpty) {
          expect(word.lit, shown!.lit, reason: card.key);
          expect(word.article, shown.article, reason: card.key);
        }
        for (final range in word.lit) {
          expect(range.from, lessThan(range.to), reason: card.key);
          expect(range.to, lessThanOrEqualTo(word.text.length));
        }
      }
      // The stage opens at a state the scene has, with these words in it.
      expect(glimpse.state, lessThan(scene.frames.length));
      expect(glimpse.places, isNotEmpty);
    }
  });

  test('what each of the 42 shows', () {
    final all = {for (final rules in shows.values) ...rules};
    for (final card in cards) {
      expect(
        RuleGlimpse.of(card.key, card.scene)!.written,
        all[card.key],
        reason: card.key,
      );
    }
  });

  test('where part of a word lights, whole words beside it don\'t; at a '
      'line both ends do', () {
    RuleGlimpse of(String rule) =>
        RuleGlimpse.of(rule, cards.firstWhere((c) => c.key == rule).scene)!;
    // The scene lights "Du" as well: here only the ending.
    final ending = of('conjugation.ending');
    expect(ending.words.first.text, 'Du');
    expect(ending.words.first.lit, isEmpty);
    expect(ending.words.last.litPart, isTrue);
    // A line from "mit" to "dem": the whole word, and the ending.
    final dative = of('case.dative_preposition');
    expect(dative.words.first.lit, [(from: 0, to: 3)]);
    expect(dative.words.last.litPart, isTrue);
    // Only whole words: they all stay lit.
    expect(
      of('phrase.polite_request').words.every((w) => w.lit.isNotEmpty),
      isTrue,
    );
    // An article has its colour.
    expect(of('gender.noun').words.map((w) => w.article), [
      'der',
      'die',
      'das',
    ]);
  });

  test('what stands between the words, and how they are said', () {
    RuleGlimpse of(String rule) =>
        RuleGlimpse.of(rule, cards.firstWhere((c) => c.key == rule).scene)!;
    expect(of('conjugation.ending').spoken, 'Du wohnst');
    expect(of('separable.prefix').spoken, 'rufe, an');
    expect(of('tense.perfekt_auxiliary').spoken, 'bin, habe');
    expect(of('separable.prefix').betweenAt(1), '…');
    expect(of('tense.perfekt_auxiliary').betweenAt(1), '·');
    expect(of('conjugation.ending').betweenAt(1), isNull);
    // Two words of each of two states.
    final twoWay = of('case.two_way_preposition');
    expect(
      [for (var i = 0; i < 4; i++) twoWay.betweenAt(i)],
      [null, null, '·', null],
    );
    // The stage opens at the first word's state, with its words.
    expect(twoWay.state, 0);
    expect(twoWay.places, {2, 3});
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

    test('shows the words of its scene\'s first sign', () {
      final glimpse = RuleGlimpse.of('something.new', scene)!;
      expect(RuleGlimpse.knows('something.new'), isFalse);
      expect(glimpse.state, 1);
      // (In the sentence's order; and the light rule holds here too.)
      expect(glimpse.written, 'ganz n[eu]');
    });

    test('so does one whose entry the scene no longer has the words for', () {
      // ("conjugation.ending" reads state 1, places 0 and 1.)
      final short = RuleScene(
        frames: [
          SceneFrame.of(
            'Ja.',
            show: const RuleShow(
              sign: RuleSign.light,
              words: [ShownWord(at: 0, word: 'Ja')],
              de: 'x',
              en: 'x',
            ),
          ),
          SceneFrame.of('Nein.'),
        ],
      );
      expect(RuleGlimpse.of('conjugation.ending', short)!.written, '[Ja]');
    });

    test('has none without a scene, or a scene without a sign', () {
      expect(RuleGlimpse.of('something.new', null), isNull);
      expect(
        RuleGlimpse.of(
          'something.new',
          RuleScene(frames: [SceneFrame.of('Ja.'), SceneFrame.of('Nein.')]),
        ),
        isNull,
      );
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

  group('the four marks', () {
    RuleStanding of(RuleStage stage, {String lately = '', int right = 0}) =>
        RuleStanding.of(
          RulePractice(
            stage: stage,
            lately: lately,
            right: right,
            wrong: '0'.allMatches(lately).length,
          ),
        );
    List<double> marks(RuleStanding s) => [
      for (var i = 0; i < 4; i++) s.markAt(i),
    ];

    test('nothing practised: all pale', () {
      final s = RuleStanding.of(RulePractice.none);
      expect(s, RuleStanding.none);
      expect(s.unmet, isTrue);
      expect(marks(s), [0, 0, 0, 0]);
      expect((s.de, s.en), ('noch nicht geübt', 'not practised yet'));
    });

    test('the ways behind it are full, the one it is at is half strong', () {
      for (final (stage, full, de, en) in [
        (RuleStage.choose, [0.5, 0.0, 0.0, 0.0], 'wählen', 'choose'),
        (RuleStage.build, [1.0, 0.5, 0.0, 0.0], 'bauen', 'build'),
        (RuleStage.write, [1.0, 1.0, 0.5, 0.0], 'schreiben', 'write'),
      ]) {
        final s = of(stage, lately: '11', right: 2);
        expect(marks(s), full, reason: '$stage');
        expect((s.de, s.en, s.sits, s.unmet), (de, en, false, false));
      }
    });

    test('it sits once it is asked the last way and doesn\'t go wrong: all '
        'four full', () {
      final s = of(RuleStage.say, lately: '1111', right: 4);
      expect(s.sits, isTrue);
      expect(marks(s), [1, 1, 1, 1]);
      expect((s.de, s.en), ('sitzt', 'mastered'));
    });

    test('at the last way but in trouble, it doesn\'t sit', () {
      final s = of(RuleStage.say, lately: '1110', right: 3);
      expect(s.sits, isFalse);
      expect(marks(s), [1, 1, 1, 0.5]);
      expect(s.de, 'sagen');
      // Two of the last five wrong is trouble too.
      expect(of(RuleStage.say, lately: '01011', right: 3).sits, isFalse);
    });
  });
}
