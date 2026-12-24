// "Wortbau" (2026-12-23): a word out of its parts. Which part goes where, which
// parts are offered beside the right ones, what a wrong one says, and which
// words aren't built.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/forms.dart';
import 'package:german_tutor_mobile/grammar/round_line.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';

import 'word_ask.dart';
import 'word_parts_fits.dart';

/// Everything that can be built on the live cards, and beside it every word a
/// wrong part would make. Read one by one (2026-12-23): none of them fits its
/// sentence. A card that is changed belongs here again, read again.
const _live = {
  'adjective.ending': [
    'neue s = neues | neuer neuen',
    'schwarze n = schwarzen | schwarzer schwarzes',
    'jung e = junge | jungen junger',
    'kleine n = kleinen | kleiner kleines',
  ],
  'article.dieser': [
    'Diese s = Dieses | Dieser Diesen',
    'Welch er = Welcher | Welches Welche',
    'jede n = jeden | jeder jedes',
    'dies e = diese | dieser dieses',
  ],
  'case.accusative': ['ein en = einen | eine einer'],
  'case.dative_preposition': ['mein er = meiner | meine meinen'],
  'case.dative_verb': ['mein em = meinem | meinen meiner'],
  'comparison.form': [
    'schnell er = schneller | schnellsten schnelle',
    'kalt ¨ esten = kältesten | kälter kalter kälteste kalteste',
  ],
  'conjugation.ending': [
    'komm st = kommst | komme kommt',
    'koch en = kochen | kocht kochst',
    'arbeite t = arbeitet | arbeiten arbeitest',
    'trink e = trinke | trinkst trinkt',
  ],
  'conjugation.imperative': [
    'Wart en = Warten | Wartet Warte',
    'komm t = kommt | kommst komme',
  ],
  'conjugation.stem_change': [
    'esst i = isst | ässt iesst',
    // ("Sprächst" is a form of the verb, but not one that is asked for: the
    // three changes German has are what is chosen from.)
    'Sprechst i = Sprichst | Sprächst Spriechst',
    'lest ie = liest | läst list',
    'fahrst ä = fährst | fihrst fiehrst',
  ],
  'phrase.es_gibt': ['ein en = einen | einem einer'],
  'plural.noun': [
    'Apfel ¨ = Äpfel | Äpfels Apfels Äpfeln Apfeln',
    'Kind er = Kinder | Kinds Kinden',
    'Auto s = Autos | Autoen Autoer',
  ],
  'tense.modal_past': [
    'muss te = musste | musst mussten',
    'konn te = konnte | konnten konntet',
    'woll ten = wollten | wollen wollte',
    'Durf tet = Durftet | Durft Durfte',
  ],
  'tense.participle': [
    'schlaf ge en = geschlafen | geschlaft',
    'ein·kauf ge t = eingekauft | geeinkauft eingekaufen',
    'telefonier t = telefoniert | getelefoniert telefonieren',
  ],
};

/// What [tile] makes at its trap, with the rest right: with the vowel changed,
/// and without.
Set<String> _wrong(WordParts ask, PartTile tile) => {
  for (final changed in [true, false])
    ask.made({
      for (final MapEntry(:key, :value) in ask.parts.entries)
        if (key != tile.home && (changed || key != PartPlace.vowel)) key: value,
      tile.trap!: tile.text,
    }),
};

/// "ein·kauf ge t = eingekauft | geeinkauft eingekaufen".
String _written(WordParts ask) {
  final WordParts(:stem, :split) = ask;
  return [
    split == null
        ? stem
        : '${stem.substring(0, split)}·${stem.substring(split)}',
    ...ask.parts.values,
    '=',
    ask.word,
    '|',
    for (final tile in ask.tiles)
      if (tile.trap != null) ..._wrong(ask, tile),
  ].join(' ');
}

