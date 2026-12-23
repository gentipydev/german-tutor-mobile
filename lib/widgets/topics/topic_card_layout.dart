import 'package:flutter/widgets.dart';

/// Where a dialogue's replies stand under the chat, with "Weiß nicht" last.
/// (An exercise's answers have their own page since 2026-12-23,
/// `../exercise/`.) Pure.
@immutable
class OptionLayout {
  const OptionLayout({
    required this.cards,
    required this.unsure,
    required this.scale,
  });

  /// The options, in the order they're shown.
  final List<Rect> cards;
  final Rect unsure;

  /// 1, or less if they had to shrink to fit (large text).
  final double scale;
}

abstract final class TopicCardLayout {
  /// Between a dialogue's replies, one under the other.
  static const replyGap = 8.0;

  /// Keeps off the page's sides.
  static const side = 24.0;

  /// The least a dialogue's replies shrink to ([learnerReplies]).
  static const leastScale = 0.4;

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
      cards: rects.sublist(0, cards.length),
      unsure: rects.last,
      scale: scale,
    );
  }
}
