import '../topics/topic_models.dart';
import 'forms.dart';
import 'scene.dart';

/// A sentence to build out of a gap (2026-12-21): the gap's word with the words
/// it belongs to, in the sentence they came from, and the wrong word among the
/// tiles. "Ich habe ___ Bruder." becomes "Ich ___ ___ ___." with habe, einen,
/// Bruder and ein.
///
/// Only where the words fit together one way: an article with its noun, a
/// preposition with what follows it, a verb with the one phrase after it, a
/// question's first words. Everything else is null: the gap stays a gap.
BuildStep? buildFromGap(GapStep gap, {required String rule}) {
  if (_never.any(rule.startsWith) || gap.options.length < 2) return null;
  final answer = gap.options.first;
  final parts = sentenceWords(gap.sentence);
  final at = parts.indexWhere((p) => p.contains('___'));
  // ("nicht" and "gern" have more than one place.)
  if (at < 0 ||
      answer.contains(' ') ||
      const {'nicht', 'gern'}.contains(answer.toLowerCase())) {
    return null;
  }
  final words = _Words([
    for (final part in parts) part.replaceFirst('___', answer),
  ]);
  final window = words.around(
    at,
    // (Which words follow a verb is certain; what follows "mir" isn't: "Gib
    // mir das Buch", "Gib das Buch mir".)
    verb: _verbRules.any(rule.startsWith),
  );
  if (window == null) return null;
  final (:from, :to) = window;
  final tiles = [for (var i = from; i < to; i++) words.bare[i]];
  // (Never "nicht" beside "kein": "Ich mag Bier nicht." is right, too.)
  final other = gap.options
      .skip(1)
      .where((o) => !const {'nicht', 'gern'}.contains(o.toLowerCase()))
      .firstOrNull;
  if (other == null) return null;
  final seen = {for (final t in tiles) t.toLowerCase()};
  if (tiles.length < 2 ||
      tiles.length > _most ||
      seen.length < tiles.length ||
      seen.contains(other.toLowerCase())) {
    return null;
  }
  return BuildStep(
    sentence: [
      for (final (i, word) in words.all.indexed)
        i < from || i >= to ? word : word.replaceFirst(words.bare[i], '___'),
    ].join(' '),
    tiles: tiles,
    others: [other],
    en: gap.en,
    show: gap.show,
  );
}

/// A sentence to build out of a choice between an article and none: the noun with
/// its article, or with what stands before it where it takes none, and an article
/// too many among the tiles. "Sie ist Ärztin." becomes "Sie ___ ___." with ist,
/// Ärztin and eine. Null: the wrong sentences aren't that.
BuildStep? buildFromArticles(ChoiceStep choice) {
  List<String> plain(String sentence) => [
    for (final word in sentenceWords(sentence)) bareWord(word),
  ];
  final right = choice.options.first, words = sentenceWords(right);
  final bare = plain(right);
  for (final other in choice.options.skip(1)) {
    final wrong = plain(other);
    if (wrong.length == bare.length) {
      // "ein Auto" for "einem Auto": the right one is a gap.
      final at = [
        for (var i = 0; i < bare.length; i++)
          if (bare[i] != wrong[i]) i,
      ];
      if (at.length != 1 || Determiner.parse(bare[at.single]) == null) continue;
      return buildFromGap(
        GapStep(
          sentence: [
            for (final (i, word) in words.indexed)
              i == at.single ? word.replaceFirst(bare[i], '___') : word,
          ].join(' '),
          options: [bare[at.single], wrong[at.single]],
          en: choice.en,
          show: choice.show,
        ),
        rule: 'article',
      );
    }
    if (wrong.length != bare.length + 1) continue;
    final at = [
      for (var i = 0; i < wrong.length; i++)
        if (i >= bare.length || bare[i] != wrong[i]) i,
    ].first;
    if (at == 0 || at >= bare.length) continue;
    return BuildStep(
      sentence: [
        for (final (i, word) in words.indexed)
          i == at - 1 || i == at ? word.replaceFirst(bare[i], '___') : word,
      ].join(' '),
      tiles: [bare[at - 1], bare[at]],
      others: [wrong[at]],
      en: choice.en,
      show: choice.show,
    );
  }
  return null;
}

/// So many tiles, and the one that doesn't belong: more don't fit a small phone
/// at large text.
const _most = 4;

/// The rules whose gap is a verb.
const _verbRules = ['conjugation.', 'tense.', 'phrase.'];

/// The rules with sentences to build of their own, and those about words.
const _never = ['word_choice', 'separable'];

class _Words {
  _Words(this.all) : bare = [for (final w in all) bareWord(w)];

  final List<String> all, bare;

  static const _subjects = {
    'ich', 'du', 'er', 'sie', 'es', 'wir', 'ihr', 'man', 'jemand', 'niemand', //
  };
  static final _pronouns = {
    ..._subjects,
    for (final row in Pronouns.rows) ...row,
    'sich',
  };
  static const _joined = {
    'im', 'am', 'vom', 'zum', 'zur', 'ins', 'ans', 'beim', 'bis', //
    'als', 'wie',
  };
  static const _numbers = {
    'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun', //
    'zehn', 'elf', 'zwölf', 'fünfzehn', 'dreißig', 'viele',
  };
  static const _measures = {'glas', 'tasse', 'flasche', 'stück', 'kilo'};
  static const _asks = {
    'wer',
    'was',
    'wann',
    'wo',
    'wohin',
    'woher',
    'warum',
    'wie',
    'wen',
    'wem',
  };
  static const _connects = {'und', 'oder', 'aber', 'denn'};
  static const _leads = {'deshalb', 'trotzdem'};

  bool _in(int i, Set<String> set) =>
      i >= 0 && i < bare.length && set.contains(bare[i].toLowerCase());

