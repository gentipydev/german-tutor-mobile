import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../placement/placement_items.dart';
import '../tutor_stage.dart';
import 'nico_outline.dart';
import 'tutor_outline.dart';

/// Which half of the page a card is on: his eyes sweep one half, then the
/// other, never one card.
enum CardSide { left, right }

/// Where one card goes, on the page (the stage's safe area).
@immutable
class CardSlot {
  const CardSlot({required this.rect, required this.from});

  /// Where it rests, level.
  final Rect rect;

  /// Where its centre comes in from, close by: nearer Nico's question, as if
  /// he laid the cards out from it; beside him, a little lower, so it never
  /// crosses him.
  final Offset from;

  CardSide sideIn(double width) =>
      rect.center.dx < width / 2 ? CardSide.left : CardSide.right;
}

/// The cards of one item laid out around Nico ([CardField.layout]).
@immutable
class CardLayout {
  const CardLayout({
    required this.prompt,
    required this.cards,
    required this.unsure,
    required this.scale,
    required this.template,
    required this.width,
  });

  /// His question's bubble, or the sentence card, at the top of the band.
  final Rect prompt;

  /// The options, in the order they're shown.
  final List<CardSlot> cards;

  /// The "Weiß nicht" card.
  final CardSlot unsure;

  /// 1, or less if the cards had to shrink to fit (large text).
  final double scale;

  /// Which constellation was used ("diamond", "arc", …), for tests and logs.
  final String template;

  /// The page's width.
  final double width;

  List<CardSlot> get all => [...cards, unsure];

  /// All the cards together, for his looks at them (never one card).
  Rect get cluster =>
      all.map((s) => s.rect).reduce((a, b) => a.expandToInclude(b));

  /// The middle of the cards on one side of the page; null if none is.
  Offset? centreOf(CardSide side) {
    final ones = [
      for (final s in all)
        if (s.sideIn(width) == side) s.rect.center,
    ];
    if (ones.isEmpty) return null;
    return ones.reduce((a, b) => a + b) / ones.length.toDouble();
  }

  /// Where a right answer goes: centred under his question.
  Rect stageFor(Size size) => Rect.fromLTWH(
    (width - size.width) / 2,
    prompt.bottom + CardField.gap,
    size.width,
    size.height,
  );
}

/// Lays the cards of a placement item out around Nico: in the free room
/// beside his jaw and in the band under him, dispersed rather than in a grid
/// (2026-12-10), and composed rather than thrown down (2026-12-14; they used
/// to be jittered, tilted and mirrored at random): everything level and
/// balanced about the middle of the page, the same for every item of a kind.
///
/// Hand-made constellations, tried in order: the first whose every card,
/// with [reach] around it, stays on the page, clear of him ([TutorOutline]),
/// of his question and of the other cards is used. What fits nowhere goes in
/// one column, shrunk if it must (large text). Pure: the same sizes and
/// stage give the same layout.
abstract final class CardField {
  /// Between cards, and under the prompt.
  static const gap = 10.0;

  /// Between a question's replies, stacked.
  static const replyGap = 8.0;

  /// Around a card: for its float, and to breathe.
  static const reach = 8.0;

  /// Keeps off the page's sides.
  static const side = 12.0;

  /// How far a card comes in: toward its place from his question, or up to
  /// it beside him.
  static const _travel = 24.0, _rise = 16.0;

