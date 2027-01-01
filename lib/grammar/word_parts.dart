/// "Wortbau" (2026-12-23): a word out of its parts. "Buch" is there; two dots
/// come over its u, "er" at its end, and "Bücher" goes into its sentence.
///
/// Made on the phone from a gap whose answers are forms of one word, so nothing
/// new is written, checked or downloaded. The letters its sign lights are the
/// parts, the rest is what they go on, and the other answers give the wrong
/// parts. Where those are too few, more come from other words of the rule, but
/// only where it is certain that no word comes of it that fits. Everything else
/// is null: the gap stays a gap.
library;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'asked_word.dart';
import 'forms.dart';
import 'scene.dart';
import 'why_wrong.dart';

/// Where a part goes on its word.
enum PartPlace {
  /// In front of it: "ge|schlafen".
  front,

  /// Between the halves of a verb that splits: "ein|ge|kauft".
  between,

  /// On its vowel: the dots of "Bücher", the i of "sprichst".
  vowel,

  /// At its end: "Kind|er".
  end,
}

/// A part on its tile.
@immutable
class PartTile {
  const PartTile(this.text, {this.home, this.trap});

  /// What it says: "er", "ge", "ie", or [dots].
  final String text;

  /// Where it belongs; null: nowhere on this word.
  final PartPlace? home;

  /// Where it can be put, and is wrong; null: nowhere.
  final PartPlace? trap;

  /// Everywhere it can be put.
  Set<PartPlace> get places => {?home, ?trap};

  /// The two dots that make ä, ö and ü.
  static const dots = '¨';
}

@immutable
class WordParts {
  const WordParts._(this._base, this._gap, this._rule, this.tiles);

  /// What [step] of [rule] asks so; null: it can't be asked.
  static WordParts? of(TopicStep step, {required String rule}) {
    if (step is! GapStep || step.options.first.contains(' ')) return null;
    final at = sentenceWords(step.sentence)
        .indexWhere((word) => word.contains('___'));
    final lit = step.show?.words.where((w) => w.at == at).firstOrNull;
    if (lit == null || lit.whole || lit.bare != step.options.first) return null;
    final base = _Base.of(lit.parts, rule: rule);
    final tiles = base == null ? null : _Tiles(base, step, rule).all;
    return tiles == null
        ? null
        : WordParts._(base!, step, rule, List.unmodifiable(tiles));
  }

  final _Base _base;
  final GapStep _gap;
  final String _rule;

  /// Its parts, in their order, then those that don't belong to it.
  final List<PartTile> tiles;

  /// The finished word, as it stands in its sentence.
  String get word => _gap.options.first;

  /// The word with nothing on it: "Buch", "einkauf", "Sprechst".
  String get stem => _base.stem;

  /// Where the halves of a verb that splits meet in [stem]; null: it is in one
  /// piece.
  int? get split => _base.split;

  /// The letter of [stem] that changes, or could; null: none does.
  int? get vowel => _base.vowel;

  /// The sentence it goes into, with `___` for it, and what that means; and
  /// the same with the word in it.
  String get sentence => _gap.sentence;
  String get en => _gap.en;
  String get full => sentence.replaceFirst('___', word);

  /// What the rule shows in the finished sentence.
  RuleShow? get show => _gap.show?.under(_rule);

  /// The noun whose plural it is; null: it is none.
  String? get singular =>
      _rule == 'plural.noun' &&
          RegExp('^(der|die|das) $stem,').hasMatch(_gap.show!.de)
      ? stem
      : null;

  /// What is asked, in German and in English.
  String get asks => switch (singular) {
    final noun? => 'Bau den Plural von „$noun“.',
    null => 'Bau das Wort.',
  };
  String get asksEn => switch (singular) {
    final noun? => 'Build the plural of “$noun”.',
    null => 'Build the word.',
  };

  /// The right parts, each at its place.
  Map<PartPlace, String> get parts => _base.parts;

  /// The word with the parts [on] it.
  String made(Map<PartPlace, String> on) => _base.made(on);

