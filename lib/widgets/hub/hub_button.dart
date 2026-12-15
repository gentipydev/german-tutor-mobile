import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../spoken_language.dart';

/// The menu's one button on the tutor page (2026-12-15): a small glass
/// circle with four dots, which stretch into a × as the menu opens
/// ([open], 0–1), since they sit on its two diagonals already.
class HubButton extends StatelessWidget {
  const HubButton({super.key, required this.open, required this.onPressed});

  /// How far the menu is open.
  final Animation<double> open;
  final VoidCallback? onPressed;

  static const openLabel = 'Menü';
  static const closeLabel = 'Schließen';

  /// The glass circle's size; its tap target is the bar's full height.
  static const size = 40.0;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return AnimatedBuilder(
      animation: open,
      builder: (context, _) {
        final shut = open.value < 0.5;
        final label = shut ? openLabel : closeLabel;
        return Semantics(
          button: true,
          attributedLabel: german(label),
          excludeSemantics: true,
          child: Tooltip(
            message: label,
            excludeFromSemantics: true,
            child: InkResponse(
              onTap: onPressed == null
                  ? null
                  : () {
                      unawaited(HapticFeedback.selectionClick());
                      onPressed!();
                    },
              radius: OrbSize.minTapTarget / 2,
              child: SizedBox.square(
                dimension: OrbSize.minTapTarget,
                child: Center(
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: glass.fill,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: glass.edge,
                        width: glass.edgeWidth,
                      ),
                    ),
                    child: CustomPaint(
                      painter: _DotsToCross(
                        open.value,
                        context.colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Four dots on the diagonals ([t] 0) stretching from the middle out into
/// a × ([t] 1).
class _DotsToCross extends CustomPainter {
  const _DotsToCross(this.t, this.color);

  final double t;
  final Color color;

  /// The dots' distance from the middle along each axis, and their size.
  static const _at = 4.0;
  static const _dot = 3.4;

  /// The ×'s half length along each axis.
  static const _arm = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final k = Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _dot + (1.6 - _dot) * k;
    for (final (sx, sy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
      final d = Offset(sx.toDouble(), sy.toDouble());
      // Each dot reaches in to the middle and out to the arm's end.
      final inner = c + d * (_at * (1 - k));
      final outer = c + d * (_at + (_arm - _at) * k);
      if ((outer - inner).distance < 0.01) {
        canvas.drawCircle(inner, paint.strokeWidth / 2, paint);
      } else {
        canvas.drawLine(inner, outer, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsToCross old) => old.t != t || old.color != color;
}
