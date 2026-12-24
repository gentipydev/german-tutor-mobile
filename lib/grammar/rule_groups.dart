/// The page of the rules (2026-12-24): which group a rule stands in, its
/// smallest example, and how far the learner has come with it.
///
/// - **Six groups** ([RuleGroup]), each rule in one.
/// - **A rule's own words** ([RuleGlimpse]): two or three of its scene, with
///   the letters lit that the rule is about ("Du wohn**st**", "**rufe** …
///   **an**"). The table here only says which state of the scene and which
///   places; the words and what lights are read from the scene itself, so
///   there is no second copy of them.
/// - **Four marks** ([RuleStanding]), one for each way a rule is asked.
///
/// Pure values.
library;

import 'package:flutter/foundation.dart';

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
    if (_table[rule] case (final group, _)) return group;
    for (final MapEntry(key: beginning, value: group) in _beginnings.entries) {
      if (rule.startsWith(beginning)) return group;
    }
    return words;
  }

  /// The rules the page has an entry for.
  static Iterable<String> get known => _table.keys;

  static const _beginnings = {
    'conjugation.': verbs,
    'separable.': verbs,
    'reflexive.': verbs,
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
    'question.': order,
  };
}

/// Words of one state of a scene, by their places in its sentence (counted as
/// a sign counts them, [ShownWord.at]).
typedef _From = (int state, List<int> places);

/// Each live rule's group, and where its words stand in its scene.
const _table = <String, (RuleGroup, List<_From>)>{
  'conjugation.sein_haben': (
    RuleGroup.verbs,
    [
      (0, [0, 1]),
    ],
  ),
  'conjugation.ending': (
    RuleGroup.verbs,
    [
      (1, [0, 1]),
    ],
  ),
  'conjugation.stem_change': (
    RuleGroup.verbs,
    [
      (1, [0, 1]),
    ],
  ),
  'conjugation.modal': (
    RuleGroup.verbs,
    [
      (0, [0, 1]),
    ],
  ),
  'conjugation.imperative': (
    RuleGroup.verbs,
    [
      (1, [0, 2]),
    ],
  ),
  'separable.prefix': (
    RuleGroup.verbs,
    [
      (1, [1, 4]),
    ],
  ),
  'reflexive.pronoun': (
    RuleGroup.verbs,
    [
      (0, [1, 2]),
    ],
  ),
  'tense.war_hatte': (
    RuleGroup.tenses,
    [
      (1, [0, 1]),
    ],
  ),
  'tense.perfekt_auxiliary': (
    RuleGroup.tenses,
    [
      (0, [1]),
      (1, [1]),
    ],
  ),
  'tense.participle': (
    RuleGroup.tenses,
    [
      (1, [3]),
    ],
  ),
  'tense.choice': (
    RuleGroup.tenses,
    [
      (1, [0, 1]),
    ],
  ),
  'tense.modal_past': (
    RuleGroup.tenses,
    [
      (1, [0, 1]),
    ],
  ),
  'pronoun.subject': (
    RuleGroup.nouns,
    [
      (0, [0, 3]),
    ],
  ),
  'gender.noun': (
    RuleGroup.nouns,
    [
      (0, [0]),
      (1, [0]),
      (2, [0]),
    ],
  ),
  'plural.noun': (
    RuleGroup.nouns,
    [
      (1, [2, 3]),
    ],
  ),
  'article.missing_or_extra': (
    RuleGroup.nouns,
    [
      (0, [2, 3]),
    ],
  ),
  'negation.nicht_kein': (
    RuleGroup.nouns,
    [
      (1, [2, 3]),
    ],
  ),
  'article.possessive': (
    RuleGroup.nouns,
    [
      (0, [2, 3]),
    ],
  ),
  'comparison.form': (
    RuleGroup.nouns,
    [
      (1, [2, 3]),
    ],
  ),
  'adjective.ending': (
    RuleGroup.nouns,
    [
      (1, [1, 2]),
    ],
  ),
  'article.dieser': (
    RuleGroup.nouns,
    [
      (1, [0, 1]),
    ],
  ),
  'case.accusative': (
    RuleGroup.cases,
    [
      (0, [2, 3]),
    ],
  ),
  'case.dative_preposition': (
    RuleGroup.cases,
    [
      (0, [2, 3]),
    ],
  ),
  'phrase.es_gibt': (
    RuleGroup.cases,
    [
      (0, [1, 2]),
    ],
  ),
  'case.pronoun': (
    RuleGroup.cases,
    [
      (0, [2]),
      (1, [2]),
    ],
  ),
  'case.two_way_preposition': (
    RuleGroup.cases,
    [
      (0, [2, 3]),
      (1, [2, 3]),
    ],
  ),
  'case.accusative_preposition': (
    RuleGroup.cases,
    [
      (0, [2, 3]),
    ],
  ),
  'case.dative_verb': (
    RuleGroup.cases,
    [
      (1, [1, 2]),
    ],
  ),
  'preposition.verb': (
    RuleGroup.cases,
    [
      (0, [1, 2]),
    ],
  ),
  'question.word': (
    RuleGroup.order,
    [
      (1, [0]),
      (2, [0]),
    ],
  ),
  'word_order.question': (
    RuleGroup.order,
    [
      (1, [0, 1]),
    ],
  ),
  'word_order.second_verb_end': (
    RuleGroup.order,
    [
      (1, [1, 4]),
    ],
  ),
  'word_order.verb_second': (
    RuleGroup.order,
    [
      (1, [0, 1]),
    ],
  ),
  'connector.main': (
    RuleGroup.order,
    [
      (0, [2, 3, 4]),
    ],
  ),
  'negation.nicht_position': (
    RuleGroup.order,
    [
      (1, [3, 4]),
    ],
  ),
  'word_order.verb_final': (
    RuleGroup.order,
    [
      (1, [2, 5]),
    ],
  ),
  'connector.adverb': (
    RuleGroup.order,
    [
      (0, [2, 3]),
    ],
  ),
  'word_choice.other': (
    RuleGroup.words,
    [
      (1, [3]),
    ],
  ),
  'phrase.polite_request': (
    RuleGroup.words,
    [
      (1, [1, 2]),
    ],
  ),
  'preposition.choice': (
    RuleGroup.words,
    [
      (0, [3, 4]),
    ],
  ),
  'time.clock_date': (
    RuleGroup.words,
    [
      (2, [2, 3]),
    ],
  ),
  'word_choice.false_friend': (
    RuleGroup.words,
    [
      (2, [3]),
    ],
  ),
};