void main() {
  /// The tiles of [ask], each with where it goes: "ge between front".
  List<String> tiles(WordParts? ask) => [
    for (final PartTile(:text, :home, :trap) in ask!.tiles)
      [text, home?.name ?? '-', ?trap?.name].join(' '),
  ];

  group('a word and its parts', () {
    test('an ending', () {
      final ask = wordOf('plural.noun', 'Wir haben zwei ___.', 'Kind[er]', [
        'Kinds',
        'Kinden',
      ])!;
      expect((ask.stem, ask.word), ('Kind', 'Kinder'));
      expect((ask.split, ask.vowel), (null, null));
      expect(tiles(ask), ['er end', 's - end', 'en - end']);
    });

    test(
      'something between the halves of a verb, which can be put in front',
      () {
        final ask = wordOf(
          'tense.participle',
          'Wir haben schon Brot ___.',
          'ein[ge]kauf[t]',
          ['geeinkauft', 'einkauft'],
        )!;
        expect((ask.stem, ask.split, ask.vowel), ('einkauf', 3, null));
        expect(tiles(ask), ['ge between front', 't end', 'en - end']);
      },
    );

    test('two dots', () {
      final ask = wordOf('plural.noun', 'Ich kaufe drei ___.', '[Ä]pfel', [
        'Apfels',
        'Apfeln',
      ])!;
      expect((ask.stem, ask.vowel), ('Apfel', 0));
      expect(tiles(ask), ['¨ vowel', 's - end', 'n - end']);
    });

    test('two dots, and an ending', () {
      final ask = wordOf('plural.noun', 'Ich lese zwei ___.', 'B[ü]ch[er]', [
        'Buchs',
        'Bucher',
      ])!;
      expect((ask.stem, ask.vowel), ('Buch', 1));
      // (Not "en": "Buchen" are beeches.)
      expect(tiles(ask), ['¨ vowel', 'er end', 's - end', 'e - end']);
    });

    test('a verb\'s own vowel, and the two other changes there are', () {
      final ask = wordOf(
        'conjugation.stem_change',
        '___ du gut Deutsch?',
        'Spr[i]chst',
        ['Sprechst', 'Spricht'],
      )!;
      expect((ask.stem, ask.vowel), ('Sprechst', 3));
      expect(tiles(ask), ['i vowel', 'ä - vowel', 'ie - vowel']);
      final reads = wordOf(
        'conjugation.stem_change',
        'Er ___ ein Buch.',
        'l[ie]st',
        ['lest', 'lese'],
      )!;
      expect(reads.stem, 'lest');
      expect(tiles(reads), ['ie vowel', 'ä - vowel', 'i - vowel']);
      final drives = wordOf(
        'conjugation.stem_change',
        'Du ___ zu schnell.',
        'f[ä]hrst',
        ['fahrst', 'fährt'],
      )!;
      expect(drives.stem, 'fahrst');
      expect(tiles(drives), ['ä vowel', 'i - vowel', 'ie - vowel']);
    });

    test('a "ge" in front, and one that is too many', () {
      expect(
        tiles(
          wordOf('tense.participle', 'Er hat bis zehn ___.', '[ge]schlaf[en]', [
            'schlafen',
            'geschlaft',
          ]),
        ),
        ['ge front', 'en end', 't - end'],
      );
      expect(
        tiles(
          wordOf('tense.participle', 'Er hat lange ___.', 'telefonier[t]', [
            'getelefoniert',
            'telefonieren',
          ]),
        ),
        ['t end', 'ge - front', 'en - end'],
      );
    });

    test('with its parts on it the word grows, capital letter and all', () {
      final ask = wordOf('plural.noun', 'Ich kaufe drei ___.', '[Ä]pfel', [
        'Apfels',
        'Apfeln',
      ])!;
      expect(ask.made(const {}), 'Apfel');
      expect(ask.made(ask.parts), 'Äpfel');
      expect(
        ask.made(const {PartPlace.vowel: PartTile.dots, PartPlace.end: 's'}),
        'Äpfels',
      );
      expect(WordParts.changed('u', PartTile.dots), 'ü');
      expect(WordParts.changed('O', PartTile.dots), 'Ö');
      expect(WordParts.changed('E', 'i'), 'I');
      expect(WordParts.changed('E', 'ie'), 'Ie');
      expect(WordParts.changed('e', 'ie'), 'ie');
    });
  });

  group('on the live cards', () {
    final cards =
        (jsonDecode(File('test/pieces/grammar_v2.json').readAsStringSync())
                as Map<String, dynamic>)['cards']
            as List;
    final asked = <String, List<(WordParts, RoundLine)>>{};
    for (final card in cards.cast<Map<String, dynamic>>()) {
      final rule = card['key'] as String;
      for (final e in card['exercises'] as List) {
        final step = Pieces.parse(e as Map<String, dynamic>);
        if (WordParts.of(step, rule: rule) case final ask?) {
          (asked[rule] ??= []).add((ask, RoundLine.of(step: step, rule: rule)));
        }
      }
    }
    final all = asked.values.expand((asks) => asks);

    test('34 exercises of 13 rules can be asked so, and every word that a '
        'wrong part makes has been read', () {
      expect({
        for (final MapEntry(:key, :value) in asked.entries)
          key: [for (final (ask, _) in value) _written(ask)],
      }, _live);
      expect((all.length, asked.length), (34, 13));
    });

    test('the stem and the right parts are exactly the right word', () {
      for (final (ask, line) in all) {
        expect(ask.made(ask.parts), ask.word);
        expect(ask.full, line.text);
        expect(ask.en, line.en);
        expect(ask.show!.de, line.show!.de);
        expect({
          for (final tile in ask.tiles) ?tile.home: tile.text,
        }, ask.parts);
        expect(ask.stem.length, greaterThanOrEqualTo(3));
      }
    });

    test('three to five tiles, none of them twice, and one at least is '
        'wrong, somewhere where it can be put', () {
      for (final (ask, _) in all) {
        final texts = [for (final tile in ask.tiles) tile.text];
        expect(texts.length, inInclusiveRange(3, 5), reason: ask.word);
        expect(texts.toSet(), hasLength(texts.length), reason: ask.word);
        for (final tile in ask.tiles) {
          expect(tile.places, isNotEmpty, reason: '${ask.word} ${tile.text}');
          expect(tile.home, isNot(tile.trap));
        }
        final wrong = ask.tiles.where((tile) => tile.trap != null);
        expect(wrong, isNotEmpty, reason: ask.word);
        for (final tile in wrong) {
          expect(_wrong(ask, tile), isNot(contains(ask.word)));
        }
      }
    });

    testWidgets(
      'all of them fit a small phone at large text',
      (tester) => everyWordFits(tester, all.map((one) => one.$1), help: true),
    );
  });

  group('what is asked', () {
    test('for a noun the plural, by the word that its rule names', () {
      final ask = wordOf('plural.noun', 'Wir haben zwei ___.', 'Kind[er]', [
        'Kinds',
        'Kinden',
      ], de: 'das Kind, die Kinder')!;
      expect(ask.singular, 'Kind');
      expect(ask.asks, 'Bau den Plural von „Kind“.');
      expect(ask.asksEn, 'Build the plural of “Kind”.');
    });

    test('else the word', () {
      for (final ask in [
        wordOf('plural.noun', 'Wir haben zwei ___.', 'Kind[er]', [
          'Kinds',
          'Kinden',
        ], de: 'viele: -er'),
        wordOf('conjugation.ending', 'Woher ___ du?', 'komm[st]', [
          'komme',
          'kommt',
        ]),
      ]) {
        expect(ask!.singular, isNull);
        expect(ask.asks, 'Bau das Wort.');
        expect(ask.asksEn, 'Build the word.');
      }
    });
  });

  group('parts from other words of the rule', () {
    List<String> wrongOf(WordParts? ask) => [
      for (final tile in ask!.tiles)
        if (tile.home == null) tile.text,
    ];

    test('never one that makes a word with a meaning of its own', () {
      List<String> plural(String word, List<String> others) =>
          wrongOf(wordOf('plural.noun', 'Hier sind viele ___.', word, others));
      expect(plural('B[ü]ch[er]', ['Bucher', 'Büche']), isNot(contains('en')));
      expect(plural('Bus[se]', ['Buse', 'Busser']), isNot(contains('en')));
      expect(plural('N[ä]cht[e]', ['Nachte', 'Nächter']), ['er', 'en']);
      // (Of two plurals the other one is as right.)
      expect(
        wordOf('plural.noun', 'Hier sind viele ___.', 'W[ö]rt[er]', ['Worter']),
        isNull,
      );
    });

    test('an article is only taken from another gender, and not where the '
        'noun can be several', () {
      WordParts? article(String sentence) =>
          wordOf('case.accusative', sentence, 'dein[en]', ['dein']);
      expect(wrongOf(article('Siehst du ___ Hund?')), ['er', 'e']);
      // "Siehst du deine Löffel?" is right, too: they can be several. Then too
      // few parts are certain.
      expect(article('Siehst du ___ Löffel?'), isNull);
    });

    test('nor a participle that people say, too', () {
      expect(
        wordOf('tense.participle', 'Hast du die Suppe ___?', '[ge]salz[en]', [
          'salzen',
        ]),
        isNull,
      );
    });
  });

  group('what isn\'t built:', () {
    void none(String rule, String sentence, String word, List<String> others) =>
        expect(wordOf(rule, sentence, word, others), isNull, reason: word);

    test('an article, a pronoun: "d" is no stem', () {
      none('case.dative_preposition', 'Ich fahre mit ___ Bus.', 'd[em]', [
        'den',
        'der',
      ]);
      none('case.pronoun', 'Er sieht ___ nicht.', 'mi[ch]', ['mir', 'ich']);
      none('plural.noun', 'Ich koche zwei ___.', 'Ei[er]', ['Eis', 'Eien']);
    });

    test('a word beside others that are no forms of it', () {
      none('article.possessive', 'Anna sucht ___ Tasche.', 'ihr[e]', [
        'seine',
        'mein',
      ]);
      none('case.accusative', 'Ich habe ___ Zeit.', 'kein[e]', [
        'nicht',
        'kein',
      ]);
      none('time.clock_date', 'Heute ist der ___ Mai.', 'dritt[e]', [
        'drei',
        'dreite',
      ]);
    });

    test('one that is lit from end to end, or not at all', () {
      none('conjugation.ending', 'Ich ___ hier.', '[wohne]', [
        'wohnst',
        'wohnt',
      ]);
      none('conjugation.ending', 'Ich ___ hier.', 'wohne', ['wohnst', 'wohnt']);
    });

    test('one whose lit letters are no part that goes on it', () {
      none('tense.participle', 'Ich habe Oma ___.', '[be]such[t]', [
        'gebesucht',
        'besuchen',
      ]);
      none('conjugation.stem_change', 'Du ___ den Bus.', 'n[im]mst', [
        'nehmst',
        'nimmt',
      ]);
    });

    test('nor a present whose other vowel makes a past', () {
      // "Du schliefst lange" is right; "er schlieft" is nobody's.
      none('conjugation.stem_change', 'Du ___ lange.', 'schl[ä]fst', [
        'schlafst',
        'schläft',
      ]);
      expect(
        wordOf('conjugation.stem_change', 'Er ___ lange.', 'schl[ä]ft', [
          'schlaft',
          'schläfst',
        ]),
        isNotNull,
      );
    });

    test('nor what is no gap, or stands in none', () {
      expect(
        WordParts.of(
          Pieces.parse(const {
            'type': 'article',
            'noun': 'Schwester',
            'article': 'die',
            'en': 'the sister',
          }),
          rule: 'gender.noun',
        ),
        isNull,
      );
      // (The letters it lights are another word's.)
      final elsewhere = Pieces.parse(const {
        'type': 'gap',
        'sentence': 'Ich fahre mit meinem ___.',
        'options': ['Bus', 'Zug'],
        'en': 'I’m taking my bus.',
        'show': {
          'sign': 'light',
          'words': [
            {'at': 3, 'word': 'mein[em]'},
          ],
          'de': 'mit + Dativ',
          'en': 'mit takes the dative',
        },
      });
      expect(WordParts.of(elsewhere, rule: 'case.dative_preposition'), isNull);
    });
  });

  group('why a part is wrong', () {
    String? why(WordParts ask, String part, {bool dotted = false}) => ask
        .whyNot(
          ask.tiles.firstWhere((tile) => tile.text == part),
          dotted ? const {PartPlace.vowel: PartTile.dots} : const {},
        )
        ?.de;

    test('is said of the word as it stands there: "Baumen" is no word, and '
        '"Bäumen" is one', () {
      final ask = wordOf('plural.noun', 'Hier stehen drei ___.', 'B[ä]um[e]', [
        'Baumen',
        'Baums',
      ], de: 'der Baum, die Bäume')!;
      expect(why(ask, 'en'), '„Baumen“ gibt es nicht.');
      expect(why(ask, 'en', dotted: true), isNull);
    });

    test('of a "ge", where its rule says where it goes', () {
      WordParts ask(String de) => wordOf(
        'tense.participle',
        'Wir haben schon Brot ___.',
        'ein[ge]kauf[t]',
        ['geeinkauft', 'einkauft'],
        de: de,
      )!;
      expect(
        why(ask('einkaufen: ge- steht in der Mitte.'), 'ge'),
        'Das ge- steht hier nicht am Anfang.',
      );
      expect(why(ask('einkaufen: eingekauft'), 'ge'), isNull);
      expect(why(ask('Die Regel'), 'en'), 'Das Partizip endet hier auf -t.');
    });

    test('and nothing of a vowel that makes no form at all', () {
      final ask = wordOf(
        'conjugation.stem_change',
        '___ du gut Deutsch?',
        'Spr[i]chst',
        ['Sprechst', 'Spricht'],
      )!;
      expect(why(ask, 'ie'), isNull);
      expect(why(ask, 'ä'), isNull);
    });
  });

  group('the words behind it:', () {
    test('a noun with a wrong ending is no plural, unless it is a word of its '
        'own or the noun has two', () {
      expect(Nouns.isNoPlural('Kinden', 'Kind'), isTrue);
      expect(Nouns.isNoPlural('Buchen', 'Buch'), isFalse);
      expect(Nouns.isNoPlural('Kochbuchen', 'Kochbuch'), isFalse);
      expect(Nouns.isNoPlural('Worte', 'Wort'), isFalse);
      expect(Nouns.isNoPlural('Schlagworte', 'Schlagwort'), isFalse);
    });

    test('the vowel that makes a past out of a present', () {
      expect(Verbs.pastVowel('schlafen'), 'ie');
      expect(Verbs.pastVowel('gefallen'), isNull);
      expect(Verbs.pastVowel('behalten'), 'ie');
      expect(Verbs.pastVowel('fahren'), isNull);
    });

    test('"sprechst" and "schlafst" are nobody\'s forms', () {
      expect(Verbs.formOf('sprechst', 'sprechen'), isNull);
      expect(Verbs.formOf('schlafst', 'schlafen'), isNull);
      expect(Verbs.formOf('sprichst', 'sprechen')!.persons, {Person.du});
      expect(Verbs.formOf('kommst', 'kommen')!.persons, {Person.du});
      expect(Verbs.formOf('arbeitest', 'arbeiten')!.persons, {Person.du});
    });
  });
}
