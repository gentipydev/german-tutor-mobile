/// A sentence read word by word (2026-12-23), as far as plain tables
/// (`forms.dart`) can tell: which word is a noun, an article, a preposition, and
/// where the phrase ends that begins at one. What a gap becomes when its
/// sentence is built (`gap_build.dart`) and which word decides about another
/// (`deciding_word.dart`) come from the same reading.
library;

import 'forms.dart';
import 'scene.dart';

class SentenceReading {
  SentenceReading(this.all) : bare = [for (final w in all) bareWord(w)];

  factory SentenceReading.of(String sentence) =>
      SentenceReading(sentenceWords(sentence));

  /// Its words as they stand, and without the marks around them.
  final List<String> all, bare;

  /// An adjective with an ending, if it isn't a verb: "kleinen".
  static final inflected = RegExp(r'^[a-zäöüß]+(e|en|er|es|em)$');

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
  static const numbers = {
    'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun', //
    'zehn', 'elf', 'zwölf', 'fünfzehn', 'dreißig', 'viele',
  };

  /// What of a verb may stand alone at the end: "Ich rufe dich an."
  static const prefixes = {
    'ab', 'an', 'auf', 'aus', 'ein', 'fern', 'her', 'hin', 'los', 'mit', //
    'nach', 'vor', 'weg', 'weh', 'zu', 'zurück',
  };
  static const days = {'gestern', 'heute', 'morgen', 'vorgestern'};
  static const _measures = {'glas', 'tasse', 'flasche', 'stück', 'kilo'};
  static const _asks = {
    'wer', 'was', 'wann', 'wo', 'wohin', 'woher', 'warum', 'wie', 'wen', //
    'wem',
  };

  /// Whether the word at [i], if there is one, is in [set].
  bool isOneOf(int i, Set<String> set) =>
      i >= 0 && i < bare.length && set.contains(bare[i].toLowerCase());

  /// Whether it can be who a sentence is about ("ich", "sie", "man"); a question
  /// word.
  bool isSubject(int i) => isOneOf(i, _subjects);
  bool asks(int i) => isOneOf(i, _asks);

  /// (Not "Weg", the noun.)
  bool isPrefix(int i) =>
      i >= 0 && i < bare.length && prefixes.contains(bare[i]);

  /// Whether the word at [i] is a pronoun and stands alone: "ihr" does in "Mögt
  /// ihr den Tee?", not in "ihr Bruder".
  bool isPronoun(int i) {
    if (!isOneOf(i, _pronouns)) return false;
    if (!isOneOf(i, const {'ihr'})) return true;
    for (var j = i + 1; j < bare.length && !endsAt(j - 1); j++) {
      if (isNoun(j)) return false;
      if (isDeterminer(j) || !inflected.hasMatch(bare[j])) return true;
    }
    return true;
  }

  /// Whether the sentence, or a part of it, ends with the word at [i].
  bool endsAt(int i) =>
      i >= all.length - 1 ||
      RegExp(r'[,.!?;:]').hasMatch(all[i].substring(all[i].length - 1));

  bool isNoun(int i) =>
      i > 0 &&
      i < bare.length &&
      RegExp(r'^[A-ZÄÖÜ]').hasMatch(bare[i]) &&
      !_pronouns.contains(bare[i]) &&
      Determiner.parse(bare[i]) == null;

  bool isDeterminer(int i) =>
      i < bare.length &&
      (Determiner.parse(bare[i]) != null ||
          isOneOf(i, numbers) ||
          RegExp(r'^\d+$').hasMatch(bare[i]));

  bool isPreposition(int i) =>
      i < bare.length && (Prepositions.has(bare[i]) || isOneOf(i, _joined));

  /// Where the phrase beginning at [i] ends: an article with its adjectives and
  /// noun, a pronoun, either with a preposition before it. Its words can stand
  /// in this order alone. Null: no such phrase.
  int? phraseEnd(int i) {
    var at = i;
    final joins = isPreposition(at);
    if (joins) {
      if (endsAt(at)) return null;
      at++;
    }
    if (at >= bare.length) return null;
    if (_pronouns.contains(bare[at]) && !hasNounAfter(at)) return at + 1;
    // ("am dritten Mai" has none.)
    if (joins || isDeterminer(at)) {
      if (isDeterminer(at)) {
        if (endsAt(at)) return null;
        at++;
      }
      while (at < bare.length &&
          !endsAt(at) &&
          inflected.hasMatch(bare[at]) &&
          hasNounAfter(at)) {
        at++;
      }
    }
    if (!isNoun(at)) return null;
    // "ein Glas Milch", but not "jeden Abend Schach".
    return !endsAt(at) && isOneOf(at, _measures) && isNoun(at + 1)
        ? at + 2
        : at + 1;
  }

  /// The phrase the word at [at] stands in ([phraseEnd]), or that word alone.
  Set<int> phraseAround(int at) {
    for (var from = at < 4 ? 0 : at - 4; from < at; from++) {
      final to = phraseEnd(from);
      if (to != null && to > at) return {for (var i = from; i < to; i++) i};
    }
    return {for (var i = at; i < (phraseEnd(at) ?? at + 1); i++) i};
  }

  /// The part of the sentence between two marks that the word at [at] stands
  /// in.
  ({int from, int to}) clauseAround(int at) {
    var from = at, to = at + 1;
    while (from > 0 && !endsAt(from - 1)) {
      from--;
    }
    while (!endsAt(to - 1)) {
      to++;
    }
    return (from: from, to: to);
  }

  /// Whether a noun follows the word at [i] with nothing but adjectives
  /// between.
  bool hasNounAfter(int i) {
    for (var j = i + 1; j < bare.length && !endsAt(j - 1); j++) {
      if (isNoun(j)) return true;
      if (!inflected.hasMatch(bare[j])) {
        return false;
      }
    }
    return false;
  }

  /// Whether the word at [i] is the sentence's verb: known as one, or right
  /// after the subject (or a question word) that opens the sentence.
  bool isVerb(int i) =>
      i >= 0 &&
      (Verbs.known(bare[i]) != null || i == 1 && (isSubject(0) || asks(0)));

  /// The cases the phrase or the pronoun at [i] may stand in, with no
  /// preposition before it; empty: there is none.
  Set<Case> casesAt(int i) {
    if (isPronoun(i)) {
      final word = bare[i].toLowerCase();
      final cases = {
        for (final row in Pronouns.rows) ...Pronouns.casesOf(word, row),
      };
      if (cases.isNotEmpty) return cases;
      return word == 'sich'
          ? const {Case.accusative, Case.dative}
          : const {Case.nominative};
    }
    const either = {Case.nominative, Case.accusative};
    // ("heute Abend")
    if (isOneOf(i - 1, days)) return const {};
    final end = phraseEnd(i);
    if (end == null) {
      const some = {'was', 'viel', 'mehr', 'etwas', 'nichts'};
      return isOneOf(i, some) ? either : const {};
    }
    final gender = Nouns.genderOf(bare[end - 1]);
    return switch (Determiner.parse(bare[i])) {
      final article? => {
        for (final place in article.places)
          if (gender == null || place.gender == gender) place.kase,
      },
      null => either,
    };
  }
}
