/// "Satzbahn" (2026-12-23): one word of a finished sentence is loose, and the
/// learner puts it where it belongs. "Ich schlafe, weil ich müde." Wohin kommt
/// „bin“?
///
/// Made on the phone from an exercise whose sign is about a word's place, so
/// nothing new is written, checked or downloaded. It is judged by the sentence
/// each place makes. Wrong is only what is certain: what people say as well
/// ("Wir sind gefahren mit dem Zug.") is nearly right, and a sentence that has
/// a second right order isn't asked at all.
library;

import 'package:flutter/foundation.dart';

import '../review/review_scheduler.dart' show Recall;
import '../topics/topic_models.dart';
import 'forms.dart';
import 'round_line.dart';
import 'scene.dart';
import 'sentence_reading.dart';

/// A place the loose word can take.
@immutable
class RailPlace {
  const RailPlace(this.sentence, this.counts, [this.why]);

  /// The sentence it makes there. Its capital letter and its full stop go with
  /// the place, not with the word.
  final String sentence;

  /// How it counts to put it there.
  final Recall counts;

  /// Of a wrong one: where the word stands.
  final RuleReason? why;
}

/// The sentence before a new word came into it and knocked another one loose:
/// "Ich schlafe, denn ich bin müde." [words]: each with the one of the others
/// that it is; null: it is the loose one.
typedef RailBefore = ({List<({String text, int? other})> words, int added});

@immutable
class LooseWord {
  LooseWord._({
    required this.others,
    required this.word,
    required this.mark,
    required this.from,
    required this.to,
    required this.at,
    required Recall Function(int place) counts,
    this.en = '',
    this.show,
    this.before,
  }) {
    final right = _sentenceAt(at);
    places = List.unmodifiable([
      for (var place = from; place <= to; place++)
        switch ((_sentenceAt(place), counts(place))) {
          // (Between two words that are the same it is the same sentence.)
          (final sentence, _) when sentence == right => RailPlace(
            sentence,
            Recall.knew,
          ),
          (final sentence, Recall.notYet) => RailPlace(
            sentence,
            Recall.notYet,
            _stands(place),
          ),
          (final sentence, _) => RailPlace(sentence, Recall.nearly),
        },
    ]);
  }

  /// What [step] of [rule] asks so; null: it can't be asked.
  static LooseWord? of(TopicStep step, {required String rule}) {
    // ("nicht" and "gern" are never something to place.)
    if (rule == 'negation.nicht_position') return null;
    final RoundLine(:text, :en, :show) = RoundLine.of(step: step, rule: rule);
    if (show == null) return null;
    final loose = switch (show.sign) {
      RuleSign.bracket => show.words.last,
      // (Not the one under "1": "Du sprichst Deutsch?" is said as well.)
      RuleSign.place =>
        show.words.where((w) => w.tag == '2' || w.tag == 'Ende').firstOrNull,
      _ => null,
    };
    final words = SentenceReading.of(text);
    if (loose == null || words.all.length <= least) return null;
    // ("Kennst du das Lied, läuft das gerade?": that is two questions, and right.)
    if (rule == 'relative.pronoun' && words.all.last.endsWith('?')) return null;
    final order = _Order(words, show, loose.at);
    if (!order.isClear) return null;
    // ("Achtung, nass! Die Wand darf nicht berührt werden.": the word that opens
    // the second sentence would need a capital letter in the middle of a line.)
    if (order.from > 0 &&
        RegExp(r'[.!?…]$').hasMatch(words.all[order.from - 1])) {
      return null;
    }
    return LooseWord._cut(
      words,
      loose.at,
      from: order.from,
      en: en,
      // (The sign is about it: it is a verb, or asks.)
      small: show.words.first.at == 0,
      show: show,
      counts: order.countsAt,
      before: step is ChangeStep ? _beforeOf(step, loose.at) : null,
    );
  }

