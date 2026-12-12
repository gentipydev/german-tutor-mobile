import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'spoken_language.dart';

/// One answer to a question Nico asks: a light pill that keeps him the
/// thing to look at.
///
/// At rest it's the sign-in buttons' soft glass: a translucent white fill
/// that lets the backdrop show through, a hairline edge, no elevation and no
/// shadow. Picked, it takes a faint tint and a firmer edge in the accent
/// colour, and its words turn the accent colour too. Its size never changes
/// (the weight stays), so picking one never moves the others. The changes
/// ease in over [_change], and a press dips it a little.
///
/// Since 2026-12-12 a pick feels like one: a light tick under the finger,
/// the tint spreading out from where the finger came down ([_spread]), and a
/// little give ([_popScale]); let go, the tint fades. On a question that
/// takes several answers (not [exclusive]) a picked chip carries a small
/// check on its corner, which takes no room: the learner sees that more than
/// one may be picked. With reduce motion all of it is instant.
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
    this.exclusive = false,
  });

  /// What it says, in German.
  final String text;

  /// The same in English, under it; null: none.
  final String? hint;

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
  static const _fillLight = 0.55;
  static const _fillDark = 0.06;
  static const _edgeLight = 0.12;
  static const _edgeDark = 0.14;
  static const _hairline = 0.5;

  /// Picked: the accent's share of the fill, and the edge's width.
  static const _tintLight = 0.10;
  static const _tintDark = 0.16;
  static const _pickedEdge = 1.25;

  static const _change = Duration(milliseconds: 200);
  static const _pressedScale = 0.97;

  /// Picked, its tint spreads from the finger over this long, and it gives a
  /// little (to [_popScale] and back) over [_popTime].
  static const _spread = Duration(milliseconds: 320);
  static const _popTime = Duration(milliseconds: 340);
  static const _popScale = 1.04;

  /// The check on a picked chip of a question that takes several answers.
  static const _checkSize = 16.0;
  static const _checkTime = Duration(milliseconds: 260);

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
        edgeWidth: _hairline,
        ink: scheme.onSurface,
      );
    }
    return (
      fill: Color.alphaBlend(
        scheme.primary.withValues(alpha: dark ? _tintDark : _tintLight),
        glass,
      ),
      edge: scheme.primary,
      edgeWidth: _pickedEdge,
      ink: scheme.primary,
    );
  }

  String get label => lead == null ? text : '$lead · $text';

  @override
  State<AnswerChip> createState() => _AnswerChipState();
}

class _AnswerChipState extends State<AnswerChip> with TickerProviderStateMixin {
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

  /// A little give as it's picked.
  late final _pop = AnimationController(
    vsync: this,
    duration: AnswerChip._popTime,
  );
  late final _popScale = _pop.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: AnswerChip._popScale,
        ).chain(CurveTween(curve: AppMotion.curveEnter)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: AnswerChip._popScale,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 60,
      ),
    ]),
  );

  /// The check on a chip of a question that takes several answers.
  late final _check = AnimationController(
    vsync: this,
    duration: AnswerChip._checkTime,
    value: widget.selected ? 1 : 0,
  );

  @override
  void didUpdateWidget(AnswerChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected) return;
    final calm = context.reduceMotion;
    if (widget.selected) {
      _spreading = !calm;
      if (calm) {
        _tint.value = 1;
        _check.value = 1;
      } else {
        _tint.forward(from: 0);
        _pop.forward(from: 0);
        _check.forward(from: 0);
      }
    } else {
      _spreading = false;
      if (calm) {
        _tint.value = 0;
        _check.value = 0;
      } else {
        _tint.reverse();
        _check.reverse();
      }
    }
  }

  @override
  void dispose() {
    _tint.dispose();
    _pop.dispose();
    _check.dispose();
    super.dispose();
  }

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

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
    final several = !widget.exclusive;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: widget.selected,
      inMutuallyExclusiveGroup: widget.exclusive,
      attributedLabel: hint == null
          ? german(widget.label)
          : german(widget.label) + english(', $hint'),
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
            child: ScaleTransition(
              scale: _popScale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: context.motion(AnswerChip._change),
                    curve: AppMotion.curve,
                    constraints: const BoxConstraints(
                      minHeight: AnswerChip.height,
                    ),
                    decoration: ShapeDecoration(
                      color: glass,
                      shape: const StadiumBorder(),
                    ),
                    // The edge goes on top: as the decoration it would pad
                    // the pill by its width, and a firmer edge would grow
                    // the chip.
                    foregroundDecoration: ShapeDecoration(
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: colors.edge,
                          width: colors.edgeWidth,
                        ),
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
                                        duration: context.motion(
                                          AnswerChip._change,
                                        ),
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
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Several can be picked: each picked one carries a check,
                  // on its corner, taking no room.
                  if (several)
                    Positioned(
                      top: -AnswerChip._checkSize / 2 + 2,
                      right: -AnswerChip._checkSize / 2 + 6,
                      child: _Check(
                        shown: _check,
                        fill: scheme.primary,
                        ink: scheme.onPrimary,
                        ring: scheme.surface,
                      ),
                    ),
                ],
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
    canvas.drawCircle(centre, reach * Curves.easeOutCubic.transform(t), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpreadPainter old) => old.color != color;
}

/// The check on a picked chip of a question that takes several answers: a
/// small accent disc with a tick, ringed in the page's colour so it stands
/// clear of the chip's edge; it pops in as [shown] runs 0 → 1.
class _Check extends StatelessWidget {
  const _Check({
    required this.shown,
    required this.fill,
    required this.ink,
    required this.ring,
  });

  final Animation<double> shown;
  final Color fill, ink, ring;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: FadeTransition(
        opacity: CurvedAnimation(parent: shown, curve: const Interval(0, 0.5)),
        child: ScaleTransition(
          scale: CurvedAnimation(
            parent: shown,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeInCubic,
          ),
          child: SizedBox.square(
            dimension: AnswerChip._checkSize,
            child: CustomPaint(
              painter: _TickPainter(fill: fill, ink: ink, ring: ring),
            ),
          ),
        ),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  const _TickPainter({
    required this.fill,
    required this.ink,
    required this.ring,
  });

  final Color fill, ink, ring;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas
      ..drawCircle(c, r, Paint()..color = ring)
      ..drawCircle(c, r - 1.5, Paint()..color = fill);
    final s = size.shortestSide;
    final tick = Path()
      ..moveTo(s * 0.30, s * 0.52)
      ..lineTo(s * 0.44, s * 0.66)
      ..lineTo(s * 0.71, s * 0.37);
    canvas.drawPath(
      tick,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.fill != fill || old.ink != ink || old.ring != ring;
}
