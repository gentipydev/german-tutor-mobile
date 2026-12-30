import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_tokens.dart';

/// One group of a topic's words as [WordField] needs it: the nouns of an
/// [article], or the words that have none (null); each word with its lines.
typedef FieldGroup = ({String? article, List<String> words});

/// Where a topic's words rest on their page (2026-12-27): der, die and das
/// side by side, each article large over its own words, and under them the
/// words that have none. Composed, never a grid: every card is as wide as its
/// word, the columns hang at different heights ([hang]).
///
/// The cards take what room the phone has: up to [tallest] on a tall one, less
/// on a small one, and the words are as large as their columns allow
/// ([sizes]). A card has the room for its word's drawing from the start, so
/// nothing moves when it gets it. Where three columns can't stand beside each
/// other (large text, a very narrow phone) the groups stand one under the
/// other. What needs more than the window is longer than it, and scrolls.
///
/// Pure: the same words, window and text size give the same field.
@immutable
class WordField {
  const WordField._({
    required this.size,
    required this.text,
    required this.beside,
    required this.heads,
    required this.cards,
    required this.lights,
  });

  /// As wide as the window; as tall as it, or taller.
  final Size size;

  /// How large the words are set.
  final double text;

  /// The articles stand side by side.
  final bool beside;

  /// Where each group's head stands (the article, large); empty: it has none.
  final List<Rect> heads;

  /// Where each card rests, the groups one after the other.
  final List<Rect> cards;

  /// What each group's light is behind: its head and its cards.
  final List<Rect> lights;

  /// The words' sizes, the largest that fits.
  static const sizes = [20.0, 19.0, 18.0, 17.0, 16.0, 15.0];

  /// Off the page's sides.
  static const side = Space.md;

  /// The field never spreads wider than this (a tablet).
  static const widest = 560.0;

  /// Between two cards, and between two columns at least.
  static const gap = 10.0;

  /// A card, at least and at most; and the least with room for a drawing over
  /// its word, as what it has beside the word's own line.
  static const least = 52.0, tallest = 84.0;
  static const _bare = 28.0, _withDrawing = 40.0;
  static const _narrowest = 68.0;

  /// How much lower the columns hang than the first.
  static const hang = [0.0, 20.0, 8.0];

  /// How far the cards of a column stand out of its middle, one after the other
  /// (as far as the column has room); and the lines of a group without a head
  /// out of the page's.
  static const loose = [-0.7, 1.0, -1.0, 0.6], loosest = 9.0, sway = 30.0;

  /// Between a head and its first card, and over the next group.
  static const _underHead = 6.0, _groups = 26.0, _groupsMost = 52.0;

  /// Where the room is short: between two cards, and over the next group.
  static const _gapLeast = 7.0, _groupsLeast = 16.0;

  /// Left and right of a word on its card.
  static double insideOf(double size) => size >= 18 ? 16 : 13;

  /// How the word [word] is measured: [style] at a size, scaled as the learner
  /// has it, [width] wide at most.
  static Size measure(
    String word,
    TextStyle style, {
    required TextScaler scaler,
    double width = double.infinity,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      // (Of several lines the longest: a card is no wider than its words.)
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: width);
    final size = Size(painter.width.ceilToDouble() + 1, painter.height);
    painter.dispose();
    return size;
  }

  static WordField of({
    required List<FieldGroup> groups,
    required List<Size> heads,
    required Size window,
    required TextStyle Function(double size) style,
    required TextScaler scaler,
    bool pictures = true,
  }) {
    final width = math.min(window.width, widest) - 2 * side;
    final nouns = [
      for (final (g, group) in groups.indexed)
        if (group.article != null) g,
    ];
    _Sizes at(double size) => _Sizes(size, [
      for (final group in groups)
        [
          for (final word in group.words)
            measure(
              word,
              style(size),
              scaler: scaler,
              width: width - 2 * insideOf(size),
            ),
        ],
    ]);
    if (nouns.length > 1) {
      for (final size in sizes) {
        final set = at(size);
        final wide = [
          for (final g in nouns) math.max(heads[g].width, set.widestOf(g)),
        ];
        final needs = wide.fold(0.0, (a, b) => a + b);
        if (needs + gap * (nouns.length - 1) > width) continue;
        return _beside(
          set,
          groups: groups,
          nouns: nouns,
          wide: wide,
          heads: heads,
          window: window,
          width: width,
          pictures: pictures,
        );
      }
    }
    return _under(
      at(scaler.scale(1) < 1.3 ? 18 : 16),
      groups: groups,
      heads: heads,
      window: window,
      width: width,
      pictures: pictures,
    );
  }

