/// The practice of a grammar rule (2026-12-21): the exercises a card holds
/// ([PracticeItem], from the set `grammar.v2`), what the learner has done of
/// them ([PracticeMarks]), and how a round of six is drawn ([PracticeRound]):
/// at their own level, kinds mixed, what they missed first, then what they
/// haven't met. Never the same sentence twice, and one whole table and one
/// picture at most (2026-12-23).
///
/// Pure, and the same for the same seed.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../pieces/pieces.dart';
import '../review/review_scheduler.dart' show Recall;
import '../topics/topic_models.dart';
import 'round_line.dart';

/// One exercise of a card's practice.
class PracticeItem {
  PracticeItem._(this._json, this.info, this.level, this.kind);

  /// The exercise of [json]; null for one that says neither what it is nor
  /// for whom, or of a type this app doesn't ask on a card. (Its data is read
  /// only when a round draws it: a card holds up to sixty.)
  static PracticeItem? maybe(Json json) {
    final info = PieceInfo.maybe(json);
    final level = TopicLevel.fromWire(json['level']);
    if (info == null ||
        level == null ||
        !Pieces.exercises.contains(info.type) ||
        Pieces.of(info.type, info.v) == null) {
      return null;
    }
    return PracticeItem._(json, info, level, info.type);
  }

  final Json _json;

  /// The piece it came from: its id, and whose sentence it is.
  final PieceInfo info;
  final TopicLevel level;

  /// Its type's name (`gap`, `grammar.sort`).
  final String kind;

  /// The step to ask; null when its data is incomplete.
  late final TopicStep? step = () {
    try {
      return Pieces.parse(_json);
    } catch (e) {
      debugPrint('PracticeItem: left out (${info.id}): $e');
      return null;
    }
  }();

  /// What the learner's marks know it by: six letters of its id.
  late final String mark = markOf(info.id);

  /// Whether it is a whole table to fill, not one sentence.
  bool get table => const {'grammar.sort', 'grammar.endings'}.contains(kind);

  /// Whether it has pictures (Wohin oder wo?).
  bool get picture => kind == 'grammar.place';

  /// What a round has only one of: a whole table, a picture. Null: any number.
  String? get once => table
      ? 'table'
      : picture
      ? 'picture'
      : null;

  /// The sentence it is about, as it is right (a table: what its columns are
  /// called): a round never asks about the same one twice. Null: its data is
  /// incomplete.
  late final String? sentence = switch (step) {
    final step? => RoundLine.sentenceOf(step),
    null => null,
  };

  /// What it asks for, where that is one word: a round doesn't ask for the
  /// same one twice.
  String? get answer => switch (step) {
    GapStep(:final options) => options.first,
    ArticleStep(:final article) => article,
    _ => null,
  };

  static String markOf(String id) {
    // (FNV-1a, 31 bits: the same on every phone, and short enough to keep
    // sixty of them with a card.)
    var h = 0x811c9dc5;
    for (final unit in id.codeUnits) {
      h = ((h ^ unit) * 0x01000193) & 0xffffffff;
    }
    return (h & 0x7fffffff).toRadixString(36).padLeft(6, '0');
  }
}

/// What a learner has done of a rule, as the card's state keeps it: how many
/// rounds, and which exercises were right or missed the last time they came.
@immutable
class PracticeMarks {
  const PracticeMarks({
    this.times = 0,
    this.right = const {},
    this.missed = const {},
    this.finishedAt,
  });

  /// [edited]: when the card was last written. Until 2026-12-21 that was its
  /// last round; since then the review writes marks into it, too.
  factory PracticeMarks.fromState(
    Map<String, dynamic>? state, {
    DateTime? edited,
  }) {
    final times = switch (state?['n']) {
      final num n => n.toInt(),
      _ => 0,
    };
    return PracticeMarks(
      times: times,
      right: _read(state?['r']),
      missed: _read(state?['m']),
      finishedAt: times == 0
          ? null
          : DateTime.tryParse('${state?['f']}') ?? edited,
    );
  }

  static const none = PracticeMarks();

  static Set<String> _read(Object? marks) => switch (marks) {
    final String s when s.isNotEmpty => {...s.split(' ')},
    _ => const {},
  };

  /// Rounds done to their end.
  final int times;

  /// When the last of them was; null: not known, or none yet.
  final DateTime? finishedAt;