  /// One of the learner's own sentences in which only a word's place was wrong:
  /// what they [said], and what is [correct]. Null: it is another mistake.
  static LooseWord? ofOwn({
    required String said,
    required String correct,
    String en = '',
  }) {
    List<String> plain(Iterable<String> words) => [
      for (final word in words) bareWord(word).toLowerCase(),
    ];
    final words = SentenceReading.of(correct);
    final theirs = [...sentenceWords(said)];
    final mine = plain(theirs), its = plain(words.all);
    if (its.length != mine.length || its.length <= least) return null;
    // Each word that makes the one out of the other when it stands elsewhere: of
    // two neighbours the wrong way round, either does.
    final moves = <({int at, int stood})>[];
    for (var at = 0; at < its.length; at++) {
      if (_never.contains(its[at])) continue;
      final (:from, :to) = words.clauseAround(at);
      final others = [...its]..removeAt(at);
      for (var stood = from; stood < to; stood++) {
        if (stood == at || its[stood] == its[at]) continue;
        if (listEquals([...others]..insert(stood, its[at]), mine)) {
          moves.add((at: at, stood: stood));
        }
      }
    }
    // (The rules are about the verb, and about what ends the sentence.)
    var best = moves;
    for (final like in <bool Function(int at)>[
      (at) => !words.isPronoun(at) && !words.isNoun(at),
      words.isVerb,
      words.endsAt,
    ]) {
      final some = [
        for (final m in best)
          if (like(m.at)) m,
      ];
      if (some.isNotEmpty) best = some;
    }
    if (best.length != 1) return null;
    final move = best.single;
    // (Theirs began with another word: so this one stands inside it.)
    final opens = move.at == 0 ? move.stood : (move.stood == 0 ? 1 : 0);
    return LooseWord._cut(
      words,
      move.at,
      from: words.clauseAround(move.at).from,
      en: en,
      small: opens > 0 && RegExp('^[a-zäöü]').hasMatch(theirs[opens]),
      // (What is known to be wrong is where they had it.)
      counts: (place) => place == move.stood ? Recall.notYet : Recall.nearly,
    );
  }

  /// [words] without the one at [at].
  factory LooseWord._cut(
    SentenceReading words,
    int at, {
    required int from,
    required String en,
    required bool small,
    required Recall Function(int place) counts,
    RuleShow? show,
    RailBefore? before,
  }) {
    var to = at;
    while (!words.endsAt(to)) {
      to++;
    }
    final last = words.all[to];
    final mark = _mark.stringMatch(last) ?? '';
    final all = [...words.all]
      ..[to] = last.substring(0, last.length - mark.length);
    if (from == 0) {
      all[0] = _inside(words, all[0], en: en, small: small);
    }
    return LooseWord._(
      word: all.removeAt(at),
      others: List.unmodifiable(all),
      mark: mark,
      from: from,
      to: to,
      at: at,
      counts: counts,
      en: en,
      show: show,
      before: before,
    );
  }

  /// So many other words a sentence has at least: with fewer there is nothing to
  /// look for.
  static const least = 3;
  static const _never = {'nicht', 'gern', 'gerne'};
  static final _mark = RegExp(r'[,.!?;:…]+$');

  /// The other words, as they are written inside a sentence; whichever opens it
  /// has a capital letter ([opening]). A comma that isn't the end of the loose
  /// word's own clause stands with its word.
  final List<String> others;

  /// The loose word, written so, too; and what ends its clause, wherever it is.
  final String word, mark;

  /// The places it can take: before the other word [from], up to before [to]
  /// (behind the last one, as a rule). [at]: where it belongs.
  final int from, to, at;

  /// One for each of them.
  late final List<RailPlace> places;

  /// What it means, and what the rule draws in the finished sentence; null: a
  /// sentence of the learner's own.
  final String en;
  final RuleShow? show;

  /// How the sentence was before; null: it is asked right away.
  final RailBefore? before;

  RailPlace placeAt(int place) => places[place - from];
  String get sentence => placeAt(at).sentence;

  /// The question.
  String get asks => '${_new('Sag es mit „', '“. ')}Wohin kommt „$word“?';
  String get asksEn => '${_new('Say it with ', '. ')}Where does “$word” go?';
  String _new(String before, String after) => switch (this.before) {
    (words: _, :final added) => '$before${bareWord(others[added])}$after',
    null => '',
  };

