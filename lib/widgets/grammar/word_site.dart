import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../grammar/word_parts.dart';
import 'stage/stage_layout.dart';

/// A piece of the word that is built: some letters of its stem, or a [place] for
/// a part. The vowel that changes is both.
@immutable
class SitePiece {
  const SitePiece(this.from, this.to, [this.place]);

  /// Its letters in [WordParts.stem].
  final int from, to;
  final PartPlace? place;
}

/// How the word is to stand: the parts [on] it, the places that are [open], and
/// those that make room for a part that is [near] them, or in them for now.
@immutable
class SiteState {
  const SiteState({
    this.on = const {},
    this.open = const {},
    this.near = const {},
  });

  final Map<PartPlace, String> on;
  final Set<PartPlace> open;
  final Map<PartPlace, String> near;
}

/// A piece where it is at one moment. [text]: its letters, with the part that is
/// in it; they begin at [letters] and are [wide]. Around them its box, as wide as
/// its place. [shown]: how much of that place there is, how bright it is for a
/// part that is [near], and how far the part in it has [grown] into the word.
typedef PlacedPiece = ({
  SitePiece piece,
  String text,
  Rect box,
  double letters,
  double wide,
  double shown,
  double near,
  double grown,
});

/// Where a word is built (2026-12-23): its stem, large, and the places where a
/// part can go: in front, between the halves of a verb that splits, over the
/// vowel, at the end.
///
/// Pure geometry, for its painter to draw and the tests to read. Everything
/// follows from [goals], a list of numbers that run there on springs, so the
/// letters always stand side by side. With all of its parts on it, its pieces
/// stand exactly as the letters of the finished word do: it can leave as one.
class WordSite {
  WordSite._(
    this.ask,
    this.pieces,
    this.measure, {
    required this.size,
    required this.width,
  });

  /// As large as [largest], in the [width] and the height ([most]) there is, but
  /// not smaller than [least]: the size of the sentence it goes into. (Where a
  /// long word has no room even then, it is as large as it can be.)
  factory WordSite.of(
    WordParts ask, {
    required TextStyle Function(double size) style,
    required double width,
    required double least,
    double most = double.infinity,
  }) {
    final pieces = _piecesOf(ask);
    WordSite at(double size) => WordSite._(
      ask,
      pieces,
      StageMeasure(style: style(size)),
      size: size,
      width: width,
    );
    final big = at(largest);
    final wide = largest * width / big._widest;
    final tall = largest * most / big.height;
    var site = at(
      [largest, wide, math.max(least, tall)].reduce(math.min).floorToDouble(),
    );
    // (All of it grows with its size, but for a hair.)
    while (site._widest > width && site.size > 8) {
      site = at(site.size - 1);
    }
    return site;
  }

  final WordParts ask;
  final List<SitePiece> pieces;

  /// How its letters are measured, on the screen: they don't grow with the
  /// learner's text any more, they are large as it is.
  final StageMeasure measure;
  final double size, width;

  static const largest = 60.0;

  /// A place for letters, its corners, and how far it is from the letters
  /// beside it: shares of [size]. So is all that follows.
  static const slot = 0.83, slotHeight = 0.9, slotRadius = 0.3, _beside = 0.07;

  /// Beside the letters of a part that is at its place; and beside the vowel
  /// that has its place around it.
  static const _within = 0.13, _around = 0.09;

  /// The middle of a place for letters is so far over their baseline.
  static const _middle = 0.28;

  /// The place for two dots: over a small letter, and over a capital one.
  static const _dotsSlot = Size(0.6, 0.26), _dotsRadius = 0.13;
  static const _overSmall = 0.68, _overCapital = 0.83;

  /// How tall the letters are that dots can stand on.
  static const _small = 0.5, _capital = 0.68;

  /// Letters that light are lit so much higher up and further down than a place
  /// is; and around a whole word there is so much room more on its tile.
  static const _over = 0.05, _under = 0.07, _beyond = 0.05, _sides = 0.2;

  double get height => measure.height;
  double get baseline => measure.baseline;

