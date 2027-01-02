import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../light.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../spoken_language.dart';
import 'word_drawings.dart';

/// A reply, a learner's line in the chat, or a match card: the placement
/// check's reply card (`PlacementCard`, its colours for each [CardLook], its
/// hairline, its ring of light, its press), but its words wrap within its
/// width instead of being shrunk to one line, so a long reply reads at the
/// size of every other.
class ReplyCard extends StatefulWidget {
  const ReplyCard({
    super.key,
    required this.text,
    required this.size,
    this.look = CardLook.idle,
    this.onTap,
    this.ring,
    this.english = false,
    this.picture,
    this.words,
  });

  /// What it says; with a [picture], what the picture means (read out).
  final String text;

  /// A0's picture match: a word's drawing in place of the words (in the
  /// card's ink, so it turns sage and fades with it).
  final String? picture;

  /// Draws the words in place of the card's own text, in the ink the card
  /// has by then (a grammar card's answers, whose rule shows itself in them);
  /// null: the plain [text].
  final Widget Function(Color ink)? words;

  /// A picture card's size.
  static const pictureSize = Size(76, 60);

  /// As measured by [measure].
  final Size size;
  final CardLook look;
  final VoidCallback? onTap;

  /// The ring of light leaving it once as this runs 0 → 1; null: none.
  final Animation<double>? ring;

  /// Its words are English (a meaning): read in an English voice.
  final bool english;

  static const radius = 16.0;
  static const _dimmed = 0.42;
  static const _change = Duration(milliseconds: 300);

  /// Its size for [text], at most [maxWidth] wide: the words wrapped within
  /// it, the placement check's padding around them, a tap target's height at
  /// least.
  static Size measure(
    String text, {
    required double maxWidth,
    required TextTheme theme,
    required TextScaler scaler,
  }) {
    const pad = PlacementMetrics.replyPadding;
    final painter = TextPainter(
      text: TextSpan(text: text, style: PlacementMetrics.replyStyle(theme)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth - pad.horizontal);
    final size = Size(
      (painter.width + pad.horizontal).ceilToDouble(),
      (painter.height + pad.vertical)
          .clamp(PlacementMetrics.tapHeight, double.infinity)
          .ceilToDouble(),
    );
    painter.dispose();
    return size;
  }

  /// The widest word of [text] on its own: a card with less room for its words
  /// breaks it in the middle. (Without the padding around them.)
  static double widestWord(
    String text, {
    required TextTheme theme,
    required TextScaler scaler,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: PlacementMetrics.replyStyle(theme)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final width = painter.minIntrinsicWidth.ceilToDouble();
    painter.dispose();
    return width;
  }

  @override
  State<ReplyCard> createState() => _ReplyCardState();
}

class _ReplyCardState extends State<ReplyCard> {
  bool _down = false;

  void _press(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    if (down) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final colors = PlacementCard.colorsFor(
      widget.look,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    final change = context.motion(ReplyCard._change);
    final card = AnimatedContainer(
      duration: change,
      curve: AppMotion.settle,
      width: widget.size.width,
      height: widget.size.height,
      padding: widget.picture == null
          ? PlacementMetrics.replyPadding
          : EdgeInsets.zero,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(ReplyCard.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ReplyCard.radius),
        border: Border.all(color: colors.edge, width: colors.edgeWidth),
      ),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: colors.ink),
        duration: change,
        curve: AppMotion.settle,
        builder: (context, ink, _) => widget.picture == null
            ? widget.words?.call(ink!) ??
                  Text(
                    widget.text,
                    textWidthBasis: TextWidthBasis.longestLine,
                    style: PlacementMetrics.replyStyle(context.text)
                        .copyWith(color: ink),
                  )
            : Center(
                child: SizedBox.square(
                  // (A match card is [pictureSize]; a listening card is
                  // bigger, its drawing with it.)
                  dimension: widget.size.shortestSide - 18,
                  child: WordDrawingView(
                    drawing: widget.picture,
                    color: ink,
                    stroke: 1.3,
                  ),
                ),
              ),
      ),
    );
    return Semantics(
      container: true,
      button: widget.onTap != null,
      enabled: widget.onTap != null,
      attributedLabel: widget.english
          ? english(widget.text)
          : german(widget.text),
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: widget.onTap == null ? null : (_) => _press(true),
        onPointerUp: (_) => _press(false),
        onPointerCancel: (_) => _press(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          excludeFromSemantics: true,
          child: AnimatedScale(
            scale: _down ? 0.97 : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: widget.look == CardLook.dimmed ? ReplyCard._dimmed : 1,
              duration: change,
              curve: AppMotion.settle,
              child: LightRing(
                progress: widget.ring ?? kAlwaysDismissedAnimation,
                color: context.tutorColors.success,
                radius: ReplyCard.radius,
                child: card,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
