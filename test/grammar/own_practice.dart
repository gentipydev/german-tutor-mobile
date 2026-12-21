// Practice of a few rules, written for the tests: enough of each to draw
// rounds and reviews from (the fixture's cards have one or two exercises).
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';

import 'fake_grammar.dart';

Map<String, dynamic> show(
  String de,
  String en, {
  String sign = 'light',
  required List<Map<String, dynamic>> words,
}) => {'sign': sign, 'words': words, 'de': de, 'en': en};

Map<String, dynamic> at(int place, String word, {String? tag}) => {
  'at': place,
  'word': word,
  'tag': ?tag,
};

PracticeItem item(
  String id,
  String type,
  Map<String, dynamic> data, {
  String level = 'A1',
}) => PracticeItem.maybe({
  ...data,
  'id': id,
  'type': type,
  'v': 1,
  'rev': 1,
  'level': level,
})!;

Map<String, dynamic> gap(
  String sentence,
  List<String> options,
  String en,
  Map<String, dynamic> show,
) => {'sentence': sentence, 'options': options, 'en': en, 'show': show};

/// "Ich habe ___ Bruder.": eight gaps of the Akkusativ, and a table.
List<PracticeItem> accusativePractice({String level = 'A1'}) => [
  for (final (i, (sentence, options, en, de, word)) in const [
    (
      'Ich habe ___ Bruder.',
      ['einen', 'ein', 'einem'],
      'I have a brother.',
      'Akkusativ: ein Bruder, einen Bruder',
      'ein[en]',
    ),
    (
      'Wir kaufen ___ Tisch.',
      ['den', 'der', 'dem'],
      'We’re buying the table.',
      'Akkusativ: der Tisch, den Tisch',
      'd[en]',
    ),
    (
      'Er sucht ___ Schlüssel.',
      ['seinen', 'sein', 'seinem'],
      'He’s looking for his key.',
      'Akkusativ: sein Schlüssel, seinen Schlüssel',
      'sein[en]',
    ),
    (
      'Sie liest ___ Buch.',
      ['ein', 'einem', 'eine'],
      'She’s reading a book.',
      'das Buch: Hier ändert sich nichts.',
      'ein',
    ),
    (
      'Ich trinke ___ Tasse Tee.',
      ['eine', 'einer', 'ein'],
      'I’m drinking a cup of tea.',
      'die Tasse: Hier ändert sich nichts.',
      'eine',
    ),
    (
      'Wir nehmen ___ Zug.',
      ['den', 'der', 'dem'],
      'We’re taking the train.',
      'Akkusativ: der Zug, den Zug',
      'd[en]',
    ),
    (
      'Du brauchst ___ Stuhl.',
      ['einen', 'ein', 'einem'],
      'You need a chair.',
      'Akkusativ: ein Stuhl, einen Stuhl',
      'ein[en]',
    ),
    (
      'Ich sehe ___ Haus.',
      ['das', 'dem', 'der'],
      'I see the house.',
      'das Haus: Hier ändert sich nichts.',
      'das',
    ),
  ].indexed)
    item(
      'test.accusative.gap.${i + 1}',
      'gap',
      gap(sentence, options, en, show(de, 'Accusative', words: [at(2, word)])),
      level: level,
    ),
  item('test.accusative.sort.1', 'grammar.sort', {
    'prompt': 'einen, ein oder eine?',
    'en': 'Which one?',
    'columns': [
      {'de': 'einen'},
      {'de': 'ein'},
    ],
    'items': [
      for (final (de, column) in const [
        ('Hund', 0),
        ('Tisch', 0),
        ('Buch', 1),
        ('Auto', 1),
      ])
        {'de': de, 'en': de, 'column': column},
    ],
  }, level: level),
];

/// The fixture's cards, those of [practice] with their own exercises.
GrammarSet practising(Map<String, List<PracticeItem>> practice) =>
    GrammarSet('own', [
      for (final card in fixtureStages().cards)
        switch (practice[card.key]) {
          final own? => card.practising(own),
          null => card,
        },
    ]);
