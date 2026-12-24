/// The board of the three cases (2026-12-24): what a noun does in its
/// sentence, for one der-, one die- and one das-word. Nine cells, and for each
/// the sentence it stands in and why its article is so.
///
/// The forms come from the tables of `forms.dart`; nothing is typed twice.
/// Pure values.
library;

import 'package:flutter/foundation.dart';

import 'form_row.dart';
import 'forms.dart';
import 'scene.dart';
import 'word_change.dart' show LetterRange;

/// The board's three nouns, one of each article.
enum BoardNoun {
  dog('Hund', Gender.der, 'dog'),
  cat('Katze', Gender.die, 'cat'),
  child('Kind', Gender.das, 'child');

  const BoardNoun(this.de, this.gender, this.en);

  final String de, en;
  final Gender gender;

  static BoardNoun of(Gender gender) =>
      values.firstWhere((n) => n.gender == gender, orElse: () => dog);
}

/// A cell of the board: a noun in a case.
@immutable
class CaseCell {
  const CaseCell(this.noun, this.kase);

  final BoardNoun noun;
  final Case kase;

  static final _the = Determiner.parse('der')!;

  /// Who does something; whom one sees; whom one helps.
  static const asks = {
    Case.nominative: 'Wer?',
    Case.accusative: 'Wen?',
    Case.dative: 'Wem?',
  };

  /// All nine, a row for each noun.
  static final all = [
    for (final noun in BoardNoun.values)
      for (final kase in Case.values) CaseCell(noun, kase),
  ];

  /// The cell an exercise of [rule] was about whose forms were [row]; null:
  /// it isn't on the board (another kind of rule, a plural).
  ///
  /// A row of the cases says the case; the noun is the first of the board that
  /// has the right form there. (For a pronoun it is the der-word, where every
  /// case looks different.) A row of the articles says the noun; the case is
  /// the one the rule asks for, else the first its form can be.
  static CaseCell? of(FormRow row, {required String rule}) {
    final column = CaseColumn.of(rule);
    if (column == null) return null;
    final places = Determiner.parse(row.cells[row.right].form)?.places;
    switch (row.kind) {
      case FormKind.kase:
        final kase = Case.values[row.right];
        if (places == null) return CaseCell(BoardNoun.dog, kase);
        for (final noun in BoardNoun.values) {
          if (places.contains((kase: kase, gender: noun.gender))) {
            return CaseCell(noun, kase);
          }
        }
        return null;
      case FormKind.gender:
        const all = [Gender.der, Gender.die, Gender.das];
        final noun = BoardNoun.of(all[row.right]);
        final asked = switch (column) {
          CaseColumn.accusative => Case.accusative,
          CaseColumn.dative => Case.dative,
          CaseColumn.both => null,
        };
        for (final kase in [?asked, ...Case.values.reversed]) {
          if (places?.contains((kase: kase, gender: noun.gender)) ?? false) {
            return CaseCell(noun, kase);
          }
        }
        return null;
      case FormKind.person:
        return null;
    }
  }

  /// Its article: der, den, dem …
  String get article => _the.at((kase: kase, gender: noun.gender));

  /// The article it has in the nominative, which names its colour.
  String get base => noun.gender.article;

  /// Which letters of [article] differ from the nominative; null: none.
  LetterRange? get changed {
    if (article == base) return null;
    var same = 0;
    while (same < article.length &&
        same < base.length &&
        article[same] == base[same]) {
      same++;
    }
    return (from: same, to: article.length);
  }

  /// "Ich sehe den Hund."
  String get sentence => frame.text;

  String get en => switch (kase) {
    Case.nominative => 'The ${noun.en} is here.',
    Case.accusative => 'I see the ${noun.en}.',
    Case.dative => 'I help the ${noun.en}.',
  };

  /// Why the article is so, in a few words.
  String get reason => switch (kase) {
    Case.nominative => 'Nominativ: $base ${noun.de}.',
    _ when changed == null =>
      '${kase.de}: Bei $base-Wörtern ändert sich nichts.',
    _ => '${kase.de}: Aus $base wird $article.',
  };

