import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'spoken_language.dart';

/// One answer to a question Nico asks: a light pill that keeps him the
/// thing to look at.
///
/// At rest it's the sign-in buttons' soft glass: a translucent white fill
/// that lets the backdrop show through, a hairline edge, no elevation and no
/// shadow. Picked, it takes a soft tint, its words turn the accent colour,
/// and its edge takes the accent too, still a thin line
/// ([Hairline.state], 2026-12-14; a thick one before): the fill says it, not
/// the outline. Nothing is added to it and its size never changes (the
/// weight stays), so picking one never moves the others.
///
/// A pick is felt and seen under the finger: a light tick, a small dip, and
/// the tint spreading out from where the finger came down ([_spread]); let
/// go, the tint fades. With reduce motion all of it is instant.
///
/// Each chip keeps [margin] around its pill that also takes taps: chips
/// side by side are [height] + 2 × [margin] tall to a finger, with
/// 2 × [margin] between them.
///
/// A [hint] puts the same in English under the German, smaller and quieter,
/// for a learner who may need it; the pill grows to hold both lines.
class AnswerChip extends StatefulWidget {
  const AnswerChip({
    super.key,
    required this.text,
    required this.selected,
    required this.onPressed,
    this.lead,
    this.hint,
    this.ticked,
    this.exclusive = false,
    this.locale,
  });

  /// What it says, in German (or in [locale]).
  final String text;

  /// The language [text] is in, for screen readers, when it isn't German (a
  /// language named in itself: "Español").
  final Locale? locale;

  /// The same in English, under it; null: none.
  final String? hint;

  /// A small tick after its words: this one has been done. What a screen reader
  /// says for it, in German; null: none.
  final String? ticked;

  /// Said first, in bold (a level's code, "A0"), then " · " and [text].
  final String? lead;

  final bool selected;
  final VoidCallback? onPressed;

  /// One of a set where only one can be picked: screen readers hear a
  /// radio button.
  final bool exclusive;

  /// The pill's least height.
  static const height = 36.0;

  /// Around the pill, taking taps.
  static const margin = 4.0;

  static const _padding = 14.0;

  /// Above and below the two lines of a chip with a [hint].
  static const _hintPadding = 6.0;

  /// The glass, as on the sign-in buttons: how much white the fill holds,
  /// and how strong the hairline edge is (in the theme's ink).
  static const _fillLight = 0.65;
  static const _fillDark = 0.07;
  static const _edgeLight = 0.10;
  static const _edgeDark = 0.12;

  /// Picked: the accent's share of the fill, and of the edge (enough to hold
  /// 3:1 on the page, thin as it is: contrast_test.dart).
  static const _tintLight = 0.12;
  static const _tintDark = 0.18;
  static const _pickedEdge = 0.70;

  static const _change = Duration(milliseconds: 240);
  static const _pressedScale = 0.97;

  /// Picked, its tint spreads from the finger over this long.
  static const _spread = Duration(milliseconds: 420);

  /// The fill, edge and ink a chip paints, picked or not. Public so the
  /// contrast test checks exactly these.
  static ({Color fill, Color edge, double edgeWidth, Color ink}) colorsFor({
    required bool selected,
    required ColorScheme scheme,
  }) {
    final dark = scheme.brightness == Brightness.dark;
    final glass = Colors.white.withValues(alpha: dark ? _fillDark : _fillLight);
    if (!selected) {
      return (
        fill: glass,
        edge: scheme.onSurface.withValues(alpha: dark ? _edgeDark : _edgeLight),
        edgeWidth: Hairline.shape,
        ink: scheme.onSurface,
      );
    }
    return (
      fill: Color.alphaBlend(
        scheme.primary.withValues(alpha: dark ? _tintDark : _tintLight),
        glass,
      ),
      edge: scheme.primary.withValues(alpha: _pickedEdge),
      edgeWidth: Hairline.state,
      ink: scheme.primary,
    );
  }

  String get label => [?lead, text, ?ticked].join(' · ');

  @override
  State<AnswerChip> createState() => _AnswerChipState();
}