  static CardLayout layout({
    required StageGeometry stage,
    required PlacementKind kind,
    required Size prompt,
    required List<Size> cards,
    required Size unsure,
    TutorOutline outline = NicoOutline.outline,
    double top = 44,
  }) {
    final width = stage.size.width;
    final field = Rect.fromLTRB(side, top, width - side, stage.size.height - 8);
    final promptRect = Rect.fromLTWH(
      (width - prompt.width) / 2,
      stage.bandTop,
      prompt.width,
      prompt.height,
    );
    final wide = kind == PlacementKind.talk;
    // Beside him only as a pair, one on each side (never one card alone by
    // his shoulder); a sentence's words always together under it, where
    // their way into it is short.
    final names = switch (kind) {
      PlacementKind.talk => const ['stack'],
      PlacementKind.picture => const ['diamond', 'arc', 'brick'],
      PlacementKind.gap || PlacementKind.build => const ['arc', 'brick'],
    };
    for (final scale in [1.0, 0.9, 0.8]) {
      final sized = [for (final s in cards) s * scale];
      final pill = unsure * scale;
      // "Weiß nicht" with the cards; where the band is too short for it
      // (long replies, small phones), up in the top bar instead.
      for (final up in [false, true]) {
        for (final name in names) {
          final rects = _template(
            name,
            outline: outline,
            stage: stage,
            field: field,
            prompt: promptRect,
            cards: sized,
            unsure: pill,
            up: up,
          );
          if (rects == null ||
              !_fits(
                rects,
                outline: outline,
                stage: stage,
                field: field,
                prompt: promptRect,
                up: up,
              )) {
            continue;
          }
          return _laid(
            _spread(
              rects,
              prompt: promptRect,
              field: field,
              wide: wide,
              up: up,
            ),
            stage: stage,
            prompt: promptRect,
            scale: scale,
            template: up ? '$name+up' : name,
          );
        }
      }
    }
    // Nothing fits: one column under the prompt, "Weiß nicht" in the bar,
    // all of it shrunk to the band if it must (very large text).
    final band = field.bottom - reach - stage.bandTop;
    final heights = cards.fold(0.0, (a, s) => a + s.height);
    final gaps = gap * cards.length;
    final s = math.min(
      1.0,
      math.max(0.3, (band - gaps) / (prompt.height + heights)),
    );
    final small = Rect.fromLTWH(
      (width - prompt.width * s) / 2,
      stage.bandTop,
      prompt.width * s,
      prompt.height * s,
    );
    return _laid(
      [
        ..._column(
          [for (final c in cards) c * s],
          top: small.bottom + gap,
          width: width,
        ),
        _bar(unsure * s, field: field, width: width),
      ],
      stage: stage,
      prompt: small,
      scale: s,
      template: 'column+up',
    );
  }

  /// Half the width of the progress dots' row, centred at the top.
  static const dotsHalf = 50.0;

  /// "Weiß nicht" up in the top bar, on the side away from "Beenden", left
  /// of the progress dots (shrunk to fit there with large text).
  static Rect _bar(Size size, {required Rect field, required double width}) {
    final room = width / 2 - dotsHalf - 4 - field.left;
    final s = math.min(1.0, math.min(room / size.width, 48 / size.height));
    return Rect.fromLTWH(field.left, 0, size.width * s, size.height * s);
  }

  static CardLayout _laid(
    List<Rect> rects, {
    required StageGeometry stage,
    required Rect prompt,
    required double scale,
    required String template,
  }) {
    CardSlot slot(Rect r) {
      if (r.bottom < stage.bandTop) {
        return CardSlot(rect: r, from: r.center + const Offset(0, _rise));
      }
      final way = prompt.center - r.center;
      return CardSlot(
        rect: r,
        from: r.center + way / math.max(1, way.distance) * _travel,
      );
    }

    final slots = [for (final r in rects) slot(r)];
    return CardLayout(
      prompt: prompt,
      cards: slots.sublist(0, slots.length - 1),
      unsure: slots.last,
      scale: scale,
      template: template,
      width: stage.size.width,
    );
  }