  static List<SitePiece> _piecesOf(WordParts ask) {
    final places = {for (final tile in ask.tiles) ...tile.places};
    final vowel = places.contains(PartPlace.vowel) ? ask.vowel : null;
    final n = ask.stem.length;
    final cuts = <int>{
      0,
      ?ask.split,
      if (vowel != null) ...[vowel, vowel + 1],
      n,
    }.toList()..sort();
    return List.unmodifiable([
      if (places.contains(PartPlace.front))
        const SitePiece(0, 0, PartPlace.front),
      for (final (i, from) in cuts.indexed)
        if (i + 1 < cuts.length) ...[
          if (from == ask.split) SitePiece(from, from, PartPlace.between),
          SitePiece(from, cuts[i + 1], from == vowel ? PartPlace.vowel : null),
        ],
      if (places.contains(PartPlace.end)) SitePiece(n, n, PartPlace.end),
    ]);
  }

  /// Whether what goes over the vowel are two dots: they stand on the letter,
  /// and it stays. (The i of "sprichst" takes its e's place.)
  late final bool hasDots = ask.tiles.any((tile) => tile.text == PartTile.dots);
  bool _isOver(PartPlace? place) => place == PartPlace.vowel && hasDots;

  bool get _capitalVowel => switch (ask.vowel) {
    final at? => ask.stem[at] != ask.stem[at].toLowerCase(),
    null => false,
  };

  /// The letters of each piece in the word with the parts [on] it: from, to.
  List<(int, int)> _lettersOf(Map<PartPlace, String> on) {
    var at = 0;
    return [
      for (final SitePiece(:from, :to, :place) in pieces)
        (
          at,
          at += switch ((place, on[place])) {
            (null, _) => to - from,
            (PartPlace.vowel, null || PartTile.dots) => 1,
            (_, final part) => part?.length ?? 0,
          },
        ),
    ];
  }

  /// All that is to be seen of [state], as numbers that can run there: of each
  /// piece how wide it is, how much of its place shows, how bright that is, and
  /// how far its part has grown. (Shares in hundredths: a spring that is near
  /// enough for a point is so for them.)
  List<double> goals(SiteState state) {
    final word = ask.made(state.on), letters = _lettersOf(state.on);
    return [
      for (final (i, SitePiece(:place)) in pieces.indexed) ...[
        _wideOf(place, state, _wide(word, letters[i])),
        state.open.contains(place) ? 100 : 0,
        state.near.containsKey(place) ? 100 : 0,
        state.on.containsKey(place) ? 100 : 0,
      ],
    ];
  }

  double _wide(String word, (int, int) letters) =>
      measure.placeOf(word, letters.$2) - measure.placeOf(word, letters.$1);

  double _wideOf(PartPlace? place, SiteState state, double letters) {
    if (!state.open.contains(place) || _isOver(place)) return letters;
    final part = switch (state.near[place]) {
      final part? => measure.width(part),
      null => 0.0,
    };
    return place == PartPlace.vowel
        ? math.max(letters, part) + 2 * _around * size
        : math.max(slot * size, part + 2 * _within * size) +
              (place == PartPlace.between ? 2 : 1) * _beside * size;
  }

  /// The word as [numbers] have it on their way ([goals]), the parts [on] it, in
  /// the middle of its [width].
  List<PlacedPiece> frame(List<double> numbers, Map<PartPlace, String> on) {
    final word = ask.made(on), letters = _lettersOf(on);
    var all = 0.0;
    for (var i = 0; i < numbers.length; i += 4) {
      all += numbers[i];
    }
    double share(double hundredths) => (hundredths / 100).clamp(0, 1);
    var left = (width - all) / 2;
    return [
      for (final (i, piece) in pieces.indexed)
        () {
          final [wide, shown, near, grown] = numbers.sublist(4 * i, 4 * i + 4);
          final box = Rect.fromLTWH(left, 0, wide, height);
          left += wide;
          final own = _wide(word, letters[i]);
          return (
            piece: piece,
            text: word.substring(letters[i].$1, letters[i].$2),
            box: box,
            letters: box.center.dx - own / 2,
            wide: own,
            shown: share(shown),
            near: share(near),
            grown: share(grown),
          );
        }(),
    ];
  }

