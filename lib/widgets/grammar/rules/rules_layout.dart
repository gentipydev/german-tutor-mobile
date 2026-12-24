import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../grammar/grammar.dart';
import '../../../grammar/rule_groups.dart';
import 'glimpse_line.dart';

/// A rule on the page of the rules: its card, its words (null: its scene has
/// none to show), and how far the learner has come with it.
typedef RuleEntry = ({
  GrammarCard card,
  RuleGlimpse? glimpse,
  RuleStanding standing,
});

/// Where everything of a rule's tile stands, from its top left corner
/// (2026-12-24): its words large, its title under them, its four marks along
/// the lower edge.
@immutable
class RuleTileLayout {
  const RuleTileLayout({
    required this.size,
    required this.words,
    required this.wordsAt,
    required this.titleAt,
    required this.titleWidth,
    required this.titleStyle,
    required this.titleFits,
  });

  factory RuleTileLayout.of(
    RuleEntry entry, {
    required double width,
    required TextTheme text,
    required TextScaler scaler,
  }) {
    final inner = math.max(0.0, width - 2 * pad);
    final words = switch (entry.glimpse) {
      final glimpse? => GlimpseLine.fitted(
        glimpse,
        room: inner,
        text: text,
        scaler: scaler,
      ),
      null => null,
    };
    // (A rule without words has its title in their place.)
    final style = words == null
        ? text.labelLarge!.copyWith(height: 1.3)
        : text.bodySmall!.copyWith(height: 1.3);
    final title = TextPainter(
      text: TextSpan(text: entry.card.titleDe, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: titleLines,
      ellipsis: '…',
    )..layout(maxWidth: inner);
    final fits = title.minIntrinsicWidth <= inner + 0.5;
    final row = rowOf(text, scaler);
    final titleTop = words == null ? pad : pad + row + 4;
    final height = titleTop + title.height + 10 + marksHigh + pad;
    title.dispose();
    return RuleTileLayout(
      size: Size(width, math.max(least, height.ceilToDouble())),
      words: words,
      wordsAt: Offset(pad, pad + (row - (words?.height ?? row)) / 2),
      titleAt: Offset(pad, titleTop),
      titleWidth: inner,
      titleStyle: style,
      titleFits: fits,
    );
  }

  final Size size;

  /// Null: the rule has none.
  final GlimpseLine? words;
  final Offset wordsAt;
  final Offset titleAt;
  final double titleWidth;
  final TextStyle titleStyle;

  /// No word of the title is wider than the tile.
  final bool titleFits;

  /// The words have the room they need.
  bool get fits =>
      titleFits && (words == null || words!.width <= titleWidth + 0.01);

  /// The four marks, side by side along the lower edge.
  Rect get marks =>
      Rect.fromLTWH(pad, size.height - pad - marksHigh, titleWidth, marksHigh);

  /// The same tile, as high as its row.
  RuleTileLayout high(double height) => RuleTileLayout(
    size: Size(size.width, height),
    words: words,
    wordsAt: wordsAt,
    titleAt: titleAt,
    titleWidth: titleWidth,
    titleStyle: titleStyle,
    titleFits: titleFits,
  );

  static const pad = 12.0, least = 104.0, radius = 16.0;
  static const marksHigh = 4.0, titleLines = 3;

  /// The room the words have, whatever their size: titles begin at one
  /// height in every tile.
  static double rowOf(TextTheme text, TextScaler scaler) =>
      (scaler.scale(GlimpseLine.tileSize) * 1.35 + 2).ceilToDouble();
}

/// Rules as tiles: two in a row, an odd last one across both (2026-12-24).
/// Where the learner's text is so large that a rule's words or its title
/// don't fit half the width, one in a row.
@immutable
class TilesLayout {
  const TilesLayout({
    required this.boxes,
    required this.tiles,
    required this.size,
    required this.columns,
  });

  factory TilesLayout.of(
    List<RuleEntry> rules, {
    required double width,
    required TextTheme text,
    required TextScaler scaler,
  }) {
    RuleTileLayout lay(RuleEntry rule, double width) =>
        RuleTileLayout.of(rule, width: width, text: text, scaler: scaler);
    final half = (width - gap) / 2;
    var tiles = [for (final rule in rules) lay(rule, half)];
    final two = rules.length > 1 && tiles.every((t) => t.fits);
    if (!two) tiles = [for (final rule in rules) lay(rule, width)];
    final boxes = <Rect>[];
    var top = 0.0;
    for (var i = 0; i < tiles.length; i += two ? 2 : 1) {
      final alone = !two || i + 1 == tiles.length;
      if (alone) {
        // (Across both: with the whole width its words may be larger.)
        if (two) tiles[i] = lay(rules[i], width);
        boxes.add(Offset(0, top) & tiles[i].size);
        top += tiles[i].size.height + gap;
        continue;
      }
      final height = math.max(tiles[i].size.height, tiles[i + 1].size.height);
      tiles[i] = tiles[i].high(height);
      tiles[i + 1] = tiles[i + 1].high(height);
      boxes
        ..add(Offset(0, top) & tiles[i].size)
        ..add(Offset(half + gap, top) & tiles[i + 1].size);
      top += height + gap;
    }
    return TilesLayout(
      boxes: List.unmodifiable(boxes),
      tiles: List.unmodifiable(tiles),
      size: Size(width, math.max(0, top - gap)),
      columns: two ? 2 : 1,
    );
  }

