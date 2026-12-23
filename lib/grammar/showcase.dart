/// What a rule's showcase does as one of its keys is pressed (2026-12-23):
/// which of the key's words go where in the sentence, what they make change
/// there, and what comes back to the key.
///
/// - What each state of the 42 live scenes does stands in a table
///   ([showcaseTable]), by the rule's key. `tool/showcase_data.dart` writes
///   it; nobody types it.
/// - An entry holds as long as the words it names stand where it says
///   ([StateCast.fits]). Where a scene was changed and it doesn't any more, a
///   general rule takes its place ([StateCast.general]): the words of the key
///   that stand in the sentence, as they are or with the same first three
///   letters, and an article together with its noun. If that finds nothing,
///   nothing flies.
///
/// Pure values. A place counts the sentence's words from 0, as a sign does
/// ([ShownWord.at]).
library;

import 'package:flutter/foundation.dart';

import 'scene.dart';
import 'showcase_table.g.dart';

/// A word of a key, and its places in the sentence ("Max und Anna": 0, 1, 2).
typedef GivenWord = ({String word, List<int> at});

/// A thin line the stage draws once the key's word has landed.
@immutable
class CastLine {
  const CastLine(
    this.from,
    this.to, {
    this.end = LineEnd.none,
    this.bracket = false,
    this.back = false,
  });

  final int from, to;
  final LineEnd end;

  /// It holds two verbs, under everything between them.
  final bool bracket;

  /// It is drawn from [to] back to [from]: what was pressed stands there, and
  /// a line always starts at the cause.
  final bool back;

  /// The place that decides.
  int get cause => back ? to : from;

  @override
  bool operator ==(Object other) =>
      other is CastLine &&
      other.from == from &&
      other.to == to &&
      other.end == end &&
      other.bracket == bracket &&
      other.back == back;

  @override
  int get hashCode => Object.hash(from, to, end, bracket, back);

  @override
  String toString() =>
      '$from${back ? ' < ' : ' > '}$to ${bracket ? 'bracket' : end.name}';
}

/// What happens as one state's key is pressed.
@immutable
class StateCast {
  const StateCast({
    this.words = const {},
    this.give = const [],
    this.turnsThere = false,
    this.keep = const {},
    this.lines = const [],
    this.form = const [],
    this.light,
  });

  /// The general rule, for a [frame] without an entry of its own.
  factory StateCast.general(SceneFrame frame) {
    final sentence = [for (final w in sentenceWords(frame.text)) bareWord(w)];
    final give = _giveOf(sentenceWords(frame.chip), sentence);
    final given = {for (final g in give) ...g.at};
    final show = frame.show;
    final shown = show?.words ?? const <ShownWord>[];
    final lines = switch (show?.sign) {
      RuleSign.link || RuleSign.bracket => [
        for (final to in shown.skip(1))
          CastLine(
            shown.first.at,
            to.at,
            end: show!.sign == RuleSign.link ? _endOf(show.de) : LineEnd.none,
            bracket: show.sign == RuleSign.bracket,
            back: given.contains(to.at) && !given.contains(shown.first.at),
          ),
      ],
      _ => const <CastLine>[],
    };
    // What the sign is about comes back, an article in its colour; without
    // one, what was put in.
    final back = {
      for (final w in shown)
        w.at: w.article != null && w.whole ? '[${w.word}]' : w.word,
      if (shown.isEmpty)
        for (final at in given) at: sentence[at],
    };
    final places = back.keys.toList()..sort();
    return StateCast(
      give: give,
      lines: lines,
      form: [
        for (final (i, at) in places.indexed) ...[
          if (i > 0 && at != places[i - 1] + 1) '…',
          back[at]!,
        ],
      ],
    );
  }

  /// The words of the sentence this is about, by their places: as long as
  /// they stand there it fits.
  final Map<int, String> words;

  /// The words that fly from the key; none, where it names a kind of
  /// sentence.
  final List<GivenWord> give;

  /// The words' own change is the rule: they land as they stand on the key
  /// and change there ("die Bahn" → "der Bahn"). False: on their way.
  final bool turnsThere;