  /// [word] as it is written at the beginning of a sentence.
  static String opening(String word) =>
      word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);

  /// The words of the sentence with the loose one at [place].
  List<String> wordsAt(int place) {
    final all = [...others]..insert(place, word);
    all[0] = opening(all[0]);
    all[to] += mark;
    return all;
  }

  String _sentenceAt(int place) => wordsAt(place).join(' ');

  RuleReason _stands(int place) {
    if (place == 0) {
      return (
        de: '„$word“ steht bei dir am Anfang.',
        en: 'You have “$word” at the beginning.',
      );
    }
    if (place == others.length) {
      return (
        de: '„$word“ steht bei dir am Ende.',
        en: 'You have “$word” at the end.',
      );
    }
    final after = bareWord(wordsAt(place)[place - 1]);
    return (
      de: '„$word“ steht bei dir direkt nach „$after“.',
      en: 'You have “$word” right after “$after”.',
    );
  }

  // ---- Its first word ----------------------------------------------------------

  /// The word that opens the sentence as it is written further inside: nouns,
  /// names and the polite "Sie" keep their capital. [small]: it is known to be
  /// none of those.
  static String _inside(
    SentenceReading words,
    String first, {
    required String en,
    required bool small,
  }) {
    final bare = words.bare.first;
    if (bare.isEmpty || RegExp(r'^[^A-ZÄÖÜ]').hasMatch(first)) return first;
    final polite =
        words.isOneOf(0, const {'sie', 'ihnen'}) &&
        RegExp(r'\byou\b', caseSensitive: false).hasMatch(en);
    final inside =
        small ||
        words.isPronoun(0) ||
        words.isDeterminer(0) ||
        words.isPreposition(0) ||
        words.asks(0) ||
        words.isOneOf(0, _openers) ||
        words.isOneOf(0, SentenceReading.days) ||
        Verbs.known(bare) != null ||
        // ("Frische Milch")
        SentenceReading.inflected.hasMatch(bare.toLowerCase()) &&
            words.hasNounAfter(0);
    return inside && !polite
        ? first[0].toLowerCase() + first.substring(1)
        : first;
  }

  /// What else opens a sentence and is no noun.
  static const _openers = {
    'ab', 'abends', 'alle', 'alles', 'also', 'als', 'außerdem', 'bald', //
    'bitte',
    'da', 'daher', 'damals', 'danach', 'dann', 'darum', 'dass', 'deshalb', //
    'deswegen', 'dienstags', 'donnerstags', 'dort', 'draußen', 'eigentlich', //
    'endlich', 'etwas', 'freitags', 'früher', 'genau', 'gleich', 'hier', //
    'hoffentlich', 'immer', 'jetzt', 'leider', 'links', 'manchmal', 'mehr', //
    'mittags', 'mittwochs', 'montags', 'morgens', 'nachts', 'natürlich', //
    'nichts', 'nie', 'niemals', 'noch', 'normalerweise', 'nun', 'nur', 'ob', //
    'oben', 'oft', 'plötzlich', 'rechts', 'samstags', 'schon', 'sehr', //
    'selten', 'so', 'sonntags', 'sonst', 'später', 'trotz', 'trotzdem', //
    'übermorgen', 'unten', 'viel', 'vielleicht', 'vormittags', 'wegen', //
    'weil', 'wenig', 'wenn', 'wieso', 'zuerst', 'zuletzt', 'zusammen',
  };

  // ---- Before --------------------------------------------------------------------

  /// The sentence a [step] changes, where all that happens to it is this: one
  /// word is new, and the one at [at] goes elsewhere. Null: more does.
  static RailBefore? _beforeOf(ChangeStep step, int at) {
    final was = step.from.words, now = [...step.to.words];
    if ([...was, ...now].any((w) => w.joins)) return null;
    final loose = now.removeAt(at).id;
    if (step.from.indexOf(loose) < 0) return null;
    bool same(SceneWord a, SceneWord b) =>
        bareWord(a.text).toLowerCase() == bareWord(b.text).toLowerCase();
    final words = <({String text, int? other})>[];
    int? added;
    var other = 0;
    bool isNew(int i) {
      if (added != null) return false;
      added = i;
      return true;
    }

    for (final word in was) {
      if (word.id == loose) {
        words.add((text: word.text, other: null));
        continue;
      }
      // (It came in before this one; or in its place, which it keeps.)
      if (other < now.length && now[other].id != word.id && isNew(other)) {
        other++;
      }
      if (other >= now.length || now[other].id != word.id) return null;
      if (!same(word, now[other]) && !isNew(other)) return null;
      words.add((text: word.text, other: other++));
    }
    if (other < now.length && isNew(other)) other++;
    return switch (added) {
      final added? when other == now.length => (
        words: List.unmodifiable(words),
        added: added,
      ),
      _ => null,
    };
  }
}