  /// Why [tile] is wrong at its [PartTile.trap], where that can be said: of the
  /// word as it would be with the rest of it right, but for its vowel, which is
  /// as it stands there ([on]). "Sohnen" is no word, and "Söhnen" is.
  RuleReason? whyNot(PartTile tile, Map<PartPlace, String> on) =>
      _Tiles(_base, _gap, _rule).why(
        _base.wrong(
          tile.text,
          tile.trap!,
          changed: on.containsKey(PartPlace.vowel),
        ),
      );

  /// What becomes of [letter] with [part] on it: "u" with dots is "ü"; "E" with
  /// "i" is "I".
  static String changed(String letter, String part) {
    final small = letter.toLowerCase();
    final to = part == PartTile.dots ? _dotted[small]! : part;
    return letter == small ? to : to[0].toUpperCase() + to.substring(1);
  }

  static const _dotted = {'a': 'ä', 'o': 'ö', 'u': 'ü'};

  /// So many letters of its own a word has at least, and so many tiles there
  /// are.
  static const least = 3, fewest = 3;
}

/// A word without its parts, and these.
class _Base {
  const _Base(this.stem, this.parts, {this.split, this.vowel});

  final String stem;
  final int? split, vowel;

  /// The right ones, each at its place.
  final Map<PartPlace, String> parts;

  /// The word whose lit [pieces] are its parts; null: they are something else.
  static _Base? of(List<WordPart> pieces, {required String rule}) {
    // (An i, ie or ä is a verb's own vowel, changed; any other ä has got its
    // dots.)
    final verb = rule.startsWith('conjugation.');
    var stem = '';
    int? split, vowel;
    final parts = <PartPlace, String>{};
    for (final (i, WordPart(:text, :lit)) in pieces.indexed) {
      if (!lit) {
        stem += text;
        continue;
      }
      final part = text.toLowerCase();
      final was = switch (part) {
        'ä' => 'a',
        'ö' when !verb => 'o',
        'ü' when !verb => 'u',
        'i' || 'ie' when verb => 'e',
        _ => null,
      };
      final place = was != null
          ? PartPlace.vowel
          : i > 0 && i == pieces.length - 1
          ? PartPlace.end
          : part != 'ge'
          ? null
          : i == 0
          ? PartPlace.front
          : PartPlace.between;
      if (place == null || parts.containsKey(place)) return null;
      parts[place] = was != null && !verb ? PartTile.dots : part;
      if (place == PartPlace.between) split = stem.length;
      if (was != null) {
        vowel = stem.length;
        stem += text == part ? was : was.toUpperCase();
      }
    }
    if (stem.length < WordParts.least || !_letters.hasMatch(stem)) return null;
    if (rule == 'plural.noun') vowel ??= _open.firstMatch(stem)?.start;
    return _Base(stem, parts, split: split, vowel: vowel);
  }

  static final _letters = RegExp(r'^[A-Za-zÄÖÜäöüß]+$');

  /// The letter of a noun that could have two dots: "Hund", "Sprache"; not
  /// "Auto", "Freund" or "Student".
  static final _open = RegExp(
    r'(?<![aeouä])(au|[aou])[^aeiouäöü]+(e[lnr]?)?$',
    caseSensitive: false,
  );

  String made(Map<PartPlace, String> on) {
    final at = vowel, cut = split ?? 0, change = on[PartPlace.vowel];
    final letters = [
      for (final (i, letter) in stem.split('').indexed)
        i == at && change != null ? WordParts.changed(letter, change) : letter,
    ];
    return [
      ?on[PartPlace.front],
      ...letters.take(cut),
      ?on[PartPlace.between],
      ...letters.skip(cut),
      ?on[PartPlace.end],
    ].join();
  }

  /// The word with [part] at [place], and the rest of it right: its vowel only
  /// where it is [changed] by then.
  String wrong(String part, PartPlace place, {required bool changed}) {
    final on = {...parts};
    if (!changed) on.remove(PartPlace.vowel);
    if (part == parts[PartPlace.between]) on.remove(PartPlace.between);
    return made(on..[place] = part);
  }

