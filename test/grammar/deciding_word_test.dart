// "Warum?" (2026-12-23): which word decides. What is asked about a finished
// sentence, which of its words are an answer, and which sentences are left out
// because more than one word could be.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/deciding_word.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'deciding_word_fits.dart';
import 'rule_line.dart';

/// The words that are an answer; null: it isn't asked.
String? right(
  String rule,
  String sentence,
  List<String> words, {
  String de = 'Die Regel',
}) {
  final step = line(sentence, words, de: de);
  final ask = DecidingWord.of(step, rule: rule);
  if (ask == null) return null;
  expect(ask.sentence, sentence);
  expect(ask.right, contains(ask.by));
  final all = sentenceWords(sentence);
  return [for (final i in ask.right.toList()..sort()) bareWord(all[i])]
      .join(' ');
}

void main() {
  group('on the live cards', () {
    final cards =
        (jsonDecode(File('test/pieces/grammar_v2.json').readAsStringSync())
                as Map<String, dynamic>)['cards']
            as List;
    final asked = {
      for (final card in cards.cast<Map<String, dynamic>>())
        card['key'] as String: [
          for (final e in card['exercises'] as List)
            ?DecidingWord.of(
              Pieces.parse(e as Map<String, dynamic>),
              rule: card['key'] as String,
            ),
        ],
    };

    test('56 exercises of 17 rules can be asked so', () {
      expect(
        {
          for (final MapEntry(:key, :value) in asked.entries)
            if (value.isNotEmpty) key: value.length,
        },
        {
          'question.word': 4,
          'conjugation.sein_haben': 2,
          'pronoun.subject': 2,
          'conjugation.ending': 3,
          'conjugation.stem_change': 3,
          'case.accusative': 4,
          // ("mit dem Fahrrad zur Arbeit": two words ask for the dative.)
          'case.dative_preposition': 3,
          'phrase.es_gibt': 2,
          'tense.war_hatte': 3,
          'tense.choice': 3,
          'case.pronoun': 4,
          'case.dative_verb': 4,
          'case.accusative_preposition': 4,
          'preposition.verb': 4,
          'reflexive.pronoun': 3,
          'adjective.ending': 4,
          'article.dieser': 4,
        },
      );
    });

    testWidgets(
      'all of them fit a small phone at large text',
      (tester) =>
          everyOneFits(tester, asked.values.expand((asks) => asks), help: true),
    );

    test('there is one line, from a word that is an answer to one that isn\'t, '
        'and always another word to be wrong with', () {
      for (final ask in asked.values.expand((asks) => asks)) {
        final words = sentenceWords(ask.sentence);
        expect(words.length, greaterThanOrEqualTo(DecidingWord.least));
        expect(ask.right, contains(ask.by));
        expect(ask.right.intersection(ask.lit), isEmpty);
        expect(ask.right.every((i) => i >= 0 && i < words.length), isTrue);
        expect(
          ask.right.length + ask.lit.length,
          lessThan(words.length),
          reason: ask.sentence,
        );
        expect(ask.show.sign, RuleSign.link);
        expect(ask.en, isNotEmpty);
      }
    });
  });

  test('what is asked, by the rule', () {
    (String, String) asked(String rule, TopicStep step) {
      final ask = DecidingWord.of(step, rule: rule)!;
      return (ask.asks, ask.asksEn);
    }

    const dative = (
      'Welches Wort braucht hier den Dativ?',
      'Which word asks for the dative here?',
    );
    const accusative = (
      'Welches Wort braucht hier den Akkusativ?',
      'Which word asks for the accusative here?',
    );
    final helps = line('Wir helfen der Nachbarin gern.', ['helfen', 'd[er]']);
    final sees = line('Ich sehe den Turm nicht.', ['sehe', 'd[en]']);
    expect(asked('case.dative_verb', helps), dative);
    expect(asked('case.accusative', sees), accusative);
    // Of a pronoun, by the case that the rule's words name.
    TopicStep pronoun(String de) =>
        line('Ich sehe ihn heute nicht.', ['sehe', 'ih[n]'], de: de);
    expect(
      asked('case.pronoun', pronoun('sehen + Akkusativ: ihn')),
      accusative,
    );
    expect(asked('case.pronoun', pronoun('sehen + Dativ')), dative);
    expect(DecidingWord.of(pronoun('ihn'), rule: 'case.pronoun'), isNull);
    expect(
      asked(
        'conjugation.ending',
        line('Du kommst heute zu spät.', ['Du', 'komm[st]']),
      ),
      (
        'Zu welchem Wort gehört „kommst“?',
        'Which word does “kommst” belong to?',
      ),
    );
    expect(
      asked(
        'preposition.verb',
        line('Sie wartet seit Stunden auf uns.', ['wartet', 'auf']),
      ),
      ('Zu welchem Verb gehört „auf“?', 'Which verb does “auf” belong to?'),
    );
    expect(
      asked('question.word', line('Wo ist Paul? Im Garten.', ['Garten', 'Wo'])),
      ('Welches Wort ist die Antwort auf „Wo“?', 'Which word answers “Wo”?'),
    );
    // (All of the question word, though only half of it is lit.)
    expect(
      asked(
        'question.word',
        line('Wie viele Katzen habt ihr? Drei.', ['Drei', 'viele']),
      ),
      (
        'Welches Wort ist die Antwort auf „Wie viele“?',
        'Which word answers “Wie viele”?',
      ),
    );
    expect(
      asked(
        'tense.war_hatte',
        line('Damals war alles anders.', ['Damals', 'war']),
      ),
      ('Welches Wort sagt, wann?', 'Which word says when?'),
    );
  });

  group('what counts', () {
    test('a verb with its helper, with its prefix, and "es gibt"', () {
      expect(
        right('case.accusative', 'Sie hat den Ball gefunden.', [
          'gefunden',
          'd[en]',
        ]),
        'hat gefunden',
      );
      expect(
        right('case.accusative', 'Wir holen den Opa ab.', ['holen', 'd[en]']),
        'holen ab',
      );
      // (A noun is no prefix, whatever it is called.)
      expect(
        right('case.accusative', 'Siehst du den Weg?', ['Siehst', 'd[en]']),
        'Siehst',
      );
      expect(
        right('phrase.es_gibt', 'Morgen gibt es keinen Kuchen.', [
          'gibt',
          'kein[en]',
        ]),
        'gibt es',
      );
      // Not the verb that only says "want": the other one needs the case.
      expect(
        right('case.accusative', 'Ich möchte den Berg malen.', [
          'malen',
          'd[en]',
        ]),
        'malen',
      );
    });

    test('a noun with its article and what stands between them', () {
      expect(
        right('conjugation.ending', 'Mein kleiner Bruder spielt draußen.', [
          'Bruder',
          'spiel[t]',
        ]),
        'Mein kleiner Bruder',
      );
      expect(
        right('pronoun.subject', 'Wo ist die Tasse? Sie steht hier.', [
          'Tasse',
          'Sie',
        ]),
        'die Tasse steht',
      );
    });

    test('a pronoun by itself, whatever noun comes after it', () {
      expect(
        right('conjugation.ending', 'Seht ihr den Vogel?', ['ihr', 'Seh[t]']),
        'ihr',
      );
      expect(
        right('conjugation.modal', 'Mögt ihr Tee mit Milch?', ['ihr', 'Mögt']),
        'ihr',
      );
    });

    test('of an adjective or "dieser", the whole phrase', () {
      expect(
        right('adjective.ending', 'Dort steht ein alter Baum.', [
          'Baum',
          'alt[er]',
        ]),
        'ein Baum',
      );
      expect(
        right('article.dieser', 'Heute ist dieser Platz frei.', [
          'Platz',
          'dies[er]',
        ]),
        'Platz',
      );
    });

    test('of "sich", who it is, and its verb: nobody is told that this is '
        'wrong', () {
      expect(
        right('reflexive.pronoun', 'Er hat sich gestern rasiert.', [
          'Er',
          'sich',
        ]),
        'Er hat rasiert',
      );
      expect(
        right('reflexive.pronoun', 'Ich möchte mich kurz ausruhen.', [
          'Ich',
          'mich',
        ]),
        'Ich ausruhen',
      );
    });

    test('of a question, the words that belong to the answer', () {
      expect(
        right('question.word', 'Wann beginnt der Kurs? Um acht Uhr.', [
          'acht',
          'Wann',
        ]),
        'Um acht Uhr',
      );
      expect(
        right('question.word', 'Was isst du? Einen Apfel, bitte.', [
          'Apfel',
          'Was',
        ]),
        'Einen Apfel',
      );
      // All of a short answer, but not of a whole sentence.
      expect(
        right('question.word', 'Wer ruft an? Familie Berger.', [
          'Berger',
          'Wer',
        ]),
        'Familie Berger',
      );
      expect(
        right('question.word', 'Wie oft kochst du? Einmal pro Tag.', [
          'Einmal',
          'oft',
        ]),
        'Einmal pro Tag',
      );
      expect(
        right('question.word', 'Wer ist da? Hier ist Familie Berger.', [
          'Berger',
          'Wer',
        ]),
        'Berger',
      );
    });

    test('of a time, all of it', () {
      expect(
        right('tense.war_hatte', 'Vor zwei Jahren waren wir in Rom.', [
          'Jahren',
          'waren',
        ]),
        'Vor zwei Jahren',
      );
      expect(
        right('tense.choice', 'Letztes Jahr war der Sommer kurz.', [
          'Jahr',
          'war',
        ]),
        isNull,
      );
      expect(
        right('tense.war_hatte', 'Gestern Abend hatte Lisa Besuch.', [
          'Gestern',
          'hatte',
        ]),
        'Gestern Abend',
      );
      expect(
        right('tense.choice', 'Als Kind hatte ich eine Ziege.', [
          'Kind',
          'hatte',
        ]),
        'Als Kind',
      );
    });
  });

  group('left out, because it wouldn\'t be clear:', () {
    void never(String why, String rule, String sentence, List<String> words) =>
        test(why, () => expect(right(rule, sentence, words), isNull));

    never('fewer than four words', 'case.accusative', 'Ich sehe ihn.', [
      'sehe',
      'ih[n]',
    ]);
    never(
      'a second word that asks for the same case',
      'case.dative_preposition',
      'Sie geht mit dem Hund zum Arzt.',
      ['mit', 'd[em]'],
    );
    never(
      'something else in that case, which the verb asks for',
      'case.accusative_preposition',
      'Wir bauen unser neues Haus ohne einen Plan.',
      ['ohne', 'ein[en]'],
    );
    never(
      'a sign that goes from the case to its preposition',
      'case.accusative_preposition',
      'Fahr bitte nicht ohne mich!',
      ['mich', 'ohne'],
    );
    never(
      'the same word twice',
      'case.dative_preposition',
      'Sie ist zu lange zu ihm gefahren.',
      ['2:zu', 'ih[m]'],
    );
    never(
      'a verb that goes with a second one, too',
      'conjugation.modal',
      'Du kannst heute nicht mitkommen.',
      ['Du', 'kannst'],
    );
    never('and with "sein"', 'conjugation.modal', 'Man darf hier laut sein.', [
      'Man',
      'darf',
    ]);
    never(
      'a verb with its prefix at the end',
      'conjugation.ending',
      'Der Film fängt gleich an.',
      ['Film', 'fäng[t]'],
    );
    never(
      'a verb with its own "sich"',
      'conjugation.ending',
      'Ihr trefft euch vor dem Haus.',
      ['Ihr', 'treff[t]'],
    );
    never(
      'a verb with a preposition of its own',
      'conjugation.ending',
      'Hoffst du auf besseres Wetter?',
      ['du', 'Hoff[st]'],
    );
    never(
      'who "mehr als" compares it with',
      'conjugation.ending',
      'Kühe fressen viel mehr als Ziegen.',
      ['Kühe', 'fress[en]'],
    );
    never(
      'a sentence in which every word is an answer',
      'reflexive.pronoun',
      'Sie hat sich rasiert.',
      ['Sie', 'sich'],
    );
    never(
      'a line that stays within the question',
      'question.word',
      'Wie viel Geld kostet das? Zehn Euro.',
      ['Geld', 'viel'],
    );
    never(
      'somebody who is called by name',
      'pronoun.subject',
      'Guten Morgen, Herr Berger! Suchen Sie den Hut?',
      ['Suchen', 'Sie'],
    );
    never(
      'and at the very beginning',
      'pronoun.subject',
      'Jonas, wo wohnst du jetzt?',
      ['wohnst', 'du'],
    );
    never(
      '"alle" that says who as well',
      'reflexive.pronoun',
      'Wir treffen uns alle morgen.',
      ['Wir', 'uns'],
    );
    never(
      'a sign that says what one has, not who',
      'conjugation.sein_haben',
      'Haben Sie morgen Unterricht?',
      ['Unterricht', 'Haben'],
    );
    never(
      'a preposition that belongs to an adjective',
      'preposition.verb',
      'Sie ist stolz auf ihren Sohn.',
      ['stolz', 'auf'],
    );
    never(
      'an adjective after a preposition: that decides, too',
      'adjective.ending',
      'Er schreibt mit dem roten Stift.',
      ['Stift', 'rot[en]'],
    );
    never(
      'a tense where the sign doesn\'t say when',
      'tense.war_hatte',
      'Meine Freunde waren gestern in Köln.',
      ['Freunde', 'war[en]'],
    );
    never(
      'more than one word that says when',
      'tense.war_hatte',
      'Früher war ich jeden Sommer dort.',
      ['Früher', 'war'],
    );
    for (final rule in [
      'article.possessive',
      'negation.nicht_kein',
      'case.two_way_preposition',
      'phrase.polite_request',
      'time.clock_date',
      'word_order.verb_second',
    ]) {
      never('any sentence of $rule', rule, 'Ich sehe den Turm nicht.', [
        'sehe',
        'd[en]',
      ]);
    }

    test('one without a line, or without a sign', () {
      TopicStep step(Map<String, Object?>? show) => Pieces.parse({
        'type': 'gap',
        'sentence': 'Ich sehe ___ Turm nicht.',
        'options': ['den', 'der', 'dem'],
        'en': 'I can’t see the tower.',
        'show': ?show,
      });
      expect(DecidingWord.of(step(null), rule: 'case.accusative'), isNull);
      expect(
        DecidingWord.of(
          step({
            'sign': 'light',
            'words': [
              {'at': 2, 'word': 'd[en]'},
            ],
            'de': 'Akkusativ',
            'en': 'accusative',
          }),
          rule: 'case.accusative',
        ),
        isNull,
      );
    });
  });
}
