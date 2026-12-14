import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../placement/placement_items.dart';
import '../tutor_stage.dart';
import 'nico_outline.dart';

/// Which half of the page a card is on: his eyes sweep one half, then the
/// other, never one card.
enum CardSide { left, right }

/// Where one card goes, on the page (the stage's safe area).
@immutable
class CardSlot {
  const CardSlot({
    required this.rect,
    required this.angle,
    required this.from,
    required this.phase,
    required this.period,
  });

  /// Where it rests.
  final Rect rect;

  /// Its rest tilt, in radians.
  final double angle;

  /// Where its centre is dealt from: the nearest edge of the page, so it
  /// never crosses him.
  final Offset from;

  /// Its float: where in the cycle it starts (0–1), and how long a cycle
  /// takes (seconds).
  final double phase;
  final double period;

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

  /// Where a chosen card goes to be looked at: centred under the prompt.
  Rect stageFor(Size size) => Rect.fromLTWH(
    (width - size.width) / 2,
    prompt.bottom + CardField.gap,
    size.width,
    size.height,
  );
}

/// Lays the cards of a placement item out around Nico: in the free room
/// beside his jaw and in the band under him, scattered like cards put down
/// on a table rather than a grid (2026-12-10).
///
/// Hand-made constellations, tried in a seeded order (and mirrored at
/// random); the first whose every card, at its extremes (float, lift, tilt),
/// stays on the page, clear of him ([NicoOutline]), of his question and of
/// the other cards, is used, with a little seeded jitter if that still fits.
/// What fits nowhere goes in one loose column, shrunk if it must (large
/// text). Pure: the same sizes, stage and seed give the same layout.
abstract final class CardField {
  /// Between cards, and under the prompt.
  static const gap = 10.0;

  /// Between a question's replies, stacked.
  static const replyGap = 8.0;

  /// Around a card for its float, its lift and its tilt.
  static const reach = 8.0;

  /// Keeps off the page's sides.
  static const side = 12.0;

