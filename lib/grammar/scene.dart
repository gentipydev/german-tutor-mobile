/// A grammar rule as something that moves (2026-12-21): the small vocabulary
/// every stage and every answered exercise speaks, as the piece catalog
/// defines it (`grammar.scene`, and `show` on a gap, a build, a choice).
///
/// - A **sign** ([RuleShow]) says what a rule does in a finished sentence: a
///   word stands in its place, a line runs from the word that decides to the
///   one it decides, a bracket holds two verbs, endings light, a noun takes
///   its article's colour. And why, in a few words.
/// - A **scene** ([RuleScene]) is one sentence in two to six states
///   ([SceneFrame]), one per chip. A word with the same id in two states is
///   the same word: it travels, and what changes in it rolls over.
///
/// Pure values, parsed strictly: data that doesn't have what its type's
/// schema requires is a [FormatException]; a sign that doesn't fit its
/// sentence is left out ([RuleShow.maybe]), never drawn in the wrong place.
library;

import 'package:flutter/foundation.dart';

/// One part of a word: lit or not ("d[em]" → "d", "em").
typedef WordPart = ({String text, bool lit});

/// The parts of a word written with [brackets] around what lights; without
/// any, the whole word does.
List<WordPart> bracketParts(String word) {
  if (!word.contains('[')) return [(text: word, lit: true)];
  final out = <WordPart>[];
  for (final m in _bracketed.allMatches(word)) {
    if (m.group(1) case final lit?) out.add((text: lit, lit: true));
    if (m.group(2) case final plain?) out.add((text: plain, lit: false));
  }
  return out;
}

final _bracketed = RegExp(r'\[([^\[\]]+)\]|([^\[\]]+)');

/// A word whose brackets, if it has any, are closed and hold something.
final _closed = RegExp(r'^(?:\[[^\[\]]+\]|[^\[\]]+)+$');

/// A sentence's words, as the catalog counts them: split at every space (a
/// no-break space too), punctuation kept.
List<String> sentenceWords(String sentence) => [
  for (final w in sentence.split(_space))
    if (w.isNotEmpty) w,
];

final _space = RegExp(r'\s+');

/// A word without the punctuation around it.
String bareWord(String word) => word.replaceAll(_edges, '');

final _edges = RegExp(
  r'^[„“"'
  "'"
  r'(]+|[.,!?;:…“"'
  "'"
  r')]+$',
);

/// What a rule does in a sentence.
enum RuleSign {
  /// Its words light up, one after the other.
  light,

  /// Its words take their article's colour.
  article,

  /// A thin line runs from the first word to the others, which it decides
  /// (mit → dem).
  link,

  /// A line under the sentence from one word to a later one (kann …
  /// schwimmen).
  bracket,

  /// A word stands in its fixed place, named under it ("2", "Ende").
  place;

  static RuleSign? fromWire(Object? wire) {
    for (final sign in values) {
      if (sign.name == wire) return sign;
    }
    return null;
  }
}

/// How a line ends at the word it leads to (2026-12-23), the same wherever a
/// rule is shown: in an arrow at an accusative (it goes there), in a point at a
/// dative (it rests there), in nothing where no case is meant.
enum LineEnd {
  none,
  point,
  arrow;

  /// The end of a line [rule] draws: at the case its [reason] names, else at the
  /// rule's own. Only the rules of the cases have one: from a subject to its
  /// verb, from a noun to its adjective a line has no mark at its end, whatever
  /// is said about it. (Null: a scene shown without its rule, as the catalog's
  /// examples are. Then what is said has to do.)
  static LineEnd of(String? rule, String reason) {
    if (rule != null && !_ofRules.containsKey(rule)) return none;
    if (reason.contains('Akkusativ')) return arrow;
    if (reason.contains('Dativ')) return point;
    return _ofRules[rule] ?? none;
  }

  /// (None of its own: such a rule has both, and the reason says which.)
  static const _ofRules = {
    'case.accusative': arrow,
    'case.accusative_preposition': arrow,
    'phrase.es_gibt': arrow,
    'case.dative_preposition': point,
    'case.dative_verb': point,
    'case.pronoun': none,
    'case.two_way_preposition': none,
    'preposition.verb': none,
  };
}

