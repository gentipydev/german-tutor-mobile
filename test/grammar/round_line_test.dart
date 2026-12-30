// What is left of each kind of exercise once its round is over (2026-12-23).
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/round_line.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';

import '../exercise/exercise_kinds.dart';

RoundLine lineOf(Map<String, Object?> data, {String rule = 'any.rule'}) =>
    RoundLine.of(step: Pieces.parse(data), rule: rule);

Map<String, Object?> dataOf(String kind) =>
    kinds.firstWhere((k) => k.name == kind).step!;

void main() {
  test('a sentence stands as it is right, with what it means and its sign', () {
    for (final (kind, text, en, de) in [
      (
        'gap',
        'Ich fahre mit dem Bus zur Arbeit.',
        'I take the bus to work.',
        'mit + Dativ',
      ),
      (
        'build',
        'Meine Schwester kann schon gut schwimmen.',
        'My sister can already swim well.',
        'Der Infinitiv steht am Ende.',
      ),
      (
        'choice',
        'Heute gehe ich ins Kino.',
        'Today I’m going to the cinema.',
        'Das Verb steht auf Position 2.',
      ),
      (
        'change',
        'Heute trinke ich Tee.',
        'Today I’m having tea.',
        'Das Verb steht auf Position 2.',
      ),
    ]) {
      final line = lineOf(dataOf(kind));
      expect((line.text, line.en, line.show?.de), (text, en, de), reason: kind);
      expect(line.table, isEmpty, reason: kind);
      expect((line.opens, line.signed), (true, false), reason: kind);
      // (Its words are found where the sign counts them.)
      final words = sentenceWords(line.text);
      for (final word in line.show!.words) {
        final shown = word.word.replaceAll(RegExp(r'[\[\]]'), '');
        expect(bareWord(words[word.at]), shown, reason: kind);
      }
    }
  });

  test('a noun has its colour from the start, and nothing more to show', () {
    final line = lineOf(dataOf('article'));
    expect((line.text, line.en), ('die Schwester', 'the sister'));
    expect(line.show!.sign, RuleSign.article);
    expect({for (final w in line.show!.words) w.article}, {'die'});
    expect((line.opens, line.signed), (false, true));
  });

  test('a table is called by its columns, or by its word', () {
    final sort = lineOf({
      ...dataOf('sort'),
      'why': {'de': 'Nomen haben ein Genus.', 'en': 'Nouns have a gender.'},
    });
    expect(sort.text, 'der · die · das');
    expect(sort.why?.de, 'Nomen haben ein Genus.');
    expect(
      [for (final t in sort.table) (t.name, t.article, t.holds)],
      [
        ('der', 'der', 'Tisch'),
        ('die', 'die', 'Lampe'),
        ('das', 'das', 'Krankenhaus, Bett'),
      ],
    );
    // (Closed, it says which nouns they were.)
    expect(sort.words, 'Tisch, Lampe, Krankenhaus, Bett');
    final endings = lineOf(dataOf('endings'));
    expect((endings.text, endings.en), ('lernen', 'to learn'));
    expect(endings.words, isEmpty);
    expect(
      [for (final t in endings.table) '${t.name} ${t.holds}'],
      [
        'ich lerne',
        'du lernst',
        'er, sie, es lernt',
        'wir lernen',
        'ihr lernt',
        'sie, Sie lernen',
      ],
    );
    expect((sort.opens, endings.opens), (true, true));
  });

  test('of a sort that forms something, what was formed', () {
    final line = lineOf({
      'type': 'grammar.sort',
      'prompt': 'Wie heißt der Plural?',
      'en': 'What is the plural?',
      'columns': [
        {'de': '-e'},
        {'de': '-er'},
      ],
      'items': [
        {'de': 'Tag', 'en': 'day', 'then': 'Tage', 'column': 0},
        {'de': 'Kind', 'en': 'child', 'then': 'Kinder', 'column': 1},
        {'de': 'Weg', 'en': 'way', 'then': 'Wege', 'column': 0},
        {'de': 'Bild', 'en': 'picture', 'then': 'Bilder', 'column': 1},
      ],
    });
    expect(
      [for (final t in line.table) t.holds],
      ['Tage, Wege', 'Kinder, Bilder'],
    );
  });

  test('sentences that were sorted have no comma after their full stop', () {
    final line = lineOf({
      'type': 'grammar.sort',
      'prompt': 'Wo steht das Verb?',
      'en': 'Where is the verb?',
      'columns': [
        {'de': 'Position 1'},
        {'de': 'Position 2'},
      ],
      'items': [
        {'de': 'Kommst du heute?', 'en': 'Are you coming?', 'column': 0},
        {'de': 'Wann kommst du?', 'en': 'When will you come?', 'column': 1},
        {'de': 'Hast du Zeit?', 'en': 'Do you have time?', 'column': 0},
        {'de': 'Ich komme heute.', 'en': 'I’m coming today.', 'column': 1},
      ],
    });
    expect(
      [for (final t in line.table) t.holds],
      ['Kommst du heute?\nHast du Zeit?', 'Wann kommst du?\nIch komme heute.'],
    );
    expect(
      line.words,
      'Kommst du heute? Hast du Zeit? Wann kommst du? Ich komme heute.',
    );
  });

  test('asked what a sentence means: that sentence, and what was right', () {
    final line = lineOf({
      'type': 'choice',
      'prompt': '„Der Kuchen ist fast alle.“ Was heißt „alle“ hier?',
      'options': ['almost gone', 'for everybody', 'every cake'],
      'en': 'What does it mean here?',
      'show': {
        'sign': 'light',
        'words': [
          {'at': 0, 'word': 'almost'},
        ],
        'de': 'alle sein: nichts ist mehr da',
        'en': 'alle sein: to be used up',
      },
    });
    expect(line.text, 'Der Kuchen ist fast alle.');
    expect(line.en, 'almost gone');
    // (The sign counts the words of the answer, not of this sentence.)
    expect(line.show, isNull);
    expect(line.why?.de, 'alle sein: nichts ist mehr da');
    expect(line.opens, isTrue);
  });

  test('something written or said: its whole sentence', () {
    const task = RuleTask(
      kind: TaskKind.word,
      shown: 'Ich habe ___ Bruder.',
      answer: 'einen',
      full: 'Ich habe einen Bruder.',
      cue: 'ein',
      wrong: ['ein', 'eine'],
      en: 'I have a brother.',
    );
    final line = RoundLine.of(task: task, rule: 'case.accusative');
    expect(
      (line.text, line.en),
      ('Ich habe einen Bruder.', 'I have a brother.'),
    );
    expect(line.opens, isFalse);
  });
}
