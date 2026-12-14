import 'package:flutter/material.dart';

import '../../placement/placement_items.dart';
import '../speech_bubble.dart';
import 'sentence_flow.dart';

/// The sizes of the placement check's cards and prompts, measured with the
/// very styles they're drawn with, so the layout ([CardField]) knows where
/// everything goes before a frame is drawn, and the widgets draw at exactly
/// those sizes.
abstract final class PlacementMetrics {
  /// A picture card's side, and its emoji's size: a little smaller on
  /// narrower phones, so one fits beside his jaw.
  static double pictureSide(double screenWidth) => screenWidth < 400 ? 68 : 76;
  static double emojiSize(double side) => side * 0.5;

  /// A word card (gap, build): its padding and least height (a tap target).
  static const wordPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 10);
  static const tapHeight = 48.0;

  /// A reply card (talk).
  static const replyPadding = EdgeInsets.fromLTRB(16, 10, 16, 10);
  static double replyMaxWidth(double screenWidth) =>
      (screenWidth * 0.9).clamp(0, 380).toDouble();

  /// "Weiß nicht": quiet words with no outline, 48 tall to a finger.
  static const unsureText = 'Weiß nicht';
  static const unsurePadding = EdgeInsets.symmetric(horizontal: 16);

  /// The sentence card of a gap or build item.
  static const sentencePadding = EdgeInsets.fromLTRB(20, 14, 20, 14);
  static double sentenceMaxWidth(double screenWidth) => screenWidth - 2 * 24;

  /// His question in his bubble (picture, talk), as wide as the band allows.
  static double bubbleMaxWidth(double screenWidth) => screenWidth - 2 * 24;

  static TextStyle wordStyle(TextTheme text) => text.titleMedium!;
  static TextStyle replyStyle(TextTheme text) => text.bodyLarge!;
  static TextStyle unsureStyle(TextTheme text) => text.labelLarge!;

  /// The sentence in plain weight, at its words' size and on their line, so
  /// the word put into it stands out.
  static TextStyle sentenceStyle(TextTheme text) =>
      wordStyle(text).copyWith(fontWeight: FontWeight.w400);
  static TextStyle bubbleStyle(TextTheme text) => text.bodyLarge!;

  static Size _text(
    String text,
    TextStyle style,
    TextScaler scaler, {
    double maxWidth = double.infinity,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
    final size = Size(
      painter.width.ceilToDouble(),
      painter.height.ceilToDouble(),
    );
    painter.dispose();
    return size;
  }

  /// The card for [option] of a [kind] item.
  static Size card(
    PlacementOption option,
    PlacementKind kind, {
    required TextTheme text,
    required TextScaler scaler,
    required double screenWidth,
  }) {
    switch (kind) {
      case PlacementKind.picture:
        return Size.square(pictureSide(screenWidth));
      case PlacementKind.talk:
        final max = replyMaxWidth(screenWidth) - replyPadding.horizontal;
        final t = _text(option.text, replyStyle(text), scaler, maxWidth: max);
        return Size(
          t.width + replyPadding.horizontal,
          (t.height + replyPadding.vertical).clamp(tapHeight, double.infinity),
        );
      case PlacementKind.gap || PlacementKind.build:
        final t = _text(option.text, wordStyle(text), scaler);
        return Size(
          t.width + wordPadding.horizontal,
          (t.height + wordPadding.vertical).clamp(tapHeight, double.infinity),
        );
    }
  }

  static Size unsure({required TextTheme text, required TextScaler scaler}) {
    final t = _text(unsureText, unsureStyle(text), scaler);
    return Size(
      t.width + unsurePadding.horizontal,
      (t.height + 16).clamp(tapHeight, double.infinity),
    );
  }

  /// The pieces of [sentence], its slots (`___`) as nulls.
  static List<String?> pieces(String sentence) {
    final out = <String?>[];
    final parts = sentence.split(PlacementItem.slot);
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isNotEmpty) out.add(parts[i]);
      if (i < parts.length - 1) out.add(null);
    }
    return out;
  }

  /// The room a gap or build item's sentence card needs: the largest it
  /// gets, whatever is put into its slots ([SentenceFlow.reserve]).
  static Size sentence(
    PlacementItem item, {
    required TextTheme text,
    required TextScaler scaler,
    required double screenWidth,
  }) => SentenceFlow.of(
    item,
    text: text,
    scaler: scaler,
    screenWidth: screenWidth,
  ).reserve;

  /// His bubble holding [line] (and its English [hint], if shown).
  static Size bubble(
    String line, {
    String? hint,
    required TextTheme text,
    required TextScaler scaler,
    required double screenWidth,
  }) {
    final max = bubbleMaxWidth(screenWidth) - SpeechBubble.padding.horizontal;
    final words = _text(line, bubbleStyle(text), scaler, maxWidth: max);
    var width = words.width, height = words.height;
    if (hint != null) {
      final h = _text(hint, text.bodySmall!, scaler, maxWidth: max);
      width = width > h.width ? width : h.width;
      height += 4 + h.height;
    }
    return Size(
      width + SpeechBubble.padding.horizontal,
      height + SpeechBubble.padding.vertical + SpeechBubble.tailHeight,
    );
  }
}