/// A word a sign is about.
@immutable
class ShownWord {
  const ShownWord({
    required this.at,
    required this.word,
    this.article,
    this.tag,
  });

  factory ShownWord.fromJson(Map<String, dynamic> json) {
    final at = json['at'], word = json['word'];
    if (at is! int || at < 0 || word is! String || word.isEmpty) {
      throw FormatException('a shown word without its place or itself', json);
    }
    return ShownWord(
      at: at,
      word: word,
      article: switch (json['article']) {
        final String a when const {'der', 'die', 'das'}.contains(a) => a,
        _ => null,
      },
      tag: switch (json['tag']) {
        final String t when t.isNotEmpty => t,
        _ => null,
      },
    );
  }

  /// Its place in the finished sentence, from 0 ([sentenceWords]).
  final int at;

  /// The word, what lights of it in [brackets].
  final String word;

  /// For [RuleSign.article]: whose colour it takes.
  final String? article;

  /// For [RuleSign.place]: what stands under it.
  final String? tag;

  /// The word as it stands in the sentence.
  String get bare => word.replaceAll('[', '').replaceAll(']', '');

  /// Whether the whole word lights, not only a part.
  bool get whole => !word.contains('[');

  List<WordPart> get parts => bracketParts(word);

  /// What lights of it, as ranges of [bare].
  List<({int from, int to})> get lit {
    final out = <({int from, int to})>[];
    var at = 0;
    for (final part in parts) {
      final end = at + part.text.length;
      if (part.lit) out.add((from: at, to: end));
      at = end;
    }
    return out;
  }
}

/// What a rule does in a sentence, and why.
@immutable
class RuleShow {
  const RuleShow({
    required this.sign,
    required this.words,
    required this.de,
    required this.en,
    this.end = LineEnd.none,
  });

  /// A noun with its [article], both in the colour of that.
  factory RuleShow.ofNoun(String article, String noun) => RuleShow(
    sign: RuleSign.article,
    words: [
      for (final (i, word) in sentenceWords('$article $noun').indexed)
        ShownWord(at: i, word: bareWord(word), article: article),
    ],
    de: '',
    en: '',
  );

  factory RuleShow.fromJson(Map<String, dynamic> json) {
    final sign = RuleSign.fromWire(json['sign']);
    final words = json['words'], de = json['de'];
    if (sign == null ||
        words is! List ||
        words.isEmpty ||
        de is! String ||
        de.trim().isEmpty) {
      throw FormatException('a sign the app can\'t show', json);
    }
    return RuleShow(
      sign: sign,
      words: [
        for (final w in words) ShownWord.fromJson(w as Map<String, dynamic>),
      ],
      de: de,
      en: '${json['en'] ?? ''}',
    );
  }

  /// The sign of [json] in [sentence]; null for none, or for one that can't
  /// be shown there (a later kind, a word that isn't where it says): the
  /// sentence then simply stands.
  static RuleShow? maybe(Object? json, String sentence) {
    if (json is! Map<String, dynamic>) return null;
    try {
      final show = RuleShow.fromJson(json);
      return show.fits(sentence) ? show : null;
    } on FormatException catch (e) {
      debugPrint('RuleShow: left out ($e)');
      return null;
    } on TypeError {
      return null;
    }
  }

  final RuleSign sign;
  final List<ShownWord> words;

  /// Why, in a few words, in German and (for the help levels) in English.
  final String de, en;

  /// How the line of a [RuleSign.link] ends; it is known once the rule is that
  /// it is shown for ([under]).
  final LineEnd end;

  /// The same sign as [rule] shows it.
  RuleShow under(String? rule) => sign != RuleSign.link
      ? this
      : RuleShow(
          sign: sign,
          words: words,
          de: de,
          en: en,
          end: LineEnd.of(rule, de),
        );

  /// Whether every word it names stands in [sentence] at that place, with
  /// what its sign needs (the catalog's rule `show_fits_the_sentence`).
  bool fits(String sentence) {
    final all = [for (final w in sentenceWords(sentence)) bareWord(w)];
    final seen = <int>{};
    for (final w in words) {
      if (w.at >= all.length || all[w.at] != w.bare || !seen.add(w.at)) {
        return false;
      }
      if (!_closed.hasMatch(w.word) || w.lit.isEmpty) return false;
      if ((w.article != null) != (sign == RuleSign.article)) return false;
      if ((w.tag != null) != (sign == RuleSign.place)) return false;
    }
    return switch (sign) {
      RuleSign.link => words.length >= 2,
      RuleSign.bracket => words.length == 2 && words[0].at < words[1].at,
      _ => true,
    };
  }
}