  /// The constellation [name]: the options' rects, then "Weiß nicht"'s; null
  /// if it can't take these cards.
  static List<Rect>? _template(
    String name, {
    required TutorOutline outline,
    required StageGeometry stage,
    required Rect field,
    required Rect prompt,
    required List<Size> cards,
    required Size unsure,
    bool up = false,
  }) {
    final width = stage.size.width;
    final cx = width / 2;
    final bandTop = prompt.bottom + gap;
    Rect at(double centreX, double top, Size s) =>
        Rect.fromLTWH(centreX - s.width / 2, top, s.width, s.height);
    double tallest(Iterable<Size> sizes) =>
        sizes.fold(0.0, (a, s) => math.max(a, s.height));
    // "Weiß nicht": in the middle, under the cards.
    Rect wayOut(double top) =>
        up ? _bar(unsure, field: field, width: width) : at(cx, top, unsure);

    switch (name) {
      case 'diamond':
        // Two beside him, two in a row under his question.
        if (cards.length != 4) return null;
        final pair = _pair(
          cards[0],
          cards[1],
          outline: outline,
          stage: stage,
          field: field,
        );
        if (pair == null) return null;
        return [
          pair.$1,
          pair.$2,
          at(width * 0.3, bandTop, cards[2]),
          at(width * 0.7, bandTop, cards[3]),
          wayOut(bandTop + tallest(cards.sublist(2)) + gap),
        ];
      case 'arc':
        // All in one row, a smile: the middle ones a little lower.
        final n = cards.length;
        final total = cards.fold(0.0, (a, s) => a + s.width) + gap * (n - 1);
        if (total > field.width) return null;
        final rects = <Rect>[];
        var left = cx - total / 2;
        for (var i = 0; i < n; i++) {
          final s = cards[i];
          final t = n == 1 ? 0.0 : (i / (n - 1)) * 2 - 1;
          rects.add(
            Rect.fromLTWH(left, bandTop + 12 * (1 - t * t), s.width, s.height),
          );
          left += s.width + gap;
        }
        return [...rects, wayOut(bandTop + 12 + tallest(cards) + gap)];
      case 'brick':
        // Rows of two, each in the middle of the page.
        final rects = <Rect>[];
        var top = bandTop;
        for (var i = 0; i < cards.length; i += 2) {
          final row = cards.sublist(i, math.min(i + 2, cards.length));
          final total =
              row.fold(0.0, (a, s) => a + s.width) + _rowGap * (row.length - 1);
          if (total > field.width) return null;
          var left = cx - total / 2;
          for (final s in row) {
            rects.add(Rect.fromLTWH(left, top, s.width, s.height));
            left += s.width + _rowGap;
          }
          top += tallest(row) + gap;
        }
        return [...rects, wayOut(top)];
      case 'stack':
        // The replies to his question, one under the other.
        final rects = <Rect>[];
        var top = bandTop;
        for (final s in cards) {
          rects.add(at(cx, top, s));
          top += s.height + replyGap;
        }
        return [...rects, wayOut(top)];
    }
    return null;
  }

  /// Between two words side by side in rows of two.
  static const _rowGap = 16.0;

  /// The cards under his question, moved down into the band's free room
  /// (two fifths of it, at most 70 pt; replies at most 36, to stay near his
  /// question), so the constellation spreads over the page rather than
  /// hugging the prompt. Cards beside him stay.
  static List<Rect> _spread(
    List<Rect> rects, {
    required Rect prompt,
    required Rect field,
    required bool wide,
    required bool up,
  }) {
    final below = [
      for (final (i, r) in rects.indexed)
        if (r.top >= prompt.bottom && !(up && i == rects.length - 1)) i,
    ];
    if (below.isEmpty) return rects;
    final lowest = below.map((i) => rects[i].bottom).reduce(math.max);
    final free = field.bottom - reach - lowest;
    if (free <= 0) return rects;
    final shift = math.min(free * 0.4, wide ? 36.0 : 70.0);
    return [
      for (final (i, r) in rects.indexed)
        below.contains(i) ? r.shift(Offset(0, shift)) : r,
    ];
  }

  /// How far a card may reach past [side] where it rests, if it must.
  static const _overSide = 4.0;

