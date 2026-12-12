import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../spoken_language.dart';
import 'placement_metrics.dart';

/// How a placement card looks now.
enum CardLook {
  /// Waiting to be picked.
  idle,

  /// Picked, before Nico says how it went.
  chosen,

  /// Picked, and right: a sage edge and a soft glow.
  right,

  /// Picked, and wrong: dimmed, out of the way.
  dimmed,

  /// The correct one, shown after a wrong answer or "Weiß nicht": the sage
  /// edge without the glow (the glow is for the learner's own right answer).
  reveal,

  /// A gap's wrong word, stepped down out of the sentence: smaller, dimmed,
  /// a line through it.
  struck,
}

/// The faint tints of the idle cards, from the welcome confetti's palette
/// (never sage: sage says "right").
const _tints = [
  Color(0xFFA5AEE9), // periwinkle
  Color(0xFFC0ABDB), // lavender
  Color(0xFFECAE8E), // apricot
  Color(0xFFE6B875), // honey
  Color(0xFF97C1DB), // mist blue
];

/// One card of the placement check: an emoji, a word, a reply, or the
/// dashed "Weiß nicht". The app's soft glass (as [AnswerChip]), no shadow (on
/// glass it reads as a smudge), a faint tint of its own. Drawn at exactly the
/// size [PlacementMetrics] measured.
class PlacementCard extends StatefulWidget {
  const PlacementCard({
    super.key,
    required this.kind,
    required this.size,
    required this.onTap,
    this.option,
    this.tint = 0,
    this.look = CardLook.idle,
    this.scale = 1,
    this.seated = false,
    this.onPress,
  });

  /// "Weiß nicht" when null.
  final PlacementOption? option;
  final PlacementKind kind;
  final Size size;

  /// Which of the tints it takes.
  final int tint;
  final CardLook look;

  /// Below 1 when the layout had to shrink the cards (large text).
  final double scale;

  /// In a slot of the sentence (gap, build): drawn [seatedInset] lower, just
  /// where the slot's dashes were.
  final bool seated;

  /// Null: it takes no taps.
  final VoidCallback? onTap;

  /// A finger came down on it (true) or left it (false).
  final ValueChanged<bool>? onPress;

  bool get unsure => option == null;

  /// A seated card is drawn this much lower than its tap area.
  static const seatedInset = 8.0;

  /// A struck word's size.
  static const struckScale = 0.86;

  static const _change = Duration(milliseconds: 240);
  static const _pressed = 0.97;

  @override
  State<PlacementCard> createState() => _PlacementCardState();
}

class _PlacementCardState extends State<PlacementCard> {
  bool _down = false;

  void _press(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    widget.onPress?.call(down);
    if (down) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tutor = context.tutorColors;
    final dark = scheme.brightness == Brightness.dark;
    final glass = AnswerChip.colorsFor(selected: false, scheme: scheme);
    final tint = _tints[widget.tint % _tints.length];
    final radius =
        switch (widget.kind) {
          PlacementKind.picture => 20.0,
          PlacementKind.talk => 16.0,
          _ => widget.size.height / 2,
        } *
        widget.scale;
    final (Color fill, Color edge, double edgeWidth) = switch (widget.look) {
      _ when widget.unsure => (
        Colors.transparent,
        scheme.onSurface.withValues(alpha: dark ? 0.35 : 0.28),
        1.0,
      ),
      CardLook.idle => (
        Color.alphaBlend(
          tint.withValues(alpha: dark ? 0.14 : 0.10),
          glass.fill,
        ),
        glass.edge,
        glass.edgeWidth,
      ),
      CardLook.chosen => (
        Color.alphaBlend(
          scheme.primary.withValues(alpha: dark ? 0.16 : 0.10),
          glass.fill,
        ),
        scheme.primary,
        1.25,
      ),
      CardLook.right => (
        Color.alphaBlend(
          tutor.success.withValues(alpha: dark ? 0.22 : 0.16),
          glass.fill,
        ),
        tutor.success,
        2.0,
      ),
      CardLook.reveal => (
        Color.alphaBlend(
          tutor.success.withValues(alpha: dark ? 0.22 : 0.16),
          glass.fill,
        ),
        tutor.success,
        1.5,
      ),
      CardLook.dimmed ||
      CardLook.struck => (glass.fill, glass.edge, glass.edgeWidth),
    };
    final ink = switch (widget.look) {
      CardLook.right || CardLook.reveal => tutor.onSuccessContainer,
      CardLook.chosen => scheme.primary,
      CardLook.struck => scheme.onSurfaceVariant,
      _ when widget.unsure => scheme.onSurfaceVariant,
      _ => scheme.onSurface,
    };
    final glow = widget.look == CardLook.right;
    final faded =
        widget.look == CardLook.dimmed || widget.look == CardLook.struck;
    final struck = widget.look == CardLook.struck;

    // A shrunk card's words are set smaller (not painted smaller: that left
    // them their full width, and the card shrank them a second time).
    TextStyle sized(TextStyle style) => widget.scale == 1
        ? style
        : style.copyWith(fontSize: style.fontSize! * widget.scale);

    final Widget face = switch (widget.kind) {
      _ when widget.unsure => Text(
        PlacementMetrics.unsureText,
        maxLines: 1,
        style: sized(PlacementMetrics.unsureStyle(context.text))
            .copyWith(color: ink),
      ),
      PlacementKind.picture => Text(
        widget.option!.text,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: PlacementMetrics.emojiSize(
            widget.size.height / widget.scale,
          ),
          height: 1.1,
          fontWeight: FontWeight.w800,
          color: ink,
          fontFamily: context.text.displaySmall?.fontFamily,
        ),
      ),
      PlacementKind.talk => Text(
        widget.option!.text,
        textAlign: TextAlign.center,
        textWidthBasis: TextWidthBasis.longestLine,
        style: sized(PlacementMetrics.replyStyle(context.text))
            .copyWith(color: ink),
      ),
      _ => Text(
        widget.option!.text,
        maxLines: 1,
        style: sized(PlacementMetrics.wordStyle(context.text)).copyWith(
          color: ink,
          decoration: struck ? TextDecoration.lineThrough : null,
          decorationColor: ink,
          decorationThickness: 1.6,
        ),
      ),
    };

