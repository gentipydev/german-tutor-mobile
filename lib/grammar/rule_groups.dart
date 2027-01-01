/// The page of the rules (2026-12-24): which group a rule stands in, its
/// example, and how far the learner has come with it.
///
/// - **Six groups** ([RuleGroup]), each rule in one, and a short name for each
///   rule, to say what is inside a group.
/// - **A rule's example** ([RuleExample]): one sentence of its scene. The table
///   here only says which state of the scene; the words and what is marked in
///   them are read from the scene itself, so there is no second copy of them.
/// - **How far it is** ([RuleStanding]), by the ways a rule is asked.
///
/// Pure values.
library;

import 'package:flutter/foundation.dart';

import '../notebook/german_dates.dart' show capitalized;
import 'rule_practice.dart';
import 'scene.dart';
import 'word_change.dart' show LetterRange;

/// The groups of the page, in its order.
enum RuleGroup {
  verbs('Verben', 'Verbs'),
  tenses('Zeiten', 'Tenses'),
  nouns('Nomen und Artikel', 'Nouns and articles'),
  cases('Fälle', 'Cases'),
  order('Satzbau', 'Word order'),
  words('Wörter und Wendungen', 'Words and phrases');

  const RuleGroup(this.de, this.en);

  final String de, en;

  /// The group of [rule] (its key): by the table; one the table doesn't know
  /// by how its key begins, else "Wörter und Wendungen".
  static RuleGroup of(String rule) {
    if (_table[rule] case (final group, _, _, _)) return group;
    for (final MapEntry(key: beginning, value: group) in _beginnings.entries) {
      if (rule.startsWith(beginning)) return group;
    }
    return words;
  }

  /// The rules the page has an entry for.
  static Iterable<String> get known => _table.keys;

  /// What is inside a group, in a line: its [rules]' short names (by key, with
  /// the card's title for one the table doesn't know). "Endungen,
  /// Vokalwechsel, Modalverben". The names have no commas of their own, as
  /// some titles do ("und, aber, oder, denn").
  static String insideDe(Iterable<(String, String)> rules) => capitalized(
    [for (final (rule, title) in rules) _table[rule]?.$3 ?? title].join(', '),
  );

  /// The same in English, after the group's name: "Verbs: endings, vowel
  /// changes, modal verbs".
  String insideEn(Iterable<(String, String)> rules) => [
    en,
    [for (final (rule, title) in rules) _table[rule]?.$4 ?? title].join(', '),
  ].join(': ');

  static const _beginnings = {
    'conjugation.': verbs,
    'separable.': verbs,
    'reflexive.': verbs,
    'passive.': verbs,
    'tense.': tenses,
    'gender.': nouns,
    'plural.': nouns,
    'article.': nouns,
    'adjective.': nouns,
    'comparison.': nouns,
    'pronoun.': nouns,
    'case.': cases,
    'word_order.': order,
    'connector.': order,
    'relative.': order,
    'question.': order,
  };
}