  /// Places whose word is the same thing as before and only gets another
  /// form, by the state it was before ("ein Kind" → "zwei Kinder"): it stays
  /// where it is.
  final Map<int, List<int>> keep;

  final List<CastLine> lines;

  /// What comes back to the key: words of the sentence, what lights of them in
  /// [brackets], "…" where others stand between them.
  final List<String> form;

  /// The article whose colour the light on the stage takes, where the key
  /// doesn't say it ("dieser Tisch").
  final String? light;

  /// Whether every word this names stands in [frame] where it says, and on
  /// its key.
  bool fits(SceneFrame frame) {
    final sentence = [for (final w in sentenceWords(frame.text)) bareWord(w)];
    final key = _plain(frame.chip);
    return words.entries.every(
          (w) => w.key < sentence.length && sentence[w.key] == w.value,
        ) &&
        give.every((g) => key.contains(_plain(g.word)));
  }

  static String _plain(String words) =>
      sentenceWords(words).map(bareWord).join(' ').toLowerCase();

  static List<GivenWord> _giveOf(List<String> key, List<String> sentence) {
    final words = [for (final w in sentence) w.toLowerCase()];
    final out = <GivenWord>[], taken = <int>{};
    int placeOf(String word) {
      final w = word.toLowerCase();
      for (final (i, s) in words.indexed) {
        if (s == w && !taken.contains(i)) return i;
      }
      if (w.length < 3) return -1;
      for (final (i, s) in words.indexed) {
        if (!taken.contains(i) && s.startsWith(w.substring(0, 3))) return i;
      }
      return -1;
    }

    for (var i = 0; i < key.length; i++) {
      final word = bareWord(key[i]);
      if (word.isEmpty) continue;
      if (_articles.contains(word.toLowerCase()) && i + 1 < key.length) {
        // With its noun: the word before that one is its article there.
        final noun = placeOf(bareWord(key[i + 1]));
        if (noun < 0) continue;
        if (noun > 0 &&
            !taken.contains(noun - 1) &&
            _articleForms.hasMatch(words[noun - 1])) {
          out.add((word: word, at: [noun - 1]));
          taken.add(noun - 1);
        }
        out.add((word: bareWord(key[i + 1]), at: [noun]));
        taken.add(noun);
        i++;
        continue;
      }
      final at = placeOf(word);
      if (at < 0) continue;
      out.add((word: word, at: [at]));
      taken.add(at);
    }
    return out..sort((a, b) => a.at.first.compareTo(b.at.first));
  }

  static const _articles = {'der', 'die', 'das', 'ein', 'eine'};
  static final _articleForms = RegExp(
    r'^(d(er|ie|as|en|em|es)|k?ein(e|en|em|er|es)?)$',
  );

  /// How a line ends, by the case its reason names.
  static LineEnd _endOf(String reason) => reason.contains('Akkusativ')
      ? LineEnd.arrow
      : reason.contains('Dativ')
      ? LineEnd.point
      : LineEnd.none;
}

/// What the keys of a rule do, one after the other, and the picture over its
/// sentence.
@immutable
class RuleCast {
  const RuleCast({
    required this.states,
    this.byColumn = false,
    this.plainTiles = false,
    this.picture,
  });

  /// The cast of [scene], the live scene of [rule]; null for one that isn't a
  /// rule's: the general rule for every state, and no picture.
  factory RuleCast.of(String? rule, RuleScene scene) {
    final entry = showcaseTable[rule];
    if (entry == null || entry.states.length != scene.frames.length) {
      return RuleCast(
        states: [for (final f in scene.frames) StateCast.general(f)],
      );
    }
    final fits = [
      for (final (i, f) in scene.frames.indexed) entry.states[i].fits(f),
    ];
    if (fits.every((fits) => fits) &&
        (entry.picture == null ||
            entry.picture!.states == scene.frames.length)) {
      return entry;
    }
    return RuleCast(
      states: [
        for (final (i, f) in scene.frames.indexed)
          fits[i] ? entry.states[i] : StateCast.general(f),
      ],
      byColumn: entry.byColumn,
      plainTiles: entry.plainTiles,
      // (A picture of what the sentence said before would be wrong.)
    );
  }