  /// The exercises' [PracticeItem.mark]s, the one answered last at the end.
  final Set<String> right, missed;

  /// As many as a card's state may keep (it is at most 2,000 letters).
  static const keep = 120;

  bool get practised => times > 0;

  /// Nothing is known of which exercises (a card practised before
  /// 2026-12-21, or by an older app).
  bool get unnamed => right.isEmpty && missed.isEmpty;

  PracticeMarks answered(String mark, {required bool right}) => PracticeMarks(
    times: times,
    right: _with(this.right, mark, add: right),
    missed: _with(missed, mark, add: !right),
    finishedAt: finishedAt,
  );

  /// A round was done to its end, [at].
  PracticeMarks finished({DateTime? at}) => PracticeMarks(
    times: times + 1,
    right: right,
    missed: missed,
    finishedAt: at ?? finishedAt,
  );

  static Set<String> _with(
    Set<String> marks,
    String mark, {
    required bool add,
  }) {
    final all = [
      for (final m in marks)
        if (m != mark) m,
      if (add) mark,
    ];
    return {...all.skip(math.max(0, all.length - keep))};
  }

  Map<String, dynamic> toState() => {
    'n': times,
    if (right.isNotEmpty) 'r': right.join(' '),
    if (missed.isNotEmpty) 'm': missed.join(' '),
    'f': ?finishedAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is PracticeMarks &&
      other.times == times &&
      other.finishedAt == finishedAt &&
      listEquals([...other.right], [...right]) &&
      listEquals([...other.missed], [...missed]);

  @override
  int get hashCode => Object.hash(
    times,
    finishedAt,
    Object.hashAll(right),
    Object.hashAll(missed),
  );

  @override
  String toString() => 'PracticeMarks(${toState()})';
}

abstract final class PracticeRound {
  /// Exercises in a round.
  static const size = 6;

  /// Of those the learner missed, at most this many come in one round: the
  /// rest of it is new.
  static const missedAtMost = 4;

  /// Of the kinds that take a while (all but a gap and an article), at most
  /// this many in one round, as long as there are gaps.
  static const longAtMost = 3;

  /// An exercise that was right rests until this many others were.
  static const rest = 12;

  /// So many different exercises right, and a rule counts as practised
  /// through.
  static const goal = 12;

  /// The kinds answered with one word.
  static const _short = {'gap', 'article'};

  /// The level whose exercises a learner at [level] gets: their own; where a
  /// rule has none there, the nearest below, else the nearest above. Null:
  /// it has none at all.
  static TopicLevel? levelFor(Iterable<PracticeItem> all, TopicLevel level) {
    TopicLevel? below, above;
    for (final item in all) {
      final l = item.level;
      if (l == level) return level;
      if (l.index < level.index) {
        if (below == null || l.index > below.index) below = l;
      } else if (above == null || l.index < above.index) {
        above = l;
      }
    }
    return below ?? above;
  }

  static List<PracticeItem> poolOf(
    Iterable<PracticeItem> all,
    TopicLevel level,
  ) {
    final at = levelFor(all, level);
    return [
      for (final item in all)
        if (item.level == at) item,
    ];
  }

  /// How much of a rule is practised at the learner's level, 0 to 1.
  static double share(
    Iterable<PracticeItem> all, {
    required TopicLevel level,
    required PracticeMarks marks,
  }) {
    // (From before the marks named exercises: a round is a third of it.)
    final before = marks.unnamed ? math.min(1.0, marks.times / 3) : 0.0;
    final pool = poolOf(all, level);
    if (pool.isEmpty) return marks.practised ? 1 : 0;
    final right = pool.where((i) => marks.right.contains(i.mark)).length;
    return math.max(before, math.min(1, right / math.min(goal, pool.length)));
  }