/// One word of a rule's smallest example, as its scene has it.
@immutable
class GlimpseWord {
  const GlimpseWord({
    required this.state,
    required this.place,
    required this.text,
    required this.lit,
    this.article,
  });

  /// The state of the scene it is read from, and its place in that sentence.
  final int state, place;

  /// The word, without the punctuation around it.
  final String text;

  /// Which of its letters light; none: it only stands beside one that does.
  final List<LetterRange> lit;

  /// Whose colour it has ("der", "die", "das"); null: the accent's.
  final String? article;

  /// Only a part of it lights.
  bool get litPart =>
      lit.isNotEmpty &&
      !(lit.length == 1 && lit.first.from == 0 && lit.first.to >= text.length);

  /// The word with what lights in brackets, as the scenes write it.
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

/// A rule's smallest example (2026-12-24): two or three words of its scene.
/// It is what the page of the rules shows of a rule at every depth: in its
/// group's line, on its tile, and in the sentence of its stage, where the
/// same words stand.
@immutable
class RuleGlimpse {
  const RuleGlimpse(this.words);

  /// The words [rule] shows, read from [scene]: those its entry names; without
  /// an entry, or with one that the scene no longer has the words for, those
  /// of the scene's first sign. Null: there is nothing to read them from.
  static RuleGlimpse? of(String rule, RuleScene? scene) {
    if (scene == null) return null;
    final words = _read(scene, _table[rule]?.$2) ?? _firstSign(scene);
    return words == null ? null : RuleGlimpse(_calm(scene, words));
  }

  /// Whether the page has an entry of its own for [rule].
  static bool knows(String rule) => _table.containsKey(rule);