  /// The articles side by side, the rest under them.
  static WordField _beside(
    _Sizes set, {
    required List<FieldGroup> groups,
    required List<int> nouns,
    required List<double> wide,
    required List<Size> heads,
    required Size window,
    required double width,
    required bool pictures,
  }) {
    final left = (window.width - width) / 2;
    final rests = [
      for (var g = 0; g < groups.length; g++)
        if (!nouns.contains(g)) (g: g, lines: set.linesOf(g, width)),
    ];
    final head = nouns.map((g) => heads[g].height).reduce(math.max);
    // The columns hang; where the room is short, less.
    double hangs(int c, double much) => hang[c % hang.length] * much;
    double columnOf(int c, double card, double between, double much) {
      final n = groups[nouns[c]].words.length;
      return hangs(c, much) + head + _underHead + n * card + (n - 1) * between;
    }

    double tall(double card, double between, double apart, double much) {
      var height = [
        for (var c = 0; c < nouns.length; c++) columnOf(c, card, between, much),
      ].reduce(math.max);
      for (final rest in rests) {
        final n = rest.lines.length;
        height +=
            apart +
            heads[rest.g].height +
            (heads[rest.g].isEmpty ? 0 : Space.sm) +
            n * card +
            (n - 1) * between;
      }
      return height;
    }

    const over = Space.xs, under = Space.md;
    final room = window.height - over - under;
    final from = set.leastCard(pictures), to = math.max(from, tallest);
    var card = to, between = gap, apart = _groups, much = 1.0;
    if (tall(card, between, apart, much) > room) {
      // As tall as they all have room for; then closer together. (Too much for
      // it all the same: it scrolls, so it needn't be crammed.)
      while (card > from && tall(card, between, apart, much) > room) {
        card = math.max(from, card - 1);
      }
      if (tall(from, _gapLeast, _groupsLeast, 0.4) <= room) {
        if (tall(card, between, apart, much) > room) much = 0.4;
        while (tall(card, between, apart, much) > room) {
          if (apart > _groupsLeast) apart--;
          if (between > _gapLeast) between = math.max(_gapLeast, between - 0.5);
        }
      }
    } else {
      // Room to spare: more air between them, then around them.
      while (between < 14 && tall(card, between + 1, apart, much) <= room) {
        between++;
      }
      while (apart < _groupsMost &&
          tall(card, between, apart + 2, much) <= room) {
        apart += 2;
      }
    }
    final height = tall(card, between, apart, much);
    final top = over + math.max(0.0, room - height) * 0.4;

    // Each column has its own words' width, and an equal share of the rest.
    final spare = (width - wide.fold(0.0, (a, b) => a + b)) / nouns.length;
    final places = List.filled(groups.length, Rect.zero);
    final lights = List.filled(groups.length, Rect.zero);
    final cards = [
      for (final group in groups) <Rect>[...group.words.map((_) => Rect.zero)],
    ];
    var x = left, bottom = 0.0;
    for (final (c, g) in nouns.indexed) {
      final slot = wide[c] + spare;
      final middle = x + slot / 2;
      var y = top + hangs(c, much);
      places[g] = Rect.fromCenter(
        center: Offset(middle, y + head / 2),
        width: heads[g].width,
        height: heads[g].height,
      );
      y += head + _underHead;
      // (Every other column begins on the other side.)
      final side = c.isEven ? 1 : -1, several = set.words[g].length > 1;
      for (final (i, word) in set.words[g].indexed) {
        final wide = set.cardWidth(word);
        final free = math.min(loosest, (slot - gap - wide) / 2);
        final out = several ? side * loose[i % loose.length] * free : 0.0;
        cards[g][i] = Rect.fromCenter(
          center: Offset(middle + out, y + card / 2),
          width: wide,
          height: card,
        );
        y += card + between;
      }
      y -= between;
      lights[g] = cards[g].fold(places[g], (all, r) => all.expandToInclude(r));
      bottom = math.max(bottom, y);
      x += slot;
    }
    for (final (:g, :lines) in rests) {
      bottom += apart;
      bottom = _flow(
        set,
        g: g,
        lines: lines,
        head: heads[g],
        top: bottom,
        middle: window.width / 2,
        width: width,
        cardOf: (_) => card,
        between: between,
        places: places,
        cards: cards[g],
        lights: lights,
      );
    }
    return WordField._(
      size: Size(window.width, math.max(window.height, bottom + under)),
      text: set.size,
      beside: true,
      heads: places,
      cards: [for (final group in cards) ...group],
      lights: lights,
    );
  }