/// Each live rule's group, the state of its scene that is its example, and its
/// short name in German and English ([RuleGroup.insideDe]). (And of the four of
/// B1 that wait for approval, 2027-01-01.)
const _table = <String, (RuleGroup, int, String, String)>{
  'conjugation.sein_haben': (
    RuleGroup.verbs,
    0,
    'sein und haben',
    'be and have',
  ),
  'conjugation.ending': (RuleGroup.verbs, 1, 'Endungen', 'endings'),
  'conjugation.stem_change': (
    RuleGroup.verbs,
    1,
    'Vokalwechsel',
    'vowel changes',
  ),
  'conjugation.modal': (RuleGroup.verbs, 0, 'Modalverben', 'modal verbs'),
  'conjugation.imperative': (RuleGroup.verbs, 1, 'Imperativ', 'imperative'),
  'separable.prefix': (
    RuleGroup.verbs,
    1,
    'trennbare Verben',
    'separable verbs',
  ),
  'reflexive.pronoun': (
    RuleGroup.verbs,
    0,
    'reflexive Verben',
    'reflexive verbs',
  ),
  'passive.werden': (RuleGroup.verbs, 1, 'Passiv', 'passive'),
  'passive.modal': (
    RuleGroup.verbs,
    1,
    'Passiv mit Modalverb',
    'passive with a modal verb',
  ),
  'tense.war_hatte': (RuleGroup.tenses, 1, 'war und hatte', 'was and had'),
  'tense.perfekt_auxiliary': (
    RuleGroup.tenses,
    0,
    'Perfekt mit sein oder haben',
    'perfect with sein or haben',
  ),
  'tense.participle': (RuleGroup.tenses, 1, 'Partizip II', 'past participle'),
  'tense.choice': (
    RuleGroup.tenses,
    1,
    'die passende Zeitform',
    'choosing the tense',
  ),
  'tense.modal_past': (
    RuleGroup.tenses,
    1,
    'konnte und musste',
    'could and had to',
  ),
  'pronoun.subject': (
    RuleGroup.nouns,
    0,
    'Personalpronomen',
    'personal pronouns',
  ),
  'gender.noun': (RuleGroup.nouns, 0, 'der/die/das', 'der/die/das'),
  'plural.noun': (RuleGroup.nouns, 1, 'Plural', 'plurals'),
  'article.missing_or_extra': (
    RuleGroup.nouns,
    0,
    'mit oder ohne Artikel',
    'article or none',
  ),
  'negation.nicht_kein': (
    RuleGroup.nouns,
    1,
    'nicht oder kein',
    'nicht or kein',
  ),
  'article.possessive': (RuleGroup.nouns, 0, 'mein und dein', 'my and your'),
  'comparison.form': (RuleGroup.nouns, 1, 'Vergleiche', 'comparisons'),
  'adjective.ending': (
    RuleGroup.nouns,
    1,
    'Adjektivendungen',
    'adjective endings',
  ),
  'article.dieser': (RuleGroup.nouns, 1, 'dieser und jeder', 'this and every'),
  'case.accusative': (RuleGroup.cases, 0, 'Akkusativ', 'accusative'),
  'case.dative_preposition': (
    RuleGroup.cases,
    0,
    'Dativ nach mit und von',
    'dative after mit and von',
  ),
  'phrase.es_gibt': (RuleGroup.cases, 0, 'es gibt', 'es gibt'),
  'case.pronoun': (RuleGroup.cases, 0, 'mich oder mir', 'mich or mir'),
  'case.two_way_preposition': (
    RuleGroup.cases,
    0,
    'wohin oder wo',
    'where to or where',
  ),
  'case.accusative_preposition': (
    RuleGroup.cases,
    0,
    'Akkusativ nach für und ohne',
    'accusative after für and ohne',
  ),
  'case.dative_verb': (
    RuleGroup.cases,
    1,
    'Verben mit Dativ',
    'verbs with the dative',
  ),
  'preposition.verb': (
    RuleGroup.cases,
    0,
    'Verben mit Präposition',
    'verbs with a preposition',
  ),
  'case.genitive_preposition': (
    RuleGroup.cases,
    0,
    'Genitiv nach wegen und trotz',
    'genitive after wegen and trotz',
  ),
  'question.word': (RuleGroup.order, 1, 'Fragewörter', 'question words'),
  'word_order.question': (RuleGroup.order, 1, 'Fragen', 'questions'),
  'word_order.second_verb_end': (
    RuleGroup.order,
    1,
    'zwei Verben',
    'two verbs',
  ),
  'word_order.verb_second': (RuleGroup.order, 1, 'Aussagesätze', 'statements'),
  'connector.main': (RuleGroup.order, 0, 'Sätze verbinden', 'linking words'),
  'negation.nicht_position': (
    RuleGroup.order,
    1,
    'der Platz von nicht',
    'where nicht goes',
  ),
  'word_order.verb_final': (
    RuleGroup.order,
    1,
    'Sätze mit weil und dass',
    'sentences with weil and dass',
  ),
  'connector.adverb': (
    RuleGroup.order,
    0,
    'deshalb und trotzdem',
    'deshalb and trotzdem',
  ),
  'relative.pronoun': (RuleGroup.order, 1, 'Relativsätze', 'relative clauses'),
  'word_choice.other': (
    RuleGroup.words,
    1,
    'das passende Wort',
    'the right word',
  ),
  'phrase.polite_request': (
    RuleGroup.words,
    1,
    'höflich bitten',
    'polite requests',
  ),
  'preposition.choice': (RuleGroup.words, 0, 'Präpositionen', 'prepositions'),
  'time.clock_date': (RuleGroup.words, 2, 'Uhrzeit und Datum', 'time and date'),
  'word_choice.false_friend': (
    RuleGroup.words,
    2,
    'falsche Freunde',
    'false friends',
  ),
};

/// One word of a rule's example, as its scene has it.
@immutable
class ExampleWord {
  const ExampleWord({
    required this.place,
    required this.text,
    this.lit = const [],
  });

  /// Its place in the sentence.
  final int place;

  /// The word as it is written there, with the punctuation around it.
  final String text;

  /// Which of its letters the rule is about.
  final List<LetterRange> lit;

  /// Only a part of it is what the rule is about.
  bool get litPart {
    final bare = bareWord(text);
    return lit.isNotEmpty &&
        !(lit.length == 1 && lit.first.to - lit.first.from >= bare.length);
  }

  /// The word with what the rule is about in brackets, as the scenes write it.
  String get written {
    final out = StringBuffer();
    var at = 0;
    for (final range in lit) {
      out
        ..write(text.substring(at, range.from))
        ..write('[${text.substring(range.from, range.to)}]');
      at = range.to;
    }
    out.write(text.substring(at));
    return '$out';
  }
}

