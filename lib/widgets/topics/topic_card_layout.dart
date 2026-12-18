import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where a training's answer cards go under their sentence or question: the
/// placement check's constellations without a tutor beside them
/// (`CardField`): composed, level and balanced about the middle, never a
/// rigid grid; "Weiß nicht" in the middle under them. Pure.
@immutable
class OptionLayout {
  const OptionLayout({
    required this.prompt,
    required this.cards,
    required this.unsure,
    required this.scale,
    required this.template,
  });

  /// What they answer (a sentence), centred at the top; empty if none.
  final Rect prompt;

  /// The options, in the order they're shown.
  final List<Rect> cards;
  final Rect unsure;

  /// 1, or less if they had to shrink to fit (large text).
  final double scale;

  /// Which constellation ("arc", "brick", "column"; a dialogue's replies
  /// "learner"), for tests.
  final String template;

  Rect get cluster => [...cards, unsure].reduce((a, b) => a.expandToInclude(b));
}

abstract final class TopicCardLayout {
  /// Between cards, and under what they answer.
  static const gap = 10.0;

  /// Between two words side by side in rows of two.
  static const rowGap = 16.0;

  /// Between a dialogue's replies, one under the other.
  static const replyGap = 8.0;

  /// Keeps off the page's sides.
  static const side = 24.0;

  /// The least a dialogue's replies shrink to ([learnerReplies]).
  static const leastScale = 0.4;

  /// The cards of one question in a field [width] wide, from [top] down to
  /// [bottom], under their [prompt] (centred at the top; none if empty):
  /// words in a smile or rows of two, all of it shrunk alike if it must
  /// (large text).
  static OptionLayout layout({
    required double width,
    required double top,
    required double bottom,
    required List<Size> cards,
    required Size unsure,
    Size prompt = Size.zero,
  }) {
    Rect promptAt(double scale) => Rect.fromLTWH(
      (width - prompt.width * scale) / 2,
      top,
      prompt.width * scale,
      prompt.height * scale,
    );
    double under(Rect p) => p.isEmpty ? top : p.bottom + gap;
    const names = ['arc', 'brick'];
    for (final scale in [1.0, 0.9, 0.8, 0.7]) {
      final sized = [for (final c in cards) c * scale];
      final pill = unsure * scale;
      final p = promptAt(scale);
      for (final name in names) {
        final rects = _template(
          name,
          width: width,
          top: under(p),
          cards: sized,
          unsure: pill,
        );
        if (rects == null || rects.last.bottom > bottom) continue;
        return _spread(
          rects,
          prompt: p,
          bottom: bottom,
          scale: scale,
          template: name,
        );
      }
    }
    // Nothing fits: one column, shrunk to the room there is.
    final heights =
        cards.fold(0.0, (a, s) => a + s.height) + unsure.height + prompt.height;
    final s = math.min(
      1.0,
      math.max(0.4, (bottom - top - gap * (cards.length + 1)) / heights),
    );
    final p = promptAt(s);
    final rects = <Rect>[];
    var y = under(p);
    for (final c in [...cards, unsure]) {
      final size = c * s;
      rects.add(
        Rect.fromLTWH((width - size.width) / 2, y, size.width, size.height),
      );
      y += size.height + gap;
    }
    return OptionLayout(
      prompt: p,
      cards: rects.sublist(0, cards.length),
      unsure: rects.last,
      scale: s,
      template: 'column',
    );
  }

  static List<Rect>? _template(
    String name, {
    required double width,
    required double top,
    required List<Size> cards,
    required Size unsure,
  }) {
    final cx = width / 2;
    final room = width - 2 * side;
    Rect at(double centreX, double y, Size s) =>
        Rect.fromLTWH(centreX - s.width / 2, y, s.width, s.height);
    double tallest(Iterable<Size> sizes) =>
        sizes.fold(0.0, (a, s) => math.max(a, s.height));
    switch (name) {
      case 'arc':
        // All in one row, a smile: the middle ones a little lower.
        final n = cards.length;
        final total = cards.fold(0.0, (a, s) => a + s.width) + gap * (n - 1);
        if (total > room) return null;
        final rects = <Rect>[];
        var left = cx - total / 2;
        for (var i = 0; i < n; i++) {
          final s = cards[i];
          final t = n == 1 ? 0.0 : (i / (n - 1)) * 2 - 1;
          rects.add(
            Rect.fromLTWH(left, top + 12 * (1 - t * t), s.width, s.height),
          );
          left += s.width + gap;
        }
        return [...rects, at(cx, top + 12 + tallest(cards) + gap, unsure)];
      case 'brick':
        // Rows of two, each in the middle of the page.
        final rects = <Rect>[];
        var y = top;
        for (var i = 0; i < cards.length; i += 2) {
          final row = cards.sublist(i, math.min(i + 2, cards.length));
          final total =
              row.fold(0.0, (a, s) => a + s.width) + rowGap * (row.length - 1);
          if (total > room) return null;
          var left = cx - total / 2;
          for (final s in row) {
            rects.add(Rect.fromLTWH(left, y, s.width, s.height));
            left += s.width + rowGap;
          }
          y += tallest(row) + gap;
        }
        return [...rects, at(cx, y, unsure)];
    }
    return null;
  }

  /// Down into the free room a little (a third of it, at most 48 pt), so
  /// they don't hug what they answer.
  static OptionLayout _spread(
    List<Rect> rects, {
    required Rect prompt,
    required double bottom,
    required double scale,
    required String template,
  }) {
    final free = bottom - rects.last.bottom;
    final shift = math.max(0.0, math.min(free / 3, 48.0));
    final moved = [for (final r in rects) r.shift(Offset(0, shift))];
    return OptionLayout(
      prompt: prompt,
      cards: moved.sublist(0, moved.length - 1),
      unsure: moved.last,
      scale: scale,
      template: template,
    );
  }

  /// A dialogue's replies on the learner's side (2026-12-18): one under the
  /// other from [top], [replyGap] apart, each at its own width, their right
  /// edges on [right] (where the learner's lines in the chat end); "Weiß
  /// nicht" last, under them, on the same side. All of it shrunk alike if it
  /// must, to end above [bottom] (large text), never under 0.4.
  static OptionLayout learnerReplies({
    required double right,
    required double top,
    required double bottom,
    required List<Size> cards,
    required Size unsure,
  }) {
    final heights = cards.fold(0.0, (a, s) => a + s.height) + unsure.height;
    final room = bottom - top - replyGap * cards.length;
    final scale = heights <= 0
        ? 1.0
        : (room / heights).clamp(leastScale, 1.0).toDouble();
    final rects = <Rect>[];
    var y = top;
    for (final s in [...cards, unsure]) {
      final size = s * scale;
      rects.add(Rect.fromLTWH(right - size.width, y, size.width, size.height));
      y += size.height + replyGap;
    }
    return OptionLayout(
      prompt: Rect.zero,
      cards: rects.sublist(0, cards.length),
      unsure: rects.last,
      scale: scale,
      template: 'learner',
    );
  }
}
