/// "Warum?" (2026-12-23): a finished sentence with one part of it lit, and the
/// question which word decides about that. "Ich helfe mein[em] Bruder." Welches
/// Wort braucht hier den Dativ? The learner draws a line from the one to the
/// other.
///
/// Made on the phone from an exercise whose sign is a line, so nothing new is
/// written, checked or downloaded: the sign knows both ends of it. Asked only
/// where the question has one clear answer; what else is right about it counts,
/// too. Everything else is null.
library;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'forms.dart';
import 'round_line.dart';
import 'scene.dart';
import 'sentence_reading.dart';

@immutable
class DecidingWord {
  const DecidingWord._({
    required this.sentence,
    required this.en,
    required this.show,
    required this.right,
    required this.asks,
    required this.asksEn,
  });

  /// The finished sentence, and what it means.
  final String sentence, en;

  /// The rule's line in it: from the word that decides, its first, to what
  /// that decides. The others are lit from the start.
  final RuleShow show;

  /// The words that are an answer, by their places from 0.
  final Set<int> right;

  /// The question.
  final String asks, asksEn;

  /// How to answer it.
  static const howEn = 'Draw a line to it, or tap it.';

  /// A sentence has at least so many words: with fewer there is nothing to look
  /// for.
  static const least = 4;

  int get by => show.words.first.at;

  /// The words that are lit.
  Set<int> get lit => {for (final word in show.words.skip(1)) word.at};

  /// What [step] of [rule] asks so; null: it can't be asked.
  static DecidingWord? of(TopicStep step, {required String rule}) {
    final RoundLine(:text, :en, :show) = RoundLine.of(step: step, rule: rule);
    if (show == null || show.sign != RuleSign.link) return null;
    final words = SentenceReading.of(text);
    if (words.all.length < least) return null;
    final line = _Line(show, words);
    // (The same word twice: which of them it was wouldn't be clear.)
    if (line.stands(words.bare[line.by]) > 1) return null;
    final lit = words.bare[line.lit];
    final (right, (de, enOf)) = switch (rule) {
      'case.pronoun' => switch (show.de) {
        final de when de.contains('Akkusativ') => (
          line.asksFor(Case.accusative),
          _accusative,
        ),
        final de when de.contains('Dativ') => (
          line.asksFor(Case.dative),
          _dative,
        ),
        _ => (null, _dative),
      },
      'phrase.es_gibt' => (line.asksFor(Case.accusative), _accusative),
      'reflexive.pronoun' => (line.itself(), _belongs(lit)),
      'pronoun.subject' => (line.stoodFor(), _belongs(lit)),
      'adjective.ending' || 'article.dieser' => (line.phrase(), _belongs(lit)),
      'relative.pronoun' => (
        line.itsNoun(),
        ('Wofür steht hier „$lit“?', 'What does “$lit” stand for here?'),
      ),
      'case.genitive_preposition' => (
        {line.by},
        (
          // ("braucht" would be said of "Regens", too: that one is the
          // genitive.)
          'Welches Wort verlangt hier den Genitiv?',
          'Which word asks for the genitive here?',
        ),
      ),
      'preposition.verb' => (
        line.verb(),
        ('Zu welchem Verb gehört „$lit“?', 'Which verb does “$lit” belong to?'),
      ),
      'question.word' => (
        line.answer(),
        (
          'Welches Wort ist die Antwort auf „${line.question()}“?',
          'Which word answers “${line.question()}”?',
        ),
      ),
      _ when rule.startsWith('case.accusative') => (
        line.asksFor(Case.accusative),
        _accusative,
      ),
      _ when rule.startsWith('case.dative_') => (
        line.asksFor(Case.dative),
        _dative,
      ),
      _ when rule.startsWith('conjugation.') => (line.subject(), _belongs(lit)),
      _ when rule.startsWith('tense.') => (
        line.when(),
        ('Welches Wort sagt, wann?', 'Which word says when?'),
      ),
      // (Of a possessive, "nicht" or "kein", a place or a date the line doesn't
      // say what a single word could answer.)
      _ => (null, _dative),
    };
    // ("Sie hat sich rasiert.": where every word is an answer, there is nothing
    // to find.)
    if (right == null || {...right, ...line.shown}.length >= words.all.length) {
      return null;
    }
    return DecidingWord._(
      sentence: text,
      en: en,
      show: show,
      right: Set.unmodifiable(right),
      asks: de,
      asksEn: enOf,
    );
  }