  final List<StateCast> states;

  /// The keys stand as in every book: ich, du, er at the left, wir, ihr, sie
  /// at the right.
  final bool byColumn;

  /// What was put in has no soft mark of its own: its tile says it already.
  final bool plainTiles;

  final RulePicture? picture;

  /// The article whose colour the light on the stage takes in state [i] of
  /// [scene]; null: the accent's.
  String? lightOf(RuleScene scene, int i) =>
      states[i].light ??
      scene.frames[i].show?.words.map((w) => w.article).nonNulls.firstOrNull ??
      switch (sentenceWords(scene.frames[i].chip).first) {
        final a when const {'der', 'die', 'das'}.contains(a) => a,
        _ => null,
      };
}

/// What the sentence means, as a line drawing: one value for each state.
sealed class RulePicture {
  const RulePicture();

  /// For how many states it has one.
  int get states;
}

/// Who is meant: one who speaks (0), two who listen (1, 2), two others (3, 4).
/// In the speaker's bubble stands the word.
class WhoPicture extends RulePicture {
  const WhoPicture(this.meant, this.says);

  final List<List<int>> meant;
  final List<String> says;

  @override
  int get states => meant.length;
}

/// Who or what is meant: Max (0), Anna (1), me (2), a table (3).
class CastPicture extends RulePicture {
  const CastPicture(this.meant);

  final List<List<int>> meant;

  @override
  int get states => meant.length;
}

/// For whom: a present goes to the father (0), the mother (1), the child (2).
class GiftPicture extends RulePicture {
  const GiftPicture(this.to);

  final List<int> to;

  @override
  int get states => to.length;
}

/// When: the sun stands over "gestern" (0) or "heute" (1).
class DayPicture extends RulePicture {
  const DayPicture(this.day);

  final List<int> day;

  static const names = ['gestern', 'heute'];

  @override
  int get states => day.length;
}

/// What time: a clock at eight (0), quarter past (1), half past (2) and
/// quarter to (3), and a leaf of the calendar (4).
class ClockPicture extends RulePicture {
  const ClockPicture(this.shows);

  final List<int> shows;

  @override
  int get states => shows.length;
}

/// How tall: three people, by their height; 0: not there.
class SizePicture extends RulePicture {
  const SizePicture(this.heights);

  final List<List<double>> heights;

  @override
  int get states => heights.length;
}

/// How many: a child (0), a tree (1) or a car (2), and one or two of them.
class CountPicture extends RulePicture {
  const CountPicture(this.many);

  final List<({int what, int count})> many;

  @override
  int get states => many.length;
}

/// How it sounds: the waiter's mouth, from −1 (sour) to a little over 1.
class FacePicture extends RulePicture {
  const FacePicture(this.mouth);

  final List<double> mouth;

  @override
  int get states => mouth.length;
}

/// Where to, or where: a ball at a town (0) or a table (1). It goes there, or
/// lies there.
class PlacePicture extends RulePicture {
  const PlacePicture(this.at);

  final List<({int place, bool goes})> at;

  @override
  int get states => at.length;
}

/// What the arrow between two things says.
enum PairArrow {
  /// The second follows from the first.
  follows,

  /// It doesn't.
  not,

  /// Neither: both are so.
  none,

  /// The second is the reason for the first.
  reason,
}

/// What follows from what: two drawings, and the arrow between them.
class PairPicture extends RulePicture {
  const PairPicture(this.pairs);

  final List<({String a, String b, PairArrow arrow})> pairs;

  @override
  int get states => pairs.length;
}

/// The thing itself: a drawing by its name, and what is said about it.
@immutable
class ThingState {
  const ThingState(
    this.drawing, {
    this.struck = false,
    this.isNew = false,
    this.meant = false,
    this.two = false,
  });

  final String drawing;

  /// Struck out (kein), sparkling (neu), pointed at (dieser), two of them
  /// (zwei).
  final bool struck, isNew, meant, two;
}

class ThingPicture extends RulePicture {
  const ThingPicture(this.things);

  final List<ThingState> things;

  @override
  int get states => things.length;
}