  /// The same where it comes to rest.
  List<PlacedPiece> rest(SiteState state) => frame(goals(state), state.on);

  /// Of [frame] the piece with [place].
  static PlacedPiece at(List<PlacedPiece> frame, PartPlace place) =>
      frame.firstWhere((one) => one.piece.place == place);

  /// The soft place of [one], and its corners.
  RRect slotOf(PlacedPiece one) {
    final place = one.piece.place;
    if (_isOver(place)) {
      return RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(
            one.box.center.dx,
            baseline - (_capitalVowel ? _overCapital : _overSmall) * size,
          ),
          width: math.min(_dotsSlot.width * size, one.wide),
          height: _dotsSlot.height * size,
        ),
        Radius.circular(_dotsRadius * size),
      );
    }
    final beside = _beside * size;
    final hair = place == PartPlace.vowel ? 0.02 * size : 0.0;
    final left = switch (place) {
      PartPlace.between || PartPlace.end => beside,
      _ => hair,
    };
    final right = switch (place) {
      PartPlace.between || PartPlace.front => beside,
      _ => hair,
    };
    return RRect.fromRectAndRadius(
      Rect.fromLTRB(
        one.box.left + left,
        baseline - (_middle + slotHeight / 2) * size,
        math.max(one.box.left + left, one.box.right - right),
        baseline - (_middle - slotHeight / 2) * size,
      ),
      Radius.circular(slotRadius * size),
    );
  }

  /// The middle of a tile, [tall], that is at [place] of the word as it is to be
  /// in [state]: over its place; with two dots, on the letter's head.
  Offset seatOf(PartPlace place, SiteState state, {required double tall}) {
    final slot = slotOf(at(rest(state), place)).center;
    return _isOver(place)
        ? Offset(
            slot.dx,
            baseline - (_capitalVowel ? _capital : _small) * size - tall / 2,
          )
        : slot;
  }

  /// Where the letters of [one] light, with the part in it.
  Rect lightOf(PlacedPiece one) => Rect.fromLTRB(
    one.letters,
    baseline -
        (_isOver(one.piece.place) && _capitalVowel
                ? 0.93
                : _middle + slotHeight / 2 + _over) *
            size,
    one.letters + one.wide,
    baseline + (slotHeight / 2 - _middle + _under) * size,
  );

  /// The letters of the whole word in [frame], and a little room around them.
  Rect around(List<PlacedPiece> frame) => Rect.fromLTRB(
    frame.first.box.left - _sides * size,
    [for (final one in frame) lightOf(one).top].reduce(math.min) -
        _beyond * size,
    frame.last.box.right + _sides * size,
    lightOf(frame.first).bottom + _beyond * size,
  );

  /// How wide it is at the most, whatever is on it and wherever a tile is.
  double get _widest {
    final parts = ask.parts.entries.toList();
    var widest = 0.0;
    for (var some = 0; some < 1 << parts.length; some++) {
      final on = {
        for (final (i, MapEntry(:key, :value)) in parts.indexed)
          if (some & 1 << i != 0) key: value,
      };
      final open = {
        for (final SitePiece(:place) in pieces)
          if (place != null && !on.containsKey(place)) place,
      };
      for (final near in [
        const <PartPlace, String>{},
        for (final tile in ask.tiles)
          {
            for (final place in tile.places)
              if (open.contains(place)) place: tile.text,
          },
      ]) {
        final all = rest(SiteState(on: on, open: open, near: near));
        widest = math.max(widest, all.last.box.right - all.first.box.left);
      }
    }
    return widest;
  }
}

/// The two dots of ä, ö and ü. In the app's font a letter is as wide with them
/// as without, and between it and them there is nothing: what is over that line
/// are the dots, and what is under it is the letter.
abstract final class Dots {
  /// Where the line between them is, over the baseline, and the middle of the
  /// dots: shares of the size.
  static double cutOf(String letter) => _isSmall(letter) ? 0.542 : 0.702;
  static double overOf(String letter) => _isSmall(letter) ? 0.646 : 0.794;
  static bool _isSmall(String letter) => letter == letter.toLowerCase();

  /// How large both are together.
  static const size = Size(0.35, 0.15);
}
