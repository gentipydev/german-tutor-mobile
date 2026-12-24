// The board of the three cases (2026-12-24): its nine cells, their sentences
// and lines, and which of them an exercise was about.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/case_board.dart';
import 'package:german_tutor_mobile/grammar/form_row.dart';
import 'package:german_tutor_mobile/grammar/forms.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';

import 'fake_grammar.dart';

const nominative = Case.nominative;
const accusative = Case.accusative, dative = Case.dative;
const dog = BoardNoun.dog, cat = BoardNoun.cat, child = BoardNoun.child;

/// The nine, written out: article, sentence, English, the letters that are not
/// as in the nominative, and why.
const nine = [
  (
    dog,
    nominative,
    'der',
    'Der Hund ist hier.',
    'The dog is here.',
    '',
    'Nominativ: der Hund.',
  ),
  (
    dog,
    accusative,
    'den',
    'Ich sehe den Hund.',
    'I see the dog.',
    'n',
    'Akkusativ: Aus der wird den.',
  ),
  (
    dog,
    dative,
    'dem',
    'Ich helfe dem Hund.',
    'I help the dog.',
    'm',
    'Dativ: Aus der wird dem.',
  ),
  (
    cat,
    nominative,
    'die',
    'Die Katze ist hier.',
    'The cat is here.',
    '',
    'Nominativ: die Katze.',
  ),
  (
    cat,
    accusative,
    'die',
    'Ich sehe die Katze.',
    'I see the cat.',
    '',
    'Akkusativ: Bei die-Wörtern ändert sich nichts.',
  ),
  (
    cat,
    dative,
    'der',
    'Ich helfe der Katze.',
    'I help the cat.',
    'er',
    'Dativ: Aus die wird der.',
  ),
  (
    child,
    nominative,
    'das',
    'Das Kind ist hier.',
    'The child is here.',
    '',
    'Nominativ: das Kind.',
  ),
  (
    child,
    accusative,
    'das',
    'Ich sehe das Kind.',
    'I see the child.',
    '',
    'Akkusativ: Bei das-Wörtern ändert sich nichts.',
  ),
  (
    child,
    dative,
    'dem',
    'Ich helfe dem Kind.',
    'I help the child.',
    'em',
    'Dativ: Aus das wird dem.',
  ),
];