/// A rule's example: one whole sentence of its scene, with the letters marked
/// that the rule is about ("Du wohn**st** in Köln."). A group's page shows it
/// under the rule's name, and the same sentence stands on the rule's stage.
@immutable
class RuleExample {
  const RuleExample({required this.state, required this.words});

  /// The example of [rule], read from [scene]: the state its entry names;
  /// without an entry, or with one the scene no longer has, the first state
  /// that has a sign, else the first. Null: there is no scene.
  static RuleExample? of(String rule, RuleScene? scene) {
    if (scene == null || scene.frames.isEmpty) return null;
    final frames = scene.frames;
    var state = _table[rule]?.$2 ?? -1;
    if (state < 0 || state >= frames.length) {
      state = frames.indexWhere((f) => f.show?.words.isNotEmpty ?? false);
    }
    if (state < 0) state = 0;
    final frame = frames[state];
    return RuleExample(
      state: state,
      words: _calm(frame.show, [
        for (final (place, text) in sentenceWords(frame.text).indexed)
          ExampleWord(
            place: place,
            text: text,
            lit: _litOf(frame, place, text),
          ),
      ]),
    );
  }

  /// Whether the page has an entry of its own for [rule].
  static bool knows(String rule) => _table.containsKey(rule);

  static List<LetterRange> _litOf(SceneFrame frame, int place, String text) {
    final shown = frame.show?.words.where((w) => w.at == place).firstOrNull;
    final bare = bareWord(text);
    if (shown == null || bare.isEmpty || shown.bare != bare) return const [];
    // (The scene counts its letters without the punctuation.)
    final from = text.indexOf(bare);
    return [
      for (final range in shown.lit)
        (from: from + range.from, to: from + range.to),
    ];
  }

  /// Where part of a word is marked, whole words beside it aren't ("Du
  /// wohn[st]", not "[Du]"). Where the sign is more than light (a line, a
  /// bracket, a place), both ends keep theirs.
  static List<ExampleWord> _calm(RuleShow? show, List<ExampleWord> words) =>
      show?.sign != RuleSign.light || !words.any((w) => w.litPart)
      ? words
      : [
          for (final w in words)
            w.lit.isEmpty || w.litPart
                ? w
                : ExampleWord(place: w.place, text: w.text),
        ];

  /// The state of the scene it is, at which the rule's stage opens.
  final int state;
  final List<ExampleWord> words;

  /// The places of its words in the sentence: all of them.
  Set<int> get places => {for (final w in words) w.place};

  String get text => [for (final w in words) w.text].join(' ');

  /// The sentence with what the rule is about in brackets.
  String get written => [for (final w in words) w.written].join(' ');
}

/// How far a learner has come with a rule (2026-12-24): how many of the four
/// ways it is asked (wählen, bauen, schreiben, sagen) are behind it, and
/// whether it is on its way through the next one. A rule **sits** once it is
/// asked the last way and doesn't go wrong lately. The page shows it as a ring
/// ([share]).
@immutable
class RuleStanding {
  const RuleStanding._(this.full, {required this.now, required this.sits});

  factory RuleStanding.of(RulePractice practice) {
    final at = practice.stage.index;
    if (practice.stage == RuleStage.say && !practice.trouble) {
      return const RuleStanding._(4, now: false, sits: true);
    }
    return RuleStanding._(at, now: practice.any || at > 0, sits: false);
  }

  static const none = RuleStanding._(0, now: false, sits: false);

  /// How many ways are behind it.
  final int full;

  /// It is on its way through the one after them.
  final bool now;
  final bool sits;

  /// Nothing of it was practised.
  bool get unmet => !sits && !now && full == 0;

  /// How much of its ring is drawn: a quarter for each way behind it, half a
  /// quarter for the one it is at; 1: it sits.
  double get share => sits ? 1 : (full + (now ? 0.5 : 0)) / 4;

  /// The same for a group of rules together.
  static double shareOf(Iterable<RuleStanding> rules) => rules.isEmpty
      ? 0
      : rules.fold(0.0, (sum, rule) => sum + rule.share) / rules.length;

  /// It in a word, for a screen reader.
  String get de => sits ? 'sitzt' : (unmet ? 'noch nicht geübt' : _de[full]);
  String get en =>
      sits ? 'mastered' : (unmet ? 'not practised yet' : _en[full]);

  static const _de = ['wählen', 'bauen', 'schreiben', 'sagen'];
  static const _en = ['choose', 'build', 'write', 'say'];

  @override
  bool operator ==(Object other) =>
      other is RuleStanding &&
      other.full == full &&
      other.now == now &&
      other.sits == sits;

  @override
  int get hashCode => Object.hash(full, now, sits);

  @override
  String toString() => 'RuleStanding($de, $full full)';
}