  static const _dative = (
    'Welches Wort braucht hier den Dativ?',
    'Which word asks for the dative here?',
  );
  static const _accusative = (
    'Welches Wort braucht hier den Akkusativ?',
    'Which word asks for the accusative here?',
  );
  static (String, String) _belongs(String lit) =>
      ('Zu welchem Wort gehört „$lit“?', 'Which word does “$lit” belong to?');
}

/// A rule's line in its sentence. Each of its questions gives the words that
/// answer it, or null where it isn't clear.
class _Line {
  _Line(this.show, this.words);

  final RuleShow show;
  final SentenceReading words;

  /// The word that decides, and the first of those it decides about.
  late final int by = show.words.first.at, lit = show.words[1].at;

  /// All the words that are lit.
  Set<int> get shown => {for (final word in show.words.skip(1)) word.at};

  List<String> get bare => words.bare;

  int stands(String word) =>
      bare.where((w) => w.toLowerCase() == word.toLowerCase()).length;

  // ---- Cases -------------------------------------------------------------------

  /// What asks for [kase] at the lit word: a verb, or a preposition. Null where
  /// something else in the sentence asks for it as well ("Er fährt mit dem
  /// Fahrrad zur Arbeit.").
  Set<int>? asksFor(Case kase) {
    // (Where the preposition was the gap, the sign goes the other way.)
    if (Prepositions.has(bare[lit])) return null;
    final byPreposition = Prepositions.has(bare[by]);
    // The cases of whatever else stands there.
    final others = <Set<Case>>[];
    for (var i = 0; i < bare.length; i++) {
      if (i == by) continue;
      if (i != lit) {
        if (words.isPreposition(i) && !words.endsAt(i)) {
          if (_takes(i, kase)) return null;
        } else if (words.casesAt(i) case final cases when cases.isNotEmpty) {
          others.add(cases);
        } else {
          continue;
        }
      }
      // (What follows is in the same phrase.)
      if (!words.isPronoun(i)) i = (words.phraseEnd(i) ?? i + 1) - 1;
    }
    // ("sein" has no accusative, and a verb that helps one may help more.)
    if (byPreposition
        ? kase == Case.dative || !_has('sein')
        : kase == Case.accusative) {
      const who = {Case.nominative};
      final sure = others.any((cases) => setEquals(cases, who));
      var open = 0;
      for (final cases in others) {
        if (!cases.contains(kase)) continue;
        // (Beside "ich" nothing else is who it is about.)
        if (!sure && cases.contains(Case.nominative)) {
          open++;
        } else if (byPreposition || !cases.contains(Case.dative)) {
          return null;
        }
      }
      if (open > 1) return null;
    }
    return {
      by,
      // ("es gibt" is one thing.)
      if (bare[by].toLowerCase() == 'gibt')
        for (final i in [by - 1, by + 1])
          if (words.isOneOf(i, const {'es'})) i,
      if (!byPreposition) ..._restOfVerb(by),
    };
  }

  /// Whether the preposition at [i] may ask for [kase] here.
  bool _takes(int i, Case kase) {
    final word = bare[i].toLowerCase();
    if (_withArticle[word] case final its?) return its == kase;
    if (Prepositions.caseOf(word) case final its?) return its.kase == kase;
    // (an, in, vor: the word after it says which, if it has one form for it.)
    return Prepositions.has(word) &&
        (Determiner.parse(bare[i + 1])?.places.any((p) => p.kase == kase) ??
            true);
  }

  static const _withArticle = {
    'am': Case.dative,
    'beim': Case.dative,
    'im': Case.dative,
    'vom': Case.dative,
    'zum': Case.dative,
    'zur': Case.dative,
    'ans': Case.accusative,
    'ins': Case.accusative,
  };

  bool _has(String verb) => bare.any((w) => Verbs.known(w)?.verb == verb);

  // ---- Verbs -------------------------------------------------------------------

  /// The verb a preposition belongs to. ("stolz auf": that is none.)
  Set<int>? verb() => _has('sein') ? null : {by, ..._restOfVerb(by)};

  /// The rest of the verb at [at]: "hat" with "gefunden", "an" with "rufe".
  Iterable<int> _restOfVerb(int at) sync* {
    final (:from, :to) = words.clauseAround(at);
    if (at == to - 1) {
      for (var i = from; i < at; i++) {
        if (const {'haben', 'sein'}.contains(Verbs.known(bare[i])?.verb)) {
          yield i;
        }
      }
    } else if (words.isPrefix(to - 1)) {
      yield to - 1;
    }
  }