  static List<GlimpseWord>? _read(RuleScene scene, List<_From>? from) {
    if (from == null) return null;
    final out = <GlimpseWord>[];
    for (final (state, places) in from) {
      if (state >= scene.frames.length) return null;
      final frame = scene.frames[state];
      for (final place in places) {
        final word = _wordOf(frame, state, place);
        if (word == null) return null;
        out.add(word);
      }
    }
    return out;
  }

  /// The words of the first state that has a sign, as that sign names them.
  static List<GlimpseWord>? _firstSign(RuleScene scene) {
    for (final (state, frame) in scene.frames.indexed) {
      final shown = [...?frame.show?.words]
        ..sort((a, b) => a.at.compareTo(b.at));
      final words = [
        for (final w in shown.take(3)) ?_wordOf(frame, state, w.at),
      ];
      if (words.isNotEmpty) return words;
    }
    return null;
  }

  static GlimpseWord? _wordOf(SceneFrame frame, int state, int place) {
    if (place >= frame.whole.length) return null;
    final text = bareWord(
      frame.whole[place].map((i) => frame.words[i].text).join(),
    );
    if (text.isEmpty) return null;
    final shown = frame.show?.words.where((w) => w.at == place).firstOrNull;
    return GlimpseWord(
      state: state,
      place: place,
      text: text,
      lit: shown != null && shown.bare == text ? shown.lit : const [],
      article: shown?.article,
    );
  }

  /// A light rule for lit letters: where part of a word lights, whole words
  /// beside it don't ("Du wohn[st]", not "[Du]"). Where the sign is more than
  /// light (a line, a bracket, a place), both ends keep theirs.
  static List<GlimpseWord> _calm(RuleScene scene, List<GlimpseWord> words) {
    final onlyLight = words.every(
      (w) => scene.frames[w.state].show?.sign == RuleSign.light,
    );
    if (!onlyLight || !words.any((w) => w.litPart)) return words;
    return [
      for (final w in words)
        w.lit.isEmpty || w.litPart
            ? w
            : GlimpseWord(
                state: w.state,
                place: w.place,
                text: w.text,
                lit: const [],
              ),
    ];
  }

  final List<GlimpseWord> words;

  /// The state of the scene the rule's stage opens at: the first word's.
  int get state => words.first.state;

  /// The places of the words of that state: those that stand in its sentence.
  Set<int> get places => {
    for (final w in words)
      if (w.state == state) w.place,
  };

  /// What stands between word [i] and the one before it, beside a space:
  /// nothing between neighbours, "…" where words are left out, "·" between
  /// two sentences.
  String? betweenAt(int i) {
    if (i == 0) return null;
    final a = words[i - 1], b = words[i];
    if (a.state != b.state) return '·';
    return b.place == a.place + 1 ? null : '…';
  }

  /// The words with what lights in brackets: "Du wohn[st]", "[rufe] … [an]".
  String get written => [
    for (final (i, w) in words.indexed) ...[?betweenAt(i), w.written],
  ].join(' ');

  /// The words as they are said: what is left out is a pause.
  String get spoken => [
    for (final (i, w) in words.indexed)
      '${i > 0 && betweenAt(i) != null ? ', ' : (i > 0 ? ' ' : '')}${w.text}',
  ].join();
}

/// How far a learner has come with a rule, as four marks say it (2026-12-24),
/// one for each way it is asked (wählen, bauen, schreiben, sagen): those of
/// the ways behind it are full, the one it is at now is half strong once
/// anything was answered, the rest are pale. A rule **sits** once it is asked
/// the last way and doesn't go wrong lately: then all four are full, in sage.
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

  /// How many marks are full.
  final int full;

  /// The mark after them is half strong: the way the rule is asked now.
  final bool now;
  final bool sits;

  /// Nothing of it was practised.
  bool get unmet => !sits && !now && full == 0;

  /// How mark [i] (0 to 3) is drawn: 1 full, 0.5 half strong, 0 pale.
  double markAt(int i) => i < full ? 1 : (i == full && now ? 0.5 : 0);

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