class _AnswerChipState extends State<AnswerChip>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;

  /// Where the last finger came down, in the pill: a pick spreads from it.
  Offset? _touch;

  /// The pick's tint: spreading from the finger as it's picked, fading as
  /// it's let go.
  late final _tint = AnimationController(
    vsync: this,
    duration: AnswerChip._spread,
    value: widget.selected ? 1 : 0,
  );
  bool _spreading = false;

  @override
  void didUpdateWidget(AnswerChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected) return;
    final calm = context.reduceMotion;
    _spreading = widget.selected && !calm;
    if (calm) {
      _tint.value = widget.selected ? 1 : 0;
    } else if (widget.selected) {
      _tint.forward(from: 0);
    } else {
      _tint.reverse();
    }
  }

  @override
  void dispose() {
    _tint.dispose();
    super.dispose();
  }

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  AttributedString _spoken(String text) => switch (widget.locale) {
    final locale? => spoken(text, locale),
    null => german(text),
  };

  void _tap() {
    final onPressed = widget.onPressed;
    if (onPressed == null) return;
    HapticFeedback.selectionClick();
    onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final colors = AnswerChip.colorsFor(
      selected: widget.selected,
      scheme: scheme,
    );
    // The glass under it, picked or not; the pick's tint is painted over it
    // ([_SpreadPainter]), so picked it ends as [colors].
    final glass = AnswerChip.colorsFor(selected: false, scheme: scheme).fill;
    final dark = scheme.brightness == Brightness.dark;
    final tint = scheme.primary.withValues(
      alpha: dark ? AnswerChip._tintDark : AnswerChip._tintLight,
    );
    final style = context.text.bodySmall!.copyWith(color: colors.ink);
    // Quieter than the German, and in the accent once picked.
    final hintStyle = context.text.bodySmall!.copyWith(
      fontSize: 12,
      height: 1.25,
      color: widget.selected ? colors.ink : scheme.onSurfaceVariant,
    );
    final hint = widget.hint;
    final enabled = widget.onPressed != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: widget.selected,
      inMutuallyExclusiveGroup: widget.exclusive,
      attributedLabel: hint == null
          ? _spoken(widget.label)
          : _spoken(widget.label) + english(', $hint'),
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled
            ? (details) {
                _touch =
                    details.localPosition -
                    const Offset(AnswerChip.margin, AnswerChip.margin);
                _press(true);
              }
            : null,
        onTapUp: enabled ? (_) => _press(false) : null,
        onTapCancel: enabled ? () => _press(false) : null,
        onTap: enabled ? _tap : null,
        child: Padding(
          padding: const EdgeInsets.all(AnswerChip.margin),
          child: AnimatedScale(
            scale: _pressed ? AnswerChip._pressedScale : 1,
            duration: context.motion(AppMotion.quick),
            curve: AppMotion.curve,
            child: AnimatedContainer(
              duration: context.motion(AnswerChip._change),
              curve: AppMotion.curve,
              constraints: const BoxConstraints(minHeight: AnswerChip.height),
              decoration: ShapeDecoration(
                color: glass,
                shape: const StadiumBorder(),
              ),
              // The edge goes on top: as the decoration it would pad the
              // pill by its width, and a firmer edge would grow the chip.
              foregroundDecoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: BorderSide(color: colors.edge, width: colors.edgeWidth),
                ),
              ),
              child: CustomPaint(
                painter: _SpreadPainter(
                  progress: _tint,
                  color: tint,
                  from: () => _touch,
                  spreading: () => _spreading,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: AnswerChip._padding,
                    vertical: hint == null ? 0 : AnswerChip._hintPadding,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: AnimatedDefaultTextStyle(
                          style: style,
                          duration: context.motion(AnswerChip._change),
                          curve: AppMotion.curve,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text.rich(
                                TextSpan(
                                  children: [
                                    if (widget.lead case final lead?) ...[
                                      TextSpan(
                                        text: lead,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const TextSpan(text: ' · '),
                                    ],
                                    TextSpan(text: widget.text),
                                  ],
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (hint != null)
                                AnimatedDefaultTextStyle(
                                  style: hintStyle,
                                  duration: context.motion(AnswerChip._change),
                                  curve: AppMotion.curve,
                                  child: Text(
                                    hint,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.ticked != null)
                        Padding(
                          padding: const EdgeInsets.only(left: Space.xs),
                          child: Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: context.tutorColors.success,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pick's tint, inside the pill: a circle growing from where the finger
/// came down ([from]; the middle without one) until it fills the pill, as
/// [progress] runs 0 → 1 while [spreading]; otherwise the whole pill, faded
/// by [progress].
class _SpreadPainter extends CustomPainter {
  _SpreadPainter({
    required this.progress,
    required this.color,
    required this.from,
    required this.spreading,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final Offset? Function() from;
  final bool Function() spreading;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0) return;
    final pill = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final paint = Paint()..color = color;
    if (!spreading() || t >= 1) {
      paint.color = color.withValues(alpha: color.a * t);
      canvas.drawRRect(pill, paint);
      return;
    }
    final centre = from() ?? size.center(Offset.zero);
    // Far enough to reach the pill's farthest corner.
    final reach = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((c) => (c - centre).distance).reduce(math.max);
    canvas
      ..save()
      ..clipRRect(pill);
    canvas.drawCircle(centre, reach * AppMotion.settle.transform(t), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpreadPainter old) => old.color != color;
}