  /// Whether the word at [i] is a verb at the end of its part of the sentence:
  /// "kann … schwimmen", "hat … gefragt".
  bool _verbAtEnd(int i) =>
      _infinitive.hasMatch(bare[i]) && !_noVerbs.contains(bare[i]) ||
      (_has('haben') || _has('sein')) && _participle.hasMatch(bare[i]);
  static final _infinitive = RegExp(r'^([a-zäöüß]+(en|eln|ern)|sein|tun)$');
  static final _participle = RegExp(
    r'^(([a-zäöüß]*ge|be|emp|ent|er|ver|zer)[a-zäöüß]+|[a-zäöüß]+ier)t$',
  );
  static const _noVerbs = {
    'draußen', 'gestern', 'gern', 'morgen', 'oben', 'selten', 'unten', //
    'zusammen',
  };

  /// Who the lit verb is about. Null where it goes with something else as
  /// well: "fängt … an", "möchte … sehen", "seht … euch", "wartest … auf",
  /// "habe … Zeit".
  Set<int>? subject() {
    final (:from, :to) = words.clauseAround(lit);
    if (by < from || by >= to || _alsoThem(from, to)) return null;
    final pronoun = words.isSubject(by);
    if (!pronoun && !words.isNoun(by) && by != from) return null;
    for (var i = from; i < to; i++) {
      if (i == by || i == lit) continue;
      if (!pronoun && words.isSubject(i) && words.isPronoun(i)) return null;
      if (words.isOneOf(i, _itselfOf(by)) || _isItsOwn(i)) return null;
      // ("mehr als Ziegen": those eat, too.)
      if (i > lit && words.isOneOf(i, const {'als', 'wie'})) return null;
    }
    final last = to - 1;
    if (last != lit &&
        (words.isPrefix(last) || last != by && _verbAtEnd(last))) {
      return null;
    }
    return pronoun ? {by} : words.phraseAround(by);
  }

  /// Whether the word at [i] is the lit verb's own preposition: "warten auf".
  /// (The app asks about those as well, and then that is right.)
  bool _isItsOwn(int i) => switch (_verbsWith[bare[i].toLowerCase()]) {
    final stems? => RegExp('^($stems)').hasMatch(bare[lit].toLowerCase()),
    null => false,
  };
  static const _verbsWith = {
    'an': 'denk|erinner|glaub',
    'auf': 'antwort|fall|fäll|freu|hoff|pass|wart',
    'aus': 'besteh',
    'für': 'dank|entschuldig|interessier',
    'mit': 'red|sprech|sprich|telefonier|treff|triff',
    'nach': 'frag|such',
    'über': 'freu|lach|red|sprech|sprich',
    'um': 'bitt|geh|kümmer',
    'von': 'erzähl|halt|hält|red|sprech|sprich|träum',
    'zu': 'gehör',
  };

  /// "Wir setzen uns beide": it goes with that as well.
  bool _alsoThem(int from, int to) =>
      [for (var i = from; i < to; i++) i]
          .any((i) => words.isOneOf(i, const {'alle', 'beide', 'selbst'}));

  Set<String> _itselfOf(int subject) => switch (bare[subject].toLowerCase()) {
    'ich' => const {'mich', 'mir'},
    'du' => const {'dich', 'dir'},
    'wir' => const {'uns'},
    'ihr' => const {'euch'},
    _ => const {'sich'},
  };

  /// Who "sich" is. It belongs to its verb, too ("sich freuen"): nobody is told
  /// that this is wrong.
  Set<int>? itself() {
    final (:from, :to) = words.clauseAround(lit);
    final verb = _alsoThem(from, to) ? null : _verbOf(by);
    return verb == null ? null : {by, ...verb};
  }

  /// What "er" stands for. (And "er" goes with its verb.) Null where the line
  /// comes from that verb and somebody is called by name, too: "Hallo, Tim!
  /// Hast du Zeit?"
  Set<int>? stoodFor() {
    final (:from, :to) = words.clauseAround(lit);
    if (by >= from && by < to) {
      for (var i = 0; i < bare.length; i++) {
        final elsewhere = i < from || i >= to;
        if (elsewhere && (words.isNoun(i) || i == 0 && !words.isPronoun(i))) {
          return null;
        }
      }
    }
    final verb = _verbOf(lit);
    return verb == null ? null : {...words.phraseAround(by), ...verb};
  }

  /// The verb of the subject at [at]: "habe … rasiert", "ausruhen" with "will"
  /// before it. None for an imperative: that is itself the verb. Null: it isn't
  /// clear which one it is.
  Set<int>? _verbOf(int at) {
    if (!words.isSubject(at) && !words.asks(at)) return const {};
    final (:from, :to) = words.clauseAround(at);
    final last = to - 1;
    if (words.isOneOf(from, const {'dass', 'ob', 'weil', 'wenn'})) {
      return {last};
    }
    final first = at == from ? at + 1 : at - 1;
    if (last == first || !_verbAtEnd(last)) {
      return {first, ..._restOfVerb(first)};
    }
    return Verbs.known(bare[first]) == null
        ? null
        : {last, ..._restOfVerb(last)};
  }

