/// Wohin oder wo? (2026-12-23): what the catalog's `grammar.place` is made of,
/// without anything that draws.
///
/// One verb and two pictures: a thing ([PlaceThing]) goes over the edge of a
/// place ([PlaceSite]), or moves there all the time. **The case follows the
/// edge, not the movement:** over the edge it is the accusative (Wohin?),
/// inside it is the dative (Wo?). Which part of the place is meant says the
/// preposition ([PlaceRelation]).
///
/// [PlaceWalk] is that rule for a thing in the learner's hand, [PlaceGap] the
/// one place in which the two sentences differ.
library;

import 'package:flutter/foundation.dart';

import 'scene.dart';

/// What moves: one of the app's drawings.
enum PlaceThing {
  ball('Ball', 'den Ball', 'the ball'),
  cat('Katze', 'die Katze', 'the cat'),
  child('Kind', 'das Kind', 'the child'),
  mouse('Maus', 'die Maus', 'the mouse'),
  bird('Vogel', 'den Vogel', 'the bird');

  const PlaceThing(this.noun, this.moved, this.movedEn);

  /// As its sentences name it.
  final String noun;

  /// As the task names it ("Beweg den Ball."), and in English.
  final String moved, movedEn;

  static PlaceThing? fromWire(Object? wire) => _named(values, wire);
}

/// Which part of a place is meant: the preposition, as the sentences have it.
enum PlaceRelation {
  inside('in'),
  on('auf'),
  under('unter'),
  over('über'),
  behind('hinter');

  const PlaceRelation(this.wire);

  final String wire;

  static PlaceRelation? fromWire(Object? wire) {
    for (final relation in values) {
      if (relation.wire == wire) return relation;
    }
    return null;
  }
}

/// Where: one of the app's drawings, with an edge that can be crossed.
enum PlaceSite {
  table('Tisch', {PlaceRelation.on, PlaceRelation.under, PlaceRelation.over}),
  garden('Garten', {PlaceRelation.inside, PlaceRelation.over}),
  cupboard('Schrank', {
    PlaceRelation.inside,
    PlaceRelation.on,
    PlaceRelation.behind,
  }),
  house('Haus', {
    PlaceRelation.inside,
    PlaceRelation.over,
    PlaceRelation.behind,
  }),
  kitchen('Küche', {PlaceRelation.inside});

  const PlaceSite(this.noun, this.parts);

  final String noun;

  /// The parts its drawing has (the catalog's rule `the_place_has_that_part`):
  /// a table has no inside, a kitchen only that.
  final Set<PlaceRelation> parts;

  static PlaceSite? fromWire(Object? wire) => _named(values, wire);
}

/// The two things that can happen, and the two sentences for them.
enum PlaceWay {
  /// It crosses the edge: Wohin? The accusative.
  into,

  /// It moves there all the time: Wo? The dative.
  inside;

  PlaceWay get other => this == into ? inside : into;

  static PlaceWay? fromWire(Object? wire) => _named(values, wire);
}

T? _named<T extends Enum>(List<T> values, Object? wire) {
  for (final value in values) {
    if (value.name == wire) return value;
  }
  return null;
}

/// What the article is, while a thing is moved by hand.
enum PlaceCase {
  /// It is outside: three dots stand for the article.
  none,

  /// It has just come over the edge.
  accusative,

  /// It has moved on inside.
  dative;

  /// The sentence that says so; null: none does.
  PlaceWay? get way => switch (this) {
    none => null,
    accusative => PlaceWay.into,
    dative => PlaceWay.inside,
  };
}

/// A thing on its way along a place, and what that does to the article.
///
/// Places are counted along the thing's way, in the drawing's own points (it
/// is 342 wide). It is inside between [from] and [to]. The accusative as soon
/// as its middle is over the edge; the dative once it has moved [settles]
/// further inside in the same go, or [again] after it was let go there. Outside
/// there is no article.
class PlaceWalk {
  PlaceWalk({required this.from, this.to, required this.at});

  /// The edge; and the one on the far side, where the thing can leave again
  /// there (null: the place ends there).
  final double from;
  final double? to;

  /// How far inside the dative begins, in the same go and after a rest.
  static const settles = 86.0, again = 14.0;

  /// Where it is now.
  double at;
  double _moved = 0;
  bool _rested = false;
  PlaceCase _now = PlaceCase.none;

  /// Where it came in from: the left, or the far side.
  bool _fromLeft = true;

  final _seen = <PlaceCase>{};

  PlaceCase get now => _now;
  bool get cameFromLeft => _fromLeft;

  /// The cases the learner has seen by now.
  Set<PlaceCase> get seen => _seen;

  bool isInside(double x) => x > from && (to == null || x < to!);

  bool get inside => isInside(at);

  /// It is at [x] now. True: the article changed.
  bool move(double x) {
    final was = isInside(at), now = isInside(x), before = _now;
    if (!was && now) {
      _fromLeft = at <= from;
      _moved = 0;
      _rested = false;
      _now = PlaceCase.accusative;
    } else if (was && !now) {
      _rested = false;
      _now = PlaceCase.none;
    } else if (now) {
      _moved += (x - at).abs();
      if (_moved > (_rested ? again : settles)) _now = PlaceCase.dative;
    }
    at = x;
    if (_now != PlaceCase.none) _seen.add(_now);
    return _now != before;
  }

  /// It was let go, or has come to where it was going.
  void rest() {
    if (!inside) return;
    _rested = true;
    _moved = 0;
  }
}

/// The one place in which the two sentences of a `grammar.place` differ: the
/// article after the preposition, or both as one word ("in den", "im").
@immutable
class PlaceGap {
  const PlaceGap._({
    required this.before,
    required this.after,
    required this.into,
    required this.inside,
  });

  /// Null: they differ in more than one place, or in none (the catalog's rule
  /// `one_place_differs`).
  static PlaceGap? of(String into, String inside) {
    final a = sentenceWords(into), b = sentenceWords(inside);
    var head = 0;
    while (head < a.length && head < b.length && a[head] == b[head]) {
      head++;
    }
    var tail = 0;
    while (tail < a.length - head &&
        tail < b.length - head &&
        a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
      tail++;
    }
    final mine = a.sublist(head, a.length - tail);
    final theirs = b.sublist(head, b.length - tail);
    if (mine.isEmpty ||
        theirs.isEmpty ||
        mine.length > 2 ||
        theirs.length > 2) {
      return null;
    }
    return PlaceGap._(
      before: a.sublist(0, head),
      after: a.sublist(a.length - tail),
      into: mine,
      inside: theirs,
    );
  }

  /// The words both sentences begin and end with.
  final List<String> before, after;

  /// What stands between them in each: one word, or two.
  final List<String> into, inside;

  List<String> wordsOf(PlaceWay way) => way == PlaceWay.into ? into : inside;

  /// What a pill says for [way]: "den", "in den".
  String pillOf(PlaceWay way) => wordsOf(way).join(' ');

  /// The sentence with a gap (`___`) at that place.
  String get sentence => [...before, '___', ...after].join(' ');

  /// What stands at that place while the thing is outside: three dots for the
  /// article, after the preposition where that belongs to the place ("im" is
  /// "in" and its article).
  List<String> outside(PlaceRelation relation) =>
      before.isNotEmpty && bareWord(before.last) == relation.wire
      ? const ['…']
      : [relation.wire, '…'];
}