  /// What a screen reader says of the cell: "Dativ: der Katze".
  String get spoken => '${kase.de}: $article ${noun.de}';

  /// The sentence with what the rule does in it: the article in its noun's
  /// colour, and a line from the verb to it that ends as the case does
  /// ([LineEnd]). No line comes to a nominative.
  SceneFrame get frame {
    final upper = article[0].toUpperCase() + article.substring(1);
    return switch (kase) {
      Case.nominative => SceneFrame(
        words: [
          SceneWord('article', upper),
          SceneWord('noun', noun.de),
          const SceneWord('is', 'ist'),
          const SceneWord('here', 'hier.'),
        ],
        en: en,
        show: RuleShow(
          sign: RuleSign.article,
          words: [ShownWord(at: 0, word: upper, article: base)],
          de: reason,
          en: en,
        ),
      ),
      _ => SceneFrame(
        words: [
          const SceneWord('I', 'Ich'),
          SceneWord('verb', kase == Case.accusative ? 'sehe' : 'helfe'),
          SceneWord('article', article),
          SceneWord('noun', '${noun.de}.'),
        ],
        en: en,
        show: RuleShow(
          sign: RuleSign.link,
          words: [
            ShownWord(at: 1, word: kase == Case.accusative ? 'sehe' : 'helfe'),
            ShownWord(at: 2, word: article, article: base),
          ],
          de: reason,
          en: en,
          end: LineEnd.of(null, reason),
        ),
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is CaseCell && other.noun == noun && other.kase == kase;

  @override
  int get hashCode => Object.hash(noun, kase);

  @override
  String toString() => 'CaseCell($spoken)';
}

/// "Wer sieht wen?" (A2): the same words in the same places, and only two
/// letters say who looks at whom. They change their places: each is a part of
/// its article that travels by itself, as "an" does in "anrufen".
abstract final class WhoSeesWhom {
  static const title = 'Wer sieht wen?', titleEn = 'Who sees whom?';

  /// "Der Hund sieht den Mann."; [turned]: "Den Hund sieht der Mann.". Its line
  /// runs from the one who looks to the one who is seen.
  static SceneFrame frame({required bool turned}) {
    const r = SceneWord('r', 'r'), n = SceneWord('n', 'n');
    final first = turned ? 'Den' : 'Der', second = turned ? 'der' : 'den';
    final his = Gender.der.article;
    final dog = ShownWord(at: 0, word: first, article: his);
    final man = ShownWord(at: 3, word: second, article: his);
    return SceneFrame(
      words: [
        const SceneWord('first', 'De', joins: true),
        turned ? n : r,
        const SceneWord('dog', 'Hund'),
        const SceneWord('sees', 'sieht'),
        const SceneWord('second', 'de', joins: true),
        turned ? r : n,
        const SceneWord('man', 'Mann.'),
      ],
      en: turned
          ? 'The man sees the dog. The dog only comes first.'
          : 'The dog sees the man.',
      show: RuleShow(
        sign: RuleSign.link,
        words: turned ? [man, dog] : [dog, man],
        de: title,
        en: titleEn,
        end: LineEnd.arrow,
      ),
    );
  }
}

/// Where the rules of the cases stand on the board's page: under the case
/// they ask for, or under both.
enum CaseColumn {
  accusative('Akkusativ', LineEnd.arrow),
  dative('Dativ', LineEnd.point),
  both('Akkusativ oder Dativ?', LineEnd.none);

  const CaseColumn(this.de, this.end);

  final String de;
  final LineEnd end;

  static const _of = {
    'case.accusative': accusative,
    'phrase.es_gibt': accusative,
    'case.accusative_preposition': accusative,
    'case.dative_preposition': dative,
    'case.dative_verb': dative,
    'case.pronoun': both,
    'case.two_way_preposition': both,
    'preposition.verb': both,
  };

  /// Null: a rule the board doesn't know (it stands under all, by itself).
  static CaseColumn? of(String rule) => _of[rule];

  /// The rules with a place on it.
  static Iterable<String> get rules => _of.keys;
}