  // ---- Phrases -----------------------------------------------------------------

  /// The noun a relative clause is about, with what belongs to it: "einen |
  /// Bruder", der …
  Set<int> itsNoun() => words.phraseAround(by);

  /// The other words of the phrase the lit one stands in: "das | neue | Auto".
  /// Null behind a preposition: that decides about its ending as well.
  Set<int>? phrase() {
    if (!words.hasNounAfter(lit)) return null;
    var from = lit;
    for (var i = lit - 1; i >= 0 && !words.endsAt(i); i--) {
      if (words.isDeterminer(i) ||
          words.isOneOf(i, const {'etwas', 'mehr', 'viel', 'wenig'}) ||
          _withArticle.containsKey(bare[i].toLowerCase())) {
        from = i;
        break;
      }
      if (!SentenceReading.inflected.hasMatch(bare[i])) break;
    }
    if (from > 0 && Prepositions.has(bare[from - 1])) return null;
    var to = lit + 1;
    while (!words.isNoun(to)) {
      to++;
    }
    return {
      for (var i = from; i <= to; i++)
        if (i != lit) i,
    };
  }

  /// The words that answer a question: all of a short answer ("Um neun Uhr.",
  /// "Einmal pro Tag."), and what belongs together in a whole sentence ("Das
  /// ist Anna."). Null where the line stays within the question: "Wie viel Geld
  /// hast du?"
  Set<int>? answer() {
    final (:from, :to) = words.clauseAround(by);
    if (lit >= from && lit < to) return null;
    final all = {for (var i = from; i < to; i++) i};
    final short = all.every(
      (i) =>
          words.isNoun(i) ||
          words.isDeterminer(i) ||
          words.isPreposition(i) ||
          words.isOneOf(i, const {'pro'}),
    );
    return short ? all : words.phraseAround(by);
  }

  /// All of the question word that the lit one is part of: "Wie viele".
  String question() => [
    if (words.isOneOf(lit - 1, const {'wie'})) bare[lit - 1],
    bare[lit],
  ].join(' ');

  // ---- Time --------------------------------------------------------------------

  /// What says when: "gestern Abend", "letzte Woche", "als Kind". Null where it
  /// is something else that decides, or where more than that speaks of time.
  Set<int>? when() {
    if (!words.isOneOf(by, SentenceReading.days) &&
        !words.isOneOf(by, _then) &&
        !_isTime(by)) {
      return null;
    }
    final right = {
      ...words.phraseAround(by),
      if (by > 0 && _whichTime.hasMatch(bare[by - 1])) by - 1,
      if (words.isOneOf(by, SentenceReading.days) && _isTime(by + 1)) by + 1,
      if (words.isOneOf(by - 1, SentenceReading.days)) by - 1,
    };
    for (var i = 0; i < bare.length; i++) {
      if (right.contains(i)) continue;
      if (_isTime(i) ||
          words.isOneOf(i, SentenceReading.days) ||
          words.isOneOf(i, _then) ||
          words.isOneOf(i, _howOften)) {
        return null;
      }
    }
    return right;
  }

  static const _then = {'bald', 'damals', 'früher', 'jetzt', 'später'};
  static const _howOften = {'eher', 'immer', 'manchmal', 'nie', 'oft'};
  static final _whichTime = RegExp(r'^([Ll]etzt|[Nn]ächst|[Vv]orig)e[nrs]?$');

  /// A noun that is a time; a child only is one in "als Kind".
  bool _isTime(int i) =>
      words.isNoun(i) && _times.hasMatch(bare[i]) ||
      words.isOneOf(i, const {'kind'}) && words.isOneOf(i - 1, const {'als'});
  static final _times = RegExp(
    r'^(Tage?n?|Wochen?|Monate?n?|Jahre?n?|Stunden?|Minuten?|Uhr|Nacht|'
    r'(Vor|Nach)?[Mm]ittag|Morgen|Abend|Wochenende|'
    r'Frühstück|(Mittag|Abend)essen|'
    r'Frühling|Sommer|Herbst|Winter|'
    r'Januar|Februar|März|April|Mai|Juni|Juli|August|'
    r'(Sept|Nov|Dez)ember|Oktober|'
    r'(Mon|Diens|Donners|Frei|Sams|Sonn)tag|Mittwoch)$',
  );
}