/// A word of a scene: the same [id] in two frames is the same word.
@immutable
class SceneWord {
  const SceneWord(this.id, this.text, {this.joins = false});

  factory SceneWord.fromJson(Map<String, dynamic> json) {
    final id = json['id'], text = json['t'];
    if (id is! String || id.isEmpty || text is! String || text.isEmpty) {
      throw FormatException('a word without its id or its text', json);
    }
    return SceneWord(id, text, joins: json['join'] == true);
  }

  final String id, text;

  /// It is written together with the next word ("an" + "rufen"): a part of a
  /// word that travels by itself.
  final bool joins;

  @override
  bool operator ==(Object other) =>
      other is SceneWord &&
      other.id == id &&
      other.text == text &&
      other.joins == joins;

  @override
  int get hashCode => Object.hash(id, text, joins);

  @override
  String toString() => '$text#$id';
}

/// One state of a scene: a sentence, what it means, and what the rule does
/// in it.
@immutable
class SceneFrame {
  SceneFrame({required this.words, this.chip = '', this.en = '', this.show})
    : text = _read(words);

  /// A plain sentence, every word by itself (its place is its id).
  factory SceneFrame.of(String sentence, {RuleShow? show, String en = ''}) =>
      SceneFrame(
        words: [
          for (final (i, w) in sentenceWords(sentence).indexed)
            SceneWord('w$i', w),
        ],
        en: en,
        show: show,
      );

  factory SceneFrame.fromJson(Map<String, dynamic> json) {
    final words = json['words'];
    if (words is! List || words.isEmpty) {
      throw FormatException('a frame without its sentence', json);
    }
    final parsed = [
      for (final w in words) SceneWord.fromJson(w as Map<String, dynamic>),
    ];
    return SceneFrame(
      words: parsed,
      chip: '${json['chip'] ?? ''}',
      en: '${json['en'] ?? ''}',
      show: RuleShow.maybe(json['show'], _read(parsed)),
    );
  }

  static String _read(List<SceneWord> words) =>
      words.map((w) => w.joins ? w.text : '${w.text} ').join().trimRight();

  final List<SceneWord> words;

  /// What the learner taps to see it.
  final String chip;

  /// What it means, in English (the help levels).
  final String en;
  final RuleShow? show;

  /// The sentence, as it is read.
  final String text;

  /// The same state as [rule] shows it ([RuleShow.under]).
  SceneFrame under(String? rule) =>
      SceneFrame(words: words, chip: chip, en: en, show: show?.under(rule));

  int indexOf(String id) => words.indexWhere((w) => w.id == id);

  /// The sentence's words as it is read, each by the places of its parts in
  /// [words]: "anrufen" is one word made of two.
  late final List<List<int>> whole = () {
    final out = <List<int>>[];
    var open = false;
    for (final (i, w) in words.indexed) {
      open ? out.last.add(i) : out.add([i]);
      open = w.joins;
    }
    return List<List<int>>.unmodifiable(out);
  }();
}

/// A rule as a sentence to play with (the catalog's `grammar.scene`).
@immutable
class RuleScene {
  const RuleScene({required this.frames, this.pin});

  /// [FormatException] for data the app can't play.
  factory RuleScene.fromJson(Map<String, dynamic> json) {
    final raw = json['frames'];
    if (raw is! List || raw.length < 2) {
      throw FormatException('a scene needs two frames', json);
    }
    final frames = [
      for (final f in raw) SceneFrame.fromJson(f as Map<String, dynamic>),
    ];
    if (frames.any((f) => f.chip.trim().isEmpty)) {
      throw FormatException('a frame without its chip', json);
    }
    final pin = json['pin'];
    return RuleScene(
      frames: List.unmodifiable(frames),
      pin: pin is String && frames.every((f) => f.indexOf(pin) >= 0)
          ? pin
          : null,
    );
  }

  final List<SceneFrame> frames;

  /// The word (its id) that never moves; null: the sentence starts at the
  /// left.
  final String? pin;
}
