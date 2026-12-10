import 'package:flutter/material.dart';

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
/// (no check mark appears, the weight stays), so picking one never moves the
/// others. The changes ease in over [_change], and a press dips it a little;
/// with reduce motion both are instant.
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

class _AnswerChipState extends State<AnswerChip> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AnswerChip.colorsFor(
      selected: widget.selected,
      scheme: context.colors,
    );
    final style = context.text.bodySmall!.copyWith(color: colors.ink);
    // Quieter than the German, and in the accent once picked.
    final hintStyle = context.text.bodySmall!.copyWith(
      fontSize: 12,
      height: 1.25,
      color: widget.selected ? colors.ink : context.colors.onSurfaceVariant,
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
          ? german(widget.label)
          : german(widget.label) + english(', $hint'),
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _press(true) : null,
        onTapUp: enabled ? (_) => _press(false) : null,
        onTapCancel: enabled ? () => _press(false) : null,
        onTap: widget.onPressed,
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
              padding: EdgeInsets.symmetric(
                horizontal: AnswerChip._padding,
                vertical: hint == null ? 0 : AnswerChip._hintPadding,
              ),
              decoration: ShapeDecoration(
                color: colors.fill,
                shape: const StadiumBorder(),
              ),
              // The edge goes on top: as the decoration it would pad the
              // pill by its width, and a firmer edge would grow the chip.
              foregroundDecoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: BorderSide(color: colors.edge, width: colors.edgeWidth),
                ),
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
                              child: Text(hint, textAlign: TextAlign.center),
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
      ),
    );
  }
}