  /// Two spots beside his jaw, for a card on his left and one on his right:
  /// level with each other, as far from their side of the page as each
  /// other, the lowest that keep clear of him. None where there were none
  /// before he grew ([StageGeometry.ungrown]): his size moves the cards
  /// beside him, never which constellation is used. Where they only just fit
  /// beside him now (phones 400 wide), looked for again in finer steps and a
  /// little into the page's sides ([_overSide]).
  static (Rect, Rect)? _pair(
    Size onLeft,
    Size onRight, {
    required TutorOutline outline,
    required StageGeometry stage,
    required Rect field,
  }) {
    (Rect, Rect)? look(
      StageGeometry stage, {
      double step = 4,
      double over = 0,
    }) => _pairIn(
      onLeft,
      onRight,
      outline: outline,
      stage: stage,
      field: Rect.fromLTRB(
        field.left - over,
        field.top,
        field.right + over,
        field.bottom,
      ),
      step: step,
    );
    if (look(stage.ungrown) == null) return null;
    return look(stage) ?? look(stage, step: 1, over: _overSide);
  }

  static (Rect, Rect)? _pairIn(
    Size onLeft,
    Size onRight, {
    required TutorOutline outline,
    required StageGeometry stage,
    required Rect field,
    required double step,
  }) {
    final width = stage.size.width;
    // Beside his jaw and neck: below the middle of his figure, above the band.
    final highest = math.max(
      field.top + reach,
      stage.figure.top + stage.figure.height / 2,
    );
    final tall = math.max(onLeft.height, onRight.height);
    for (var y = stage.bandTop - gap - tall; y >= highest; y -= step) {
      final top = y - reach, bottom = y + tall + reach;
      final left = outline.leftOf(top, bottom, stage);
      final right = outline.rightOf(top, bottom, stage);
      if (left == null || right == null) continue;
      // The free room on each side, the card in its middle; both then as
      // near the page's side as the nearer one.
      final roomLeft = left - reach - field.left;
      final roomRight = field.right - (right + reach);
      if (roomLeft < onLeft.width || roomRight < onRight.width) continue;
      final inset = math.min(
        field.left + (roomLeft - onLeft.width) / 2,
        width - field.right + (roomRight - onRight.width) / 2,
      );
      final pair = (
        Rect.fromLTWH(inset, y, onLeft.width, onLeft.height),
        Rect.fromLTWH(
          width - inset - onRight.width,
          y,
          onRight.width,
          onRight.height,
        ),
      );
      if (outline.clear(pair.$1, stage, margin: reach) &&
          outline.clear(pair.$2, stage, margin: reach)) {
        return pair;
      }
    }
    return null;
  }

  static List<Rect> _column(
    List<Size> cards, {
    required double top,
    required double width,
  }) {
    final rects = <Rect>[];
    var y = top;
    for (final s in cards) {
      rects.add(Rect.fromLTWH((width - s.width) / 2, y, s.width, s.height));
      y += s.height + gap;
    }
    return rects;
  }

  /// Every card at its extremes stays on the page, clear of him, of the
  /// prompt and of each other.
  static bool _fits(
    List<Rect> rects, {
    required TutorOutline outline,
    required StageGeometry stage,
    required Rect field,
    required Rect prompt,
    bool up = false,
  }) {
    for (var i = 0; i < rects.length; i++) {
      final r = rects[i];
      // Up in the bar, "Weiß nicht" only has to stay clear of him.
      if (up && i == rects.length - 1) {
        if (!outline.clear(r, stage, margin: reach)) return false;
        continue;
      }
      // At its extremes a card may reach the page's last few points; where
      // it rests ([field]) keeps clear of the edges.
      final out = r.inflate(reach);
      if (r.left < field.left - _overSide ||
          r.right > field.right + _overSide ||
          out.top < field.top ||
          out.bottom > stage.size.height - 2) {
        return false;
      }
      if (!outline.clear(r, stage, margin: reach)) return false;
      if (out.overlaps(prompt)) return false;
      for (var j = 0; j < i; j++) {
        // At least 8 pt apart ([replyGap], the least in the templates).
        if (r.inflate(4).overlaps(rects[j].inflate(4))) {
          return false;
        }
      }
    }
    return true;
  }
}