  /// The groups one under the other, each in lines about the page's middle.
  static WordField _under(
    _Sizes set, {
    required List<FieldGroup> groups,
    required List<Size> heads,
    required Size window,
    required double width,
    required bool pictures,
  }) {
    final lines = [
      for (var g = 0; g < groups.length; g++) set.linesOf(g, width),
    ];
    final from = set.leastCard(pictures);
    double cardOf(Size word) =>
        math.max(from, word.height + (pictures ? _withDrawing : _bare));
    double tall(double more, double between, double apart) {
      var height = 0.0;
      for (var g = 0; g < groups.length; g++) {
        if (g > 0) height += apart;
        height += heads[g].isEmpty ? 0 : heads[g].height + Space.sm;
        for (final (l, line) in lines[g].indexed) {
          if (l > 0) height += between;
          height +=
              more + line.map((i) => cardOf(set.words[g][i])).reduce(math.max);
        }
      }
      return height;
    }

    const over = Space.xs, under = Space.md;
    final room = window.height - over - under;
    var more = 0.0, between = gap, apart = _groups;
    if (tall(0, _gapLeast, _groupsLeast) <= room) {
      // (It fits, if they stand a little closer.)
      while (tall(0, between, apart) > room) {
        if (apart > _groupsLeast) apart--;
        if (between > _gapLeast) between = math.max(_gapLeast, between - 0.5);
      }
    }
    while (more < 8 && tall(more + 1, between, apart) <= room) {
      more++;
    }
    while (between < 16 && tall(more, between + 1, apart) <= room) {
      between++;
    }
    while (apart < _groupsMost && tall(more, between, apart + 2) <= room) {
      apart += 2;
    }
    final height = tall(more, between, apart);
    final places = List.filled(groups.length, Rect.zero);
    final lights = List.filled(groups.length, Rect.zero);
    final cards = [
      for (final group in groups) <Rect>[...group.words.map((_) => Rect.zero)],
    ];
    var bottom = over + math.max(0.0, room - height) * 0.4;
    for (var g = 0; g < groups.length; g++) {
      if (g > 0) bottom += apart;
      bottom = _flow(
        set,
        g: g,
        lines: lines[g],
        head: heads[g],
        top: bottom,
        middle: window.width / 2,
        width: width,
        cardOf: (word) => cardOf(word) + more,
        between: between,
        places: places,
        cards: cards[g],
        lights: lights,
      );
    }
    return WordField._(
      size: Size(window.width, math.max(window.height, bottom + under)),
      text: set.size,
      beside: false,
      heads: places,
      cards: [for (final group in cards) ...group],
      lights: lights,
    );
  }

  /// Group [g] about [middle] from [top] on: its head, then its [lines], which
  /// have [width] to them; where it ends.
  static double _flow(
    _Sizes set, {
    required int g,
    required List<List<int>> lines,
    required Size head,
    required double top,
    required double middle,
    required double width,
    required double Function(Size word) cardOf,
    required double between,
    required List<Rect> places,
    required List<Rect> cards,
    required List<Rect> lights,
  }) {
    var y = top, widest = head.width;
    if (!head.isEmpty) {
      places[g] = Rect.fromCenter(
        center: Offset(middle, y + head.height / 2),
        width: head.width,
        height: head.height,
      );
      y += head.height + Space.sm;
    }
    for (final (l, line) in lines.indexed) {
      if (l > 0) y += between;
      final sized = [
        for (final i in line)
          Size(set.cardWidth(set.words[g][i]), cardOf(set.words[g][i])),
      ];
      final height = sized.map((s) => s.height).reduce(math.max);
      final wide =
          sized.fold(0.0, (a, s) => a + s.width) + gap * (line.length - 1);
      widest = math.max(widest, wide);
      final out = head.isEmpty && lines.length > 1
          ? loose[l % loose.length] * math.min(sway, (width - wide) / 2)
          : 0.0;
      var x = middle - wide / 2 + out;
      for (final (n, i) in line.indexed) {
        cards[i] = Rect.fromLTWH(
          x,
          y + (height - sized[n].height) / 2,
          sized[n].width,
          sized[n].height,
        );
        x += sized[n].width + gap;
      }
      y += height;
    }
    lights[g] = Rect.fromLTRB(middle - widest / 2, top, middle + widest / 2, y);
    return y;
  }
}

/// A topic's words measured at one [size].
class _Sizes {
  _Sizes(this.size, this.words);

  final double size;

  /// Each group's words, the lines they take included.
  final List<List<Size>> words;

  double cardWidth(Size word) =>
      math.max(WordField._narrowest, word.width + 2 * WordField.insideOf(size));

  double widestOf(int g) => words[g].map(cardWidth).reduce(math.max);

  /// The least a card needs over and under its word.
  double leastCard(bool pictures) {
    final line = words
        .expand((w) => w)
        .map((w) => w.height)
        .fold(double.infinity, math.min);
    return math.max(
      WordField.least,
      line + (pictures ? WordField._withDrawing : WordField._bare),
    );
  }

  /// Group [g] in lines no wider than [width], as it reads.
  List<List<int>> linesOf(int g, double width) {
    final lines = <List<int>>[];
    var room = 0.0;
    for (final (i, word) in words[g].indexed) {
      final wide = cardWidth(word);
      if (lines.isEmpty || wide + WordField.gap > room) {
        lines.add([i]);
        room = width - wide;
      } else {
        lines.last.add(i);
        room -= wide + WordField.gap;
      }
    }
    return lines;
  }
}