  /// What [form] has at its end where this word has its own; null: it is a form
  /// of another word. Only their vowels may be others ("liest" and "les"), and a
  /// "ge" doesn't count.
  String? endOf(String form) {
    String bare(String word) => word.startsWith('ge') && !stem.startsWith('ge')
        ? word.substring(2)
        : word;
    var word = bare(form.split(' ').last.toLowerCase());
    var own = stem.toLowerCase();
    if (split case final cut?) {
      if (!word.startsWith(own.substring(0, cut))) return null;
      word = bare(word.substring(cut));
      own = own.substring(cut);
    }
    if (word.startsWith(own)) return word.substring(own.length);
    if (own.startsWith(word)) return '';
    var a = 0, b = 0;
    while (a < own.length) {
      final mine = _vowels.matchAsPrefix(own, a);
      final other = _vowels.matchAsPrefix(word, b);
      if (mine != null && other != null) {
        a = mine.end;
        b = other.end;
      } else if (b < word.length && own[a] == word[b]) {
        a++;
        b++;
      } else {
        return null;
      }
    }
    return word.substring(b);
  }

  static final _vowels = RegExp('[aeiouäöü]+');
}

/// The tiles for a word: its parts, and some that aren't.
class _Tiles {
  _Tiles(this.base, this.gap, this.rule);

  final _Base base;
  final GapStep gap;
  final String rule;

  String get _answer => gap.options.first;
  Iterable<String> get _others => gap.options.skip(1);
  bool get _participle =>
      rule == 'tense.participle' || rule.startsWith('passive.');

  /// Null: such a word isn't built, or too few parts are certain to be wrong.
  List<PartTile>? get all {
    final wrong = rule == 'conjugation.stem_change' ? _changes() : _ends();
    if (wrong == null) return null;
    final tiles = [
      for (final MapEntry(key: place, value: part) in base.parts.entries)
        PartTile(
          part,
          home: place,
          // (What belongs between the halves is often put before them.)
          trap: place == PartPlace.between ? PartPlace.front : null,
        ),
      ...wrong,
    ];
    return tiles.length < WordParts.fewest ? null : tiles;
  }

  /// Why [word] is wrong. Of one that is none of the exercise's own answers only
  /// what is certain is said.
  RuleReason? why(String word) => WhyWrong.word(
    rule: rule,
    answer: _answer,
    chosen: word,
    sentence: gap.sentence,
    options: _others,
    show: gap.show,
    typed: !_others.contains(word),
  );

  /// Beside a verb's own change the two others that German has.
  List<PartTile>? _changes() {
    final own = base.parts[PartPlace.vowel];
    final verb = Verbs.infinitiveOf(gap.options, of: _answer);
    final form = Verbs.formOf(_answer, verb);
    if (own == null || verb == null || form == null) return null;
    final stem = verb.replaceFirst(RegExp(r'e?n$'), '');
    if (!base.stem.toLowerCase().startsWith(stem)) return null;
    // ("Du schliefst" is as right as "du schläfst".)
    if (form.persons.contains(Person.du) && Verbs.pastVowel(verb) != null) {
      return null;
    }
    return [
      for (final change in const ['ä', 'i', 'ie'])
        if (change != own) PartTile(change, trap: PartPlace.vowel),
    ];
  }

  /// The endings of the wrong answers, a "ge" too many, and as many of [_more]
  /// as it takes.
  List<PartTile>? _ends() {
    final more = _more, own = base.parts[PartPlace.end];
    // (The rest of "gewonnen" is nothing to build on.)
    if (more == null || _participle && own == null) return null;
    final wrong = <String, PartPlace>{};
    for (final other in _others) {
      final end = base.endOf(other);
      if (end == null) {
        // (Another word: "nicht" beside "keine". Of a participle it is the same
        // verb with other letters: "mitnehmt".)
        if (_participle) continue;
        return null;
      }
      if (_participle &&
          other.startsWith('ge') &&
          !base.parts.containsValue('ge')) {
        wrong['ge'] = PartPlace.front;
      }
      if (end.isNotEmpty && end != own) wrong[end] = PartPlace.end;
    }
    // (With "ge" and "t" there is one other ending, "en".)
    final enough = _participle ? WordParts.fewest - base.parts.length : 2;
    for (final part in more) {
      if (wrong.length >= enough) break;
      final place = part == PartTile.dots ? PartPlace.vowel : PartPlace.end;
      if (part != own && !wrong.containsKey(part) && _isWrong(part, place)) {
        wrong[part] = place;
      }
    }
    return [
      for (final MapEntry(key: part, value: place) in wrong.entries)
        PartTile(part, trap: place),
    ];
  }