    final padding = switch (widget.kind) {
      _ when widget.unsure => PlacementMetrics.unsurePadding,
      PlacementKind.talk => PlacementMetrics.replyPadding,
      PlacementKind.picture => EdgeInsets.zero,
      // A seated word keeps its place in a lower pill.
      _ when widget.seated => PlacementMetrics.wordPadding.copyWith(
        top: PlacementMetrics.wordPadding.top - PlacementCard.seatedInset / 2,
        bottom:
            PlacementMetrics.wordPadding.bottom - PlacementCard.seatedInset / 2,
      ),
      _ => PlacementMetrics.wordPadding,
    };
    final lower = widget.unsure || widget.seated
        ? PlacementCard.seatedInset * widget.scale
        : 0.0;

    final card = AnimatedContainer(
      duration: context.motion(PlacementCard._change),
      curve: Curves.easeOutCubic,
      width: widget.size.width,
      // "Weiß nicht" and a seated word are drawn 40 tall in a 48 tall tap
      // area.
      height: widget.size.height - lower,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: tutor.success.withValues(alpha: dark ? 0.35 : 0.28),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      foregroundDecoration: widget.unsure
          ? _DashedBorder(color: edge, radius: radius)
          : BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: edge, width: edgeWidth),
            ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: padding * widget.scale,
            child: widget.kind == PlacementKind.picture && !widget.unsure
                ? Transform.scale(scale: widget.scale, child: face)
                : face,
          ),
        ),
      ),
    );

    final label = switch (widget.option) {
      null => german('Weiß nicht'),
      final o when o.isPicture => english(o.label!),
      final o => german(o.text.replaceAll(' ', ' ')),
    };

    return Semantics(
      container: true,
      button: true,
      enabled: widget.onTap != null,
      attributedLabel: label,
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
            scale: _down ? PlacementCard._pressed : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: faded ? 0.55 : 1,
              duration: context.motion(PlacementCard._change),
              child: AnimatedScale(
                scale: struck ? PlacementCard.struckScale : 1,
                duration: context.motion(PlacementCard._change),
                curve: Curves.easeOutCubic,
                child: SizedBox.fromSize(
                  size: widget.size,
                  child: Center(child: card),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Weiß nicht"'s dashed edge.
class _DashedBorder extends Decoration {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _DashPainter(this);

  @override
  bool operator ==(Object other) =>
      other is _DashedBorder && other.color == color && other.radius == radius;

  @override
  int get hashCode => Object.hash(color, radius);
}

class _DashPainter extends BoxPainter {
  _DashPainter(this.border);

  final _DashedBorder border;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final rect = (offset & size).deflate(0.5);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(border.radius)));
    final paint = Paint()
      ..color = border.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const dash = 5.0, gap = 4.0;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
      }
    }
  }
}