  /// A round: [size] exercises of [all] (fewer where there are fewer).
  static List<PracticeItem> draw(
    List<PracticeItem> all, {
    required TopicLevel level,
    PracticeMarks marks = PracticeMarks.none,
    required int seed,
  }) {
    final random = math.Random(seed);
    final left = poolOf(all, level)..shuffle(random);
    final chosen = <PracticeItem>[];

    // How soon an exercise's turn is: never met, then the one that has rested
    // longest; one that was missed only as one of those that come back.
    final met = {for (final (i, m) in marks.right.indexed) m: i};
    bool missed(PracticeItem i) => marks.missed.contains(i.mark);
    int turn(PracticeItem i) => missed(i)
        ? 500
        : switch (met[i.mark]) {
            null => 0,
            final at => 1 + at,
          };
    bool fresh(PracticeItem i) {
      final at = met[i.mark];
      return !missed(i) && (at == null || at < met.length - rest);
    }

    // Never the same sentence twice; and one table and one picture at most,
    // unless there is nothing else ([crowded]).
    bool fits(PracticeItem item, {bool crowded = false}) =>
        item.step != null &&
        !chosen.any((c) => c.sentence == item.sentence) &&
        (crowded ||
            item.once == null ||
            !chosen.any((c) => c.once == item.once));

    bool take(bool Function(PracticeItem) of, {bool crowded = false}) {
      final answers = {for (final c in chosen) ?c.answer};
      PracticeItem? best;
      var bestAt = double.infinity;
      for (final item in left) {
        if (!of(item) || !fits(item, crowded: crowded)) continue;
        // (The same answer twice only when there is nothing else.)
        final at = turn(item) + (answers.contains(item.answer) ? 1000.0 : 0.0);
        if (at < bestAt) {
          best = item;
          bestAt = at;
        }
      }
      if (best == null) return false;
      left.remove(best);
      chosen.add(best);
      return true;
    }

    // What was missed comes back.
    for (final item in left.where(missed).toList()) {
      if (chosen.length >= missedAtMost) break;
      if (!fits(item)) continue;
      left.remove(item);
      chosen.add(item);
    }

    // One of each longer kind, those with the most still to meet first.
    int unmet(String kind) => left
        .where((i) => i.kind == kind && fresh(i) && !met.containsKey(i.mark))
        .length;
    final gaps = left.any((i) => _short.contains(i.kind) && fresh(i));
    final most = gaps ? longAtMost : size;
    final long = [
      for (final kind in {for (final i in left) i.kind})
        if (!_short.contains(kind) && !chosen.any((c) => c.kind == kind)) kind,
    ]..sort((a, b) => unmet(b).compareTo(unmet(a)));
    for (final kind in long) {
      final longs = chosen.where((c) => !_short.contains(c.kind)).length;
      if (chosen.length >= size || longs >= most) break;
      take((i) => i.kind == kind && fresh(i));
    }

    // The rest short ones, or whatever there is.
    while (chosen.length < size) {
      if (gaps && take((i) => _short.contains(i.kind) && fresh(i))) continue;
      if (take(fresh)) continue;
      if (take((_) => true)) continue;
      if (!take((_) => true, crowded: true)) break;
    }
    return _mixed(chosen, random);
  }

  /// How a round went, with [right] of its [of] exercises right at the first
  /// try: known with at most one of six missed, nearly with at least half.
  static Recall outcome({required int right, required int of}) =>
      right * 6 >= of * 5
      ? Recall.knew
      : right * 2 >= of
      ? Recall.nearly
      : Recall.notYet;

  /// One exercise of [pool] (not empty), to recall the rule with: one never
  /// met, else the one that was right longest ago; what was missed comes back
  /// in a round. None of [without] while there is another.
  static PracticeItem one(
    List<PracticeItem> pool, {
    required PracticeMarks marks,
    required int seed,
    Iterable<PracticeItem> without = const [],
  }) {
    final met = {
      for (final (i, m) in marks.right.followedBy(marks.missed).indexed) m: i,
    };
    int turn(PracticeItem item) => met[item.mark] ?? -1;
    final left = [
      for (final item in pool)
        if (!without.contains(item)) item,
    ];
    return ((left.isEmpty ? [...pool] : left)..shuffle(math.Random(seed)))
        .reduce((a, b) => turn(b) < turn(a) ? b : a);
  }

  /// [chosen] in an order that goes from kind to kind: never a table first,
  /// never two alike in a row while there is another way.
  static List<PracticeItem> _mixed(List<PracticeItem> chosen, math.Random r) {
    final left = [...chosen]..shuffle(r);
    final out = <PracticeItem>[];
    int count(String kind) => left.where((i) => i.kind == kind).length;
    while (left.isNotEmpty) {
      PracticeItem? next;
      for (final item in left) {
        if (out.isEmpty && item.table) continue;
        if (out.isNotEmpty && out.last.kind == item.kind) continue;
        if (next == null || count(item.kind) > count(next.kind)) next = item;
      }
      next ??= left.first;
      left.remove(next);
      out.add(next);
    }
    return out;
  }
}