  static CardLayout layout({
    required StageGeometry stage,
    required PlacementKind kind,
    required Size prompt,
    required List<Size> cards,
    required Size unsure,
    required int seed,
    double top = 44,
  }) {
    final random = math.Random(seed);
    final width = stage.size.width;
    final field = Rect.fromLTRB(side, top, width - side, stage.size.height - 8);
    final promptRect = Rect.fromLTWH(
      (width - prompt.width) / 2,
      stage.bandTop,
      prompt.width,
      prompt.height,
    );
    final wide = kind == PlacementKind.talk;
    final mirror = random.nextBool();
    // Balanced (2026-12-10): beside him only as a pair, one on each side
    // (never one card alone by his shoulder); a sentence's words always
    // together under it, where their way into it is short.
    final names = switch (kind) {
      PlacementKind.talk => const ['stagger'],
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
          var rects = _template(
            name,
            stage: stage,
            field: field,
            prompt: promptRect,
            cards: sized,
            unsure: pill,
            mirror: mirror,
            up: up,
          );
          if (rects == null) continue;
          if (!_fits(
            rects,
            stage: stage,
            field: field,
            prompt: promptRect,
            up: up,
          )) {
            continue;
          }
          rects = _spread(
            rects,
            prompt: promptRect,
            field: field,
            wide: wide,
            up: up,
          );
          // A little out of line, like cards put down on a table: all of
          // them if that still fits, else only those under his question
          // (the room beside him is tight), else none.
          final jittered = _jitter(rects, random, wide: wide);
          final under = [
            for (final (i, r) in rects.indexed)
              r.top >= promptRect.bottom ? jittered[i] : r,
          ];
          bool fits(List<Rect> them) => _fits(
            them,
            stage: stage,
            field: field,
            prompt: promptRect,
            up: up,
          );
          final use = fits(jittered)
              ? jittered
              : fits(under)
              ? under
              : rects;
          return _laid(
            use,
            random,
            stage: stage,
            prompt: promptRect,
            wide: wide,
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
    final rects = [
      ..._column(
        [for (final c in cards) c * s],
        top: small.bottom + gap,
        width: width,
      ),
      _bar(unsure * s, field: field, mirror: mirror, width: width),
    ];
    return _laid(
      rects,
      random,
      stage: stage,
      prompt: small,
      wide: wide,
      scale: s,
      template: 'column+up',
    );
  }

  /// Half the width of the progress dots' row, centred at the top.
  static const dotsHalf = 50.0;

  /// "Weiß nicht" up in the top bar, on the side away from "Beenden", left
  /// of the progress dots (shrunk to fit there with large text).
  static Rect _bar(
    Size size, {
    required Rect field,
    required bool mirror,
    required double width,
  }) {
    final room = width / 2 - dotsHalf - 4 - field.left;
    final s = math.min(1.0, math.min(room / size.width, 48 / size.height));
    return Rect.fromLTWH(field.left, 0, size.width * s, size.height * s);
  }

  static CardLayout _laid(
    List<Rect> rects,
    math.Random random, {
    required StageGeometry stage,
    required Rect prompt,
    required bool wide,
    required double scale,
    required String template,
  }) {
    final width = stage.size.width, height = stage.size.height;
    final tilt = wide ? 1.0 : 3.0;
    CardSlot slot(Rect r, {bool level = false}) {
      final left = r.center.dx < width / 2;
      // Beside him: in from the nearest side; under him: up from the bottom.
      final besideHim = r.bottom < stage.bandTop;
      final from = besideHim
          ? Offset(left ? -r.width : width + r.width, r.center.dy + 30)
          : Offset(
              r.center.dx + (r.center.dx - width / 2) * 0.25,
              height + r.height,
            );
      return CardSlot(
        rect: r,
        angle: level ? 0 : (random.nextDouble() * 2 - 1) * tilt * math.pi / 180,
        from: from,
        phase: random.nextDouble(),
        period: 3.2 + 1.4 * random.nextDouble(),
      );
    }

    final slots = [
      for (final (i, r) in rects.indexed)
        // "Weiß nicht" lies level.
        slot(r, level: i == rects.length - 1),
    ];
    return CardLayout(
      prompt: prompt,
      cards: slots.sublist(0, slots.length - 1),
      unsure: slots.last,
      scale: scale,
      template: template,
      width: width,
    );
  }

  /// The constellation [name]: the options' rects, then "Weiß nicht"'s; null
  /// if it can't take these cards.
  static List<Rect>? _template(
    String name, {
    required StageGeometry stage,
    required Rect field,
    required Rect prompt,
    required List<Size> cards,
    required Size unsure,
    required bool mirror,
    bool up = false,
  }) {
    final width = stage.size.width;
    final bar = _bar(unsure, field: field, mirror: mirror, width: width);
    final cx = width / 2;
    final bandTop = prompt.bottom + gap;
    double x(double share) => mirror ? width - share * width : share * width;
    Rect at(double centreX, double top, Size s) =>
        Rect.fromLTWH(centreX - s.width / 2, top, s.width, s.height);
    double tallest(Iterable<Size> sizes) =>
        sizes.fold(0.0, (a, s) => math.max(a, s.height));

    switch (name) {
      case 'diamond':
        // Two beside him, the rest in a row under his question.
        if (cards.length < 3) return null;
        final first = _pocket(
          cards[0],
          left: !mirror,
          stage: stage,
          field: field,
        );
        final second = _pocket(
          cards[1],
          left: mirror,
          stage: stage,
          field: field,
        );
        if (first == null || second == null) return null;
        final rest = cards.sublist(2);
        final shares = rest.length == 1 ? [0.5] : [0.3, 0.7];
        if (rest.length > 2) return null;
        final row = [
          for (var i = 0; i < rest.length; i++)
            at(x(shares[i]), bandTop, rest[i]),
        ];
        final below = bandTop + tallest(rest) + gap;
        return [first, second, ...row, up ? bar : at(x(0.5), below, unsure)];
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
        final below = bandTop + 12 + tallest(cards) + gap;
        return [...rects, up ? bar : at(x(0.5), below, unsure)];
      case 'brick':
        // Rows of two, each row offset from the one above.
        final rects = <Rect>[];
        var top = bandTop;
        for (var i = 0; i < cards.length; i += 2) {
          final row = cards.sublist(i, math.min(i + 2, cards.length));
          final odd = (i ~/ 2).isOdd;
          final shares = row.length == 1
              ? [odd ? 0.62 : 0.38]
              : (odd ? [0.36, 0.74] : [0.26, 0.64]);
          for (var j = 0; j < row.length; j++) {
            rects.add(at(x(shares[j]), top, row[j]));
          }
          top += tallest(row) + gap;
        }
        return [...rects, up ? bar : at(x(0.5), top, unsure)];
      case 'stagger':
        // His question's replies: one under the other, each a little aside.
        const offsets = [-14.0, 18.0, -6.0, 10.0];
        final rects = <Rect>[];
        var top = bandTop;
        for (var i = 0; i < cards.length; i++) {
          final s = cards[i];
          final dx = offsets[i % offsets.length] * (mirror ? -1 : 1);
          final left = (cx - s.width / 2 + dx).clamp(
            field.left,
            math.max(field.left, field.right - s.width),
          );
          rects.add(Rect.fromLTWH(left.toDouble(), top, s.width, s.height));
          top += s.height + replyGap;
        }
        return [...rects, up ? bar : at(cx, top, unsure)];
    }
    return null;
  }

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

  /// A spot beside his jaw (on his [left] or right) for a card of [size]:
  /// the lowest that keeps clear of him, centred in the room there. None
  /// where there was none before he grew ([StageGeometry.ungrown]): his size
  /// moves the cards beside him, never which constellation is used. Where
  /// the card only just fits beside him now (phones 400 wide), looked for
  /// again in finer steps and a little into the page's side ([_overSide]).
  static Rect? _pocket(
    Size size, {
    required bool left,
    required StageGeometry stage,
    required Rect field,
  }) {
    Rect? look(StageGeometry stage, {double step = 4, double over = 0}) =>
        _pocketIn(
          size,
          left: left,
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

  static Rect? _pocketIn(
    Size size, {
    required bool left,
    required StageGeometry stage,
    required Rect field,
    required double step,
  }) {
    // Beside his jaw and neck: below the middle of his figure, above the band.
    final highest = math.max(
      field.top + reach,
      stage.figure.top + stage.figure.height / 2,
    );
    for (var y = stage.bandTop - gap - size.height; y >= highest; y -= step) {
      final top = y - reach, bottom = y + size.height + reach;
      final double from, to;
      if (left) {
        final edge = NicoOutline.leftOf(top, bottom, stage);
        if (edge == null) continue;
        from = field.left;
        to = edge - reach;
      } else {
        final edge = NicoOutline.rightOf(top, bottom, stage);
        if (edge == null) continue;
        from = edge + reach;
        to = field.right;
      }
      if (to - from < size.width) continue;
      final rect = Rect.fromLTWH(
        from + (to - from - size.width) / 2,
        y,
        size.width,
        size.height,
      );
      if (NicoOutline.clear(rect, stage, margin: reach)) return rect;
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

  static List<Rect> _jitter(
    List<Rect> rects,
    math.Random random, {
    required bool wide,
  }) => [
    for (final (i, r) in rects.indexed)
      // "Weiß nicht" keeps its place: a way out, not one of the cards.
      if (i == rects.length - 1)
        r
      else
        r.shift(
          Offset(
            (random.nextDouble() * 2 - 1) * (wide ? 4 : 8),
            (random.nextDouble() * 2 - 1) * (wide ? 3 : 6),
          ),
        ),
  ];

  /// Every card at its extremes stays on the page, clear of him, of the
  /// prompt and of each other.
  static bool _fits(
    List<Rect> rects, {
    required StageGeometry stage,
    required Rect field,
    required Rect prompt,
    bool up = false,
  }) {
    for (var i = 0; i < rects.length; i++) {
      final r = rects[i];
      // Up in the bar, "Weiß nicht" only has to stay clear of him.
      if (up && i == rects.length - 1) {
        if (!NicoOutline.clear(r, stage, margin: reach)) return false;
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
      if (!NicoOutline.clear(r, stage, margin: reach)) return false;
      if (out.overlaps(prompt)) return false;
      for (var j = 0; j < i; j++) {
        // At rest at least 8 pt apart ([gap] in the templates, less jitter).
        if (r.inflate(4).overlaps(rects[j].inflate(4))) {
          return false;
        }
      }
    }
    return true;
  }
}