  /// Whether the sentence, or a part of it, ends with the word at [i].
  bool _ends(int i) =>
      i >= all.length - 1 ||
      RegExp(r'[,.!?;:]').hasMatch(all[i].substring(all[i].length - 1));

  bool _noun(int i) =>
      i > 0 &&
      i < bare.length &&
      RegExp(r'^[A-ZÄÖÜ]').hasMatch(bare[i]) &&
      !_pronouns.contains(bare[i]) &&
      Determiner.parse(bare[i]) == null;

  bool _determiner(int i) =>
      i < bare.length &&
      (Determiner.parse(bare[i]) != null ||
          _in(i, _numbers) ||
          RegExp(r'^\d+$').hasMatch(bare[i]));

  bool _preposition(int i) =>
      i < bare.length && (Prepositions.has(bare[i]) || _in(i, _joined));

  /// Where the phrase beginning at [i] ends: an article with its adjectives and
  /// noun, a pronoun, either with a preposition before it. Its words can stand
  /// in this order alone. Null: no such phrase.
  int? _phrase(int i) {
    var at = i;
    final joins = _preposition(at);
    if (joins) {
      if (_ends(at)) return null;
      at++;
    }
    if (at >= bare.length) return null;
    if (_pronouns.contains(bare[at]) && !_nounAfter(at)) return at + 1;
    // ("am dritten Mai" has none.)
    if (joins || _determiner(at)) {
      if (_determiner(at)) {
        if (_ends(at)) return null;
        at++;
      }
      while (at < bare.length &&
          !_ends(at) &&
          RegExp(r'^[a-zäöüß]+(e|en|er|es|em)$').hasMatch(bare[at]) &&
          _nounAfter(at)) {
        at++;
      }
    }
    if (!_noun(at)) return null;
    // "ein Glas Milch", but not "jeden Abend Schach".
    return !_ends(at) && _in(at, _measures) && _noun(at + 1) ? at + 2 : at + 1;
  }

  /// Whether a noun follows the word at [i] with nothing but adjectives
  /// between.
  bool _nounAfter(int i) {
    for (var j = i + 1; j < bare.length && !_ends(j - 1); j++) {
      if (_noun(j)) return true;
      if (!RegExp(r'^[a-zäöüß]+(e|en|er|es|em)$').hasMatch(bare[j])) {
        return false;
      }
    }
    return false;
  }

  /// Whether the word at [i] is the sentence's verb: known as one, or right
  /// after the subject (or a question word) that opens the sentence.
  bool _verb(int i) =>
      i >= 0 &&
      (Verbs.known(bare[i]) != null ||
          i == 1 && (_in(0, _subjects) || _in(0, _asks)));

  /// The words that belong with the one at [at]; null: no order that is certain.
  ({int from, int to})? around(int at, {required bool verb}) {
    // A question's first words: "Wann ist dein Geburtstag?"
    if (at == 0 && _in(0, _asks)) {
      final to = _phrase(2);
      return to == null || _ends(0) || _ends(1) ? null : (from: 0, to: to);
    }
    // "…, denn ich wohne …" (But "Am Abend lese ich oder höre ich Musik.": what
    // opens the first part may open the second as well.)
    if (_in(at, _connects)) {
      if (!_in(at + 1, _subjects) || at + 2 >= bare.length) return null;
      if (_in(at, const {'und', 'oder'}) && !_in(0, _subjects)) return null;
      return (from: at, to: at + 3);
    }
    // "…, deshalb bleibe ich …"
    if (_in(at, _leads)) {
      return _in(at + 2, _subjects) ? (from: at, to: at + 3) : null;
    }
    // Who it is about, with the verb: "Er kommt aus Berlin.", "Hast du …?"
    if (_in(at, _subjects) && !verb) {
      if (at == 0 || _ends(at - 1)) {
        if (_ends(at) || at + 1 >= bare.length) return null;
        return (
          from: at,
          to: _ends(at + 1) ? at + 2 : _phrase(at + 2) ?? at + 2,
        );
      }
      return at == 1 || _ends(at - 2) || _in(at - 3, _asks)
          ? (from: at - 1, to: at + 1)
          : null;
    }
    // "Es ist halb acht.", "Viertel vor vier"
    if (_in(at - 1, const {'halb'})) {
      return (from: at - 1, to: at + 1);
    }
    if (_in(at - 1, const {'viertel', 'zehn'}) && _in(at + 1, _numbers)) {
      return (from: at - 1, to: at + 2);
    }
    // The phrase it stands in, with the verb before it.
    for (final from in [at - 3, at - 2, at - 1, at]) {
      if (from < 0) continue;
      final to = _phrase(from);
      if (to == null || to <= at || to - from < 2 && !_verb(from - 1)) continue;
      return _verb(from - 1) && !_ends(from - 1) && to - from < _most
          ? (from: from - 1, to: to)
          : (from: from, to: to);
    }
    // "kleiner als sie"
    if (_in(at + 1, const {'als', 'wie'}) && !_ends(at)) {
      final to = _phrase(at + 1);
      return to == null ? null : (from: at, to: to);
    }
    if (!verb) return null;
    // At the end, with the phrase before it: "die Frage beantwortet".
    if (_ends(at)) {
      int? from;
      for (var i = at - 1; i >= 0; i--) {
        if (_phrase(i) == at) from = i;
      }
      return from == null ? null : (from: from, to: at + 1);
    }
    // The verb with the phrase after it; a pronoun comes right after the verb,
    // so what follows that is certain too.
    final to = _phrase(at + 1);
    if (to == null) return null;
    return to - at == 2 && _in(at + 1, _subjects) && !_ends(at + 1)
        ? (from: at, to: _phrase(to) ?? to)
        : (from: at, to: to);
  }
}