/// What is known about the order of a finished sentence, whose word at [at] is
/// loose, from the sign that is about its place.
class _Order {
  _Order(this.words, this.show, this.at);

  final SentenceReading words;
  final RuleShow show;
  final int at;

  bool get _bracket => show.sign == RuleSign.bracket;

  /// Of a bracket: the verb that opens it.
  int get _verb => show.words.first.at;

  /// The end of the rail: the clause the loose word is in, with the word that
  /// joins it to the one before.
  late final int from =
      show.words.where((w) => w.tag == '0').firstOrNull?.at ??
      words.clauseAround(at).from;

  /// Whether there is only the one right order.
  bool get isClear {
    // "Am Abend lese ich oder höre ich Musik": where the first clause doesn't
    // begin with who it is about, the second needn't either.
    if (words.isOneOf(from, const {'und', 'oder'}) && !words.isSubject(0)) {
      return false;
    }
    if (show.words.any((w) => w.tag == '2')) return true;
    // "Ich trinke gern Tee oder Kaffee": what is joined, or compared, may come
    // after the last verb.
    return words.endsAt(at) &&
        ![for (var i = from + 1; i < at; i++) i]
            .any((i) => words.isOneOf(i, const {'und', 'oder', 'als', 'wie'}));
  }

  /// How it counts to put the word at [place], which isn't its own.
  Recall countsAt(int place) {
    // "trotzdem er müde ist": some say it, for "obwohl".
    if (words.isOneOf(from, const {'trotzdem'}) && words.endsAt(place)) {
      return Recall.nearly;
    }
    if (!_bracket) return Recall.notYet;
    // "Wir sind gefahren mit dem Zug."
    if (_onlyPhrases(place)) return Recall.nearly;
    if (words.isPrefix(at)) return Recall.notYet;
    final asks = words.all.last.contains('?');
    // "Helfen kannst du mir?"
    if (place == 0 && _verb == 0 && asks) return Recall.nearly;
    // "Bier trinken kann man hier.", but not "Ich trinken kann hier Bier.", nor
    // "Hier werden darf nicht geraucht."
    if (place == _verb &&
        _verb > 0 &&
        !asks &&
        !_beginsWithWho &&
        !words.isOneOf(at, const {'werden'})) {
      return Recall.nearly;
    }
    return Recall.notYet;
  }

  /// Whether from the word at [i] on nothing comes before the loose one but
  /// phrases with a preposition.
  bool _onlyPhrases(int i) {
    var to = i;
    while (to < at) {
      final end = _phraseFrom(to);
      if (end == null || end > at) return false;
      to = end;
    }
    return i < at;
  }

  int? _phraseFrom(int i) {
    // ("zu viele Fehler")
    const much = {'viel', 'viele', 'wenig', 'wenige'};
    if (!words.isPreposition(i) || words.isOneOf(i + 1, much)) return null;
    final alone = // ("um sechs", "bis morgen", "von hier")
        words.isOneOf(i + 1, SentenceReading.numbers) ||
        words.isOneOf(i + 1, SentenceReading.days) ||
        words.isOneOf(i + 1, const {'da', 'dort', 'draußen', 'hier', 'oben'});
    return words.phraseEnd(i) ?? (alone ? i + 2 : null);
  }

  /// Whether the sentence begins with who it is about, and not with something
  /// else.
  bool get _beginsWithWho {
    final cases = words.casesAt(0);
    if (!cases.contains(Case.nominative)) return false;
    return cases.length == 1 ||
        words.isPronoun(0) ||
        !words.isSubject(_verb + 1);
  }
}