  /// Each tile's place, and what stands where in it.
  final List<Rect> boxes;
  final List<RuleTileLayout> tiles;
  final Size size;
  final int columns;

  static const gap = 10.0;
}

/// A group of rules, closed and open (2026-12-24): its name with a dot for
/// each rule; closed, under it the words of all its rules on a line or two;
/// open, a tile for each rule. The same words stand in both, so they can fly
/// from one to the other.
@immutable
class GroupLayout {
  const GroupLayout._({
    required this.width,
    required this.header,
    required this.nameWidth,
    required this.line,
    required this.lineAt,
    required this.closed,
    required this.tiles,
    required this.open,
  });

  /// [place]: where the tiles stand in the width they have, for a group with
  /// more than tiles in it ("Fälle", `CasesLayout`); null: two in a row.
  factory GroupLayout.of(
    String name,
    List<RuleEntry> rules, {
    required double width,
    required TextTheme text,
    required TextScaler scaler,
    TilesLayout Function(double width)? place,
  }) {
    // The header: the name, and the dots at its right.
    final dots = dotsWidth(rules.length);
    final nameWidth = math.max(60.0, width - 2 * side - dots - 12);
    final painter = TextPainter(
      text: TextSpan(text: name, style: nameStyle(text)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: nameWidth);
    final header = math.max(44.0, 14 + painter.height + 4).ceilToDouble();
    painter.dispose();

    // Closed: every rule's words, one after the other, on as many lines as
    // they need. A rule's words stay together.
    final room = width - 2 * side;
    final line = [
      for (final rule in rules)
        switch (rule.glimpse) {
          final glimpse? => GlimpseLine.of(
            glimpse,
            look: GlimpseLook.line,
            text: text,
            scaler: scaler,
          ),
          null => GlimpseLine.title(
            rule.card.titleDe,
            text: text,
            scaler: scaler,
          ),
        },
    ];
    final lineAt = <Offset>[];
    var left = 0.0, top = header + 2;
    final row = line.isEmpty ? 0.0 : line.first.height;
    for (final words in line) {
      if (left > 0 && left + words.width > room + 0.01) {
        left = 0;
        top += row + 1;
      }
      lineAt.add(Offset(side + left, top));
      left += words.width + between;
    }

    // Open: the tiles.
    final tiles =
        place?.call(width - 2 * tilesSide) ??
        TilesLayout.of(
          rules,
          width: width - 2 * tilesSide,
          text: text,
          scaler: scaler,
        );
    return GroupLayout._(
      width: width,
      header: header,
      nameWidth: nameWidth,
      line: List.unmodifiable(line),
      lineAt: List.unmodifiable(lineAt),
      closed: (top + row + 12).ceilToDouble(),
      tiles: tiles,
      open: (header + 8 + tiles.size.height + 14).ceilToDouble(),
    );
  }

  final double width;

  /// How high its header is, and how wide its name may run.
  final double header, nameWidth;

  /// Closed: each rule's words, and where they stand from the card's top left
  /// corner.
  final List<GlimpseLine> line;
  final List<Offset> lineAt;

  /// The card's height, closed and open.
  final double closed, open;
  final TilesLayout tiles;

  /// Where the tiles begin, from the card's top left corner.
  Offset get tilesAt => Offset(tilesSide, header + 8);

  /// Where rule [i]'s words stand on its tile, from the card's top left
  /// corner.
  Offset wordsAt(int i) =>
      tilesAt + tiles.boxes[i].topLeft + tiles.tiles[i].wordsAt;

  static const side = 18.0, tilesSide = 12.0, radius = 20.0;

  /// Between one rule's words and the next one's.
  static const between = 18.0;

  static const dot = 7.0, dotGap = 5.0;
  static double dotsWidth(int rules) =>
      rules == 0 ? 0 : rules * dot + (rules - 1) * dotGap;

  static TextStyle nameStyle(TextTheme text) =>
      text.labelLarge!.copyWith(height: 1.3);
}