void main() {
  test('all nine sentences are right for their noun and case, with their '
      'English and their reason', () {
    expect(CaseCell.all, [for (final n in nine) CaseCell(n.$1, n.$2)]);
    for (final (noun, kase, article, sentence, en, _, reason) in nine) {
      final cell = CaseCell(noun, kase);
      expect(cell.article, article, reason: '$cell');
      expect(cell.sentence, sentence);
      expect(cell.en, en);
      expect(cell.reason, reason);
      expect(cell.spoken, '${kase.de}: $article ${noun.de}');
      // The forms are those of the tables everything else reads.
      expect(
        Determiner.parse(article)!.places,
        contains((kase: kase, gender: noun.gender)),
      );
      expect(Nouns.genderOf(noun.de), noun.gender);
    }
  });

  test('the marked letters are exactly those that differ from the '
      'nominative: four of the nine forms have some', () {
    for (final (noun, kase, article, _, _, letters, _) in nine) {
      final cell = CaseCell(noun, kase), changed = cell.changed;
      final marked = changed == null
          ? ''
          : article.substring(changed.from, changed.to);
      expect(marked, letters, reason: '$cell');
      // What isn't marked stands in the nominative at the same place.
      final kept = changed == null
          ? article
          : article.substring(0, changed.from);
      expect(cell.base, startsWith(kept));
      if (marked.isNotEmpty) {
        expect(cell.base.substring(kept.length), isNot(startsWith(marked[0])));
      }
    }
    expect(CaseCell.all.where((c) => c.changed != null), hasLength(4));
    // In the accusative only "der" changes.
    expect(
      [
        for (final c in CaseCell.all)
          if (c.kase == accusative && c.changed != null) c,
      ],
      [const CaseCell(dog, accusative)],
    );
  });

  test('colour says which noun it is, the line what it does: none at a '
      'nominative, an arrow at an accusative, a point at a dative', () {
    for (final cell in CaseCell.all) {
      final frame = cell.frame, show = frame.show!;
      final article = show.words.last;
      expect(article.article, cell.noun.gender.article, reason: '$cell');
      expect(
        bareWord(sentenceWords(frame.text)[article.at]).toLowerCase(),
        cell.article,
      );
      switch (cell.kase) {
        case Case.nominative:
          expect(show.sign, RuleSign.article);
          expect(show.words, hasLength(1));
        case Case.accusative || Case.dative:
          expect(show.sign, RuleSign.link);
          expect(
            show.end,
            cell.kase == Case.accusative ? LineEnd.arrow : LineEnd.point,
          );
          // From the verb, which has no article's colour.
          expect(show.words.first.at, 1);
          expect(show.words.first.article, isNull);
      }
      // The article and its noun are the same words in all nine.
      expect(frame.indexOf('article'), greaterThanOrEqualTo(0));
      expect(frame.indexOf('noun'), frame.indexOf('article') + 1);
    }
  });

  test('"Wer sieht wen?": every word at its place, only r and n have changed '
      'theirs, and the line runs from the one who looks', () {
    final a = WhoSeesWhom.frame(turned: false);
    final b = WhoSeesWhom.frame(turned: true);
    expect(a.text, 'Der Hund sieht den Mann.');
    expect(b.text, 'Den Hund sieht der Mann.');
    List<String> but(SceneFrame f) => [
      for (final w in f.words)
        if (w.id != 'r' && w.id != 'n') w.id,
    ];
    expect(but(a), but(b));
    expect(a.indexOf('r'), b.indexOf('n'));
    expect(a.indexOf('n'), b.indexOf('r'));
    for (final (frame, looks, seen) in [(a, 0, 3), (b, 3, 0)]) {
      expect(frame.show!.words.map((w) => w.at), [looks, seen]);
      expect(frame.show!.end, LineEnd.arrow);
      // The one who looks is in the nominative.
      expect(bareWord(sentenceWords(frame.text)[looks]).toLowerCase(), 'der');
      expect(bareWord(sentenceWords(frame.text)[seen]).toLowerCase(), 'den');
    }
  });

  test('the rules stand under the case they ask for: all of the group '
      '"Fälle", each once', () {
    final live = {
      for (final card in fixtureStages().cards)
        if (RuleGroup.of(card.key) == RuleGroup.cases) card.key,
    };
    expect(CaseColumn.rules.toSet(), live);
    expect(
      {for (final rule in live) rule: CaseColumn.of(rule)},
      {
        'case.accusative': CaseColumn.accusative,
        'phrase.es_gibt': CaseColumn.accusative,
        'case.accusative_preposition': CaseColumn.accusative,
        'case.dative_preposition': CaseColumn.dative,
        'case.dative_verb': CaseColumn.dative,
        'case.pronoun': CaseColumn.both,
        'case.two_way_preposition': CaseColumn.both,
        'preposition.verb': CaseColumn.both,
      },
    );
    expect(CaseColumn.of('plural.noun'), isNull);
    expect(CaseColumn.accusative.end, LineEnd.arrow);
    expect(CaseColumn.dative.end, LineEnd.point);
  });

  group('the cell an exercise was about', () {
    CaseCell? of(
      String rule,
      String answer,
      String chosen, {
      String sentence = '',
      List<String> options = const [],
    }) {
      final row = FormRow.of(
        rule: rule,
        answer: answer,
        chosen: chosen,
        sentence: sentence,
        options: options,
      );
      expect(row, isNotNull, reason: '$answer for $chosen');
      return CaseCell.of(row!, rule: rule);
    }

    test('by its case, and the noun that has the right form there', () {
      expect(
        of('case.accusative', 'den', 'der', sentence: 'Ich sehe ___ Mann.'),
        const CaseCell(dog, accusative),
      );
      expect(
        of('case.accusative', 'einen', 'ein', sentence: 'Ich habe ___ Hund.'),
        const CaseCell(dog, accusative),
      );
      expect(
        of(
          'case.dative_preposition',
          'der',
          'die',
          sentence: 'Ich fahre mit ___ Schwester.',
        ),
        const CaseCell(cat, dative),
      );
    });

    test('a pronoun has its case, and the der-word, where every case looks '
        'different', () {
      expect(
        of(
          'case.pronoun',
          'mir',
          'mich',
          sentence: 'Er hilft ___.',
          options: ['mich', 'mir', 'ich'],
        ),
        const CaseCell(dog, dative),
      );
    });

    test('a row of the articles says the noun; the case is the rule\'s', () {
      FormRow articles(String right, List<String> forms, int at) => FormRow(
        FormKind.gender,
        [
          for (final (i, form) in forms.indexed)
            FormCell(form, label: 'x', article: const ['der', 'die', 'das'][i]),
        ],
        right: at,
      );
      expect(
        CaseCell.of(
          articles('das', ['den', 'die', 'das'], 2),
          rule: 'case.accusative',
        ),
        const CaseCell(child, accusative),
      );
      expect(
        CaseCell.of(
          articles('der', ['dem', 'der', 'dem'], 1),
          rule: 'case.dative_verb',
        ),
        const CaseCell(cat, dative),
      );
    });

    test('none for a plural, for the persons of a verb, or for another rule', () {
      FormRow cases(List<String> forms, int right) => FormRow(FormKind.kase, [
        for (final (i, form) in forms.indexed)
          FormCell(form, label: Case.values[i].de),
      ], right: right);
      // "die Kinder, die Kinder, den Kindern": "den" is no dative of the board.
      expect(
        CaseCell.of(
          cases(['die', 'die', 'den'], 2),
          rule: 'case.dative_preposition',
        ),
        isNull,
      );
      final den = cases(['der', 'den', 'dem'], 1);
      expect(
        CaseCell.of(den, rule: 'case.accusative'),
        const CaseCell(dog, accusative),
      );
      expect(CaseCell.of(den, rule: 'adjective.ending'), isNull);
      expect(
        CaseCell.of(
          const FormRow(FormKind.person, [
            FormCell('gebe', label: 'ich'),
            FormCell('gibst', label: 'du'),
            FormCell('gibt', label: 'er'),
          ], right: 2),
          rule: 'phrase.es_gibt',
        ),
        isNull,
      );
    });
  });
}