  /// What other words of the rule have, in the order it is taken; null: its
  /// words aren't built.
  List<String>? get _more {
    final stem = base.stem, own = base.parts[PartPlace.end];
    final e = stem.endsWith('e');
    return switch (rule) {
      'plural.noun' => [
        if (base.vowel != null && !base.parts.containsKey(PartPlace.vowel))
          PartTile.dots,
        if (!RegExp(r'[sßxz]$').hasMatch(stem)) 's',
        if (e || RegExp(r'e[lr]$').hasMatch(stem))
          'n'
        else if (!stem.endsWith('en')) ...[
          'en',
          'er',
          'e',
        ],
      ],
      // ("Am schnellste", as in "der schnellste".)
      'comparison.form' => [
        own != null && own.endsWith('n')
            ? own.substring(0, own.length - 1)
            : 'e',
      ],
      _ when _participle => [e ? 'n' : 'en', 't'],
      'tense.modal_past' => const ['te', 'ten', 'tet'],
      'conjugation.imperative' => const ['e', 'st'],
      'conjugation.ending' => [
        'st',
        't',
        if (!e) ...['en', 'e'],
      ],
      'adjective.ending' ||
      'article.dieser' ||
      'article.possessive' ||
      'case.accusative' ||
      'case.accusative_preposition' ||
      'case.dative_preposition' ||
      'case.dative_verb' ||
      'case.two_way_preposition' ||
      'phrase.es_gibt' =>
        e ? const ['r', 'm', 'n', 's'] : const ['er', 'em', 'en', 'e'],
      _ => null,
    };
  }

  /// Whether [part], which another word has at [place], is certain to make none
  /// that fits.
  bool _isWrong(String part, PartPlace place) {
    final word = base.wrong(part, place, changed: true);
    if (rule == 'plural.noun') {
      final plain = base.wrong(part, place, changed: false);
      return Nouns.isNoPlural(word, base.stem) &&
          Nouns.isNoPlural(plain, base.stem);
    }
    if (rule == 'comparison.form') return true;
    // ("Gesalzt" and "gesalzen": both are said.)
    if (_participle) return !const {'hau', 'salz', 'spalt'}.contains(base.stem);
    final asked = AskedWord(
      rule: rule,
      sentence: gap.sentence,
      answer: _answer,
      chosen: word,
      options: gap.options,
      show: gap.show!.de,
    );
    if (rule.startsWith('conjugation.') || rule.startsWith('tense.')) {
      final verb = asked.infinitive ?? '${base.stem}en'.toLowerCase();
      final answer = Verbs.formOf(_answer, verb);
      final form = Verbs.formOf(word, verb);
      return answer != null &&
          (form == null || !form.persons.any(answer.persons.contains));
    }
    // An article of another gender: the case can be another one, too ("auf den
    // Tisch", "auf dem Tisch").
    final own = Determiner.parse(_answer), form = Determiner.parse(word);
    final noun = asked.noun;
    if (own == null || form == null || noun == null) return false;
    final genders = {
      for (final place in own.places)
        if (asked.allows(place)) place.gender,
    };
    return genders.isNotEmpty &&
        !form.places.any((place) => genders.contains(place.gender)) &&
        // ("Deine Spiegel" are several, and right.)
        !(RegExp(r'(e[lnr]|chen|lein)$').hasMatch(noun) &&
            form.places.any((place) => place.gender == Gender.plural));
  }
}
