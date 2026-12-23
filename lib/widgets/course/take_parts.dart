import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';

// What the pages share where the learner says a sentence under the tutor and
// hears it beside the model: Probe (`ProbeScreen`), and "Noch einmal sagen"
// after a call (`SayAgainScreen`).

/// The air on such a page.
abstract final class TakeAir {
  /// Between the card and the orb, the orb and its line, the line and
  /// "Passt": more air than before; where large text needs the room (as the
  /// words' grid goes to one column), a little less, so the card stays in
  /// view.
  static ({double cardToOrb, double orbToLine, double lineToFits}) of(
    TextScaler scaler,
  ) => scaler.scale(16) > 16 * 1.3
      ? (cardToOrb: Space.md, orbToLine: Space.sm, lineToFits: Space.sm)
      : (cardToOrb: Space.lg, orbToLine: Space.sm, lineToFits: Space.md);
}

/// Under the orb: its one quiet line, then, once a take is in, "Passt"
/// alone, the one main button. The same room on every step (more only for
/// the note without a microphone).
class TakeFoot extends StatelessWidget {
  const TakeFoot({
    super.key,
    required this.line,
    required this.help,
    required this.room,
    required this.button,
    required this.onButton,
  });

  /// The quiet line and its English.
  final (String, String) line;
  final bool help;

  /// What [roomFor] gave.
  final double room;

  /// The main button's text; null: none now, its room is kept.
  final String? button;
  final VoidCallback onButton;

  /// The room under the orb, the same on every step of a line, so its card,
  /// the orb and "Passt" keep their places: the tallest of the quiet [lines]
  /// at this [width] and text size (with their English for A0–A1), then
  /// "Passt".
  static double roomFor(
    BuildContext context,
    double width, {
    required List<(String, String)> lines,
    required bool help,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    double height(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final h = painter.height;
      painter.dispose();
      return h;
    }

    var line = 0.0;
    for (final (de, en) in lines) {
      line = math.max(
        line,
        height(de, context.text.bodyMedium) +
            (help ? height(en, context.text.bodySmall) : 0),
      );
    }
    return line.ceilToDouble() +
        TakeAir.of(scaler).lineToFits +
        ContinueButton.height;
  }

  @override
  Widget build(BuildContext context) {
    final (de, en) = line;
    final air = TakeAir.of(MediaQuery.textScalerOf(context));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: room - air.lineToFits - ContinueButton.height,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GermanText(
                de,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (help) HelpLine(en, textAlign: TextAlign.center),
            ],
          ),
        ),
        SizedBox(height: air.lineToFits),
        SizedBox(
          height: ContinueButton.height,
          child: switch (button) {
            final text? => ContinueButton(text: text, onPressed: onButton),
            null => null,
          },
        ),
      ],
    );
  }
}

/// The chip that says who the tutor plays, and the way out.
class TakeTopRow extends StatelessWidget {
  const TakeTopRow({super.key, required this.chip, required this.onClose});

  final String chip;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.sm + 4,
                  vertical: Space.xs + 2,
                ),
                decoration: ShapeDecoration(
                  color: glass.fill,
                  shape: StadiumBorder(
                    side: BorderSide(color: glass.edge, width: glass.edgeWidth),
                  ),
                ),
                child: GermanText(
                  chip,
                  maxLines: 1,
                  style: context.text.labelLarge,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Schließen',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

/// A small round button on the learner's card (their take, the model): a
/// round piece of the cards' glass with a hairline, as the listening steps'
/// speaker, a finger's size to tap.
class TakeButton extends StatelessWidget {
  const TakeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  static const side = 40.0;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final on = onPressed != null;
    return Semantics(
      button: true,
      enabled: on,
      attributedLabel: german(label),
      onTap: onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onPressed!();
              },
        child: SizedBox.square(
          dimension: OrbSize.minTapTarget,
          child: Center(
            child: AnimatedOpacity(
              opacity: on ? 1 : 0.4,
              duration: context.motion(AppMotion.quick),
              child: Container(
                width: side,
                height: side,
                decoration: ShapeDecoration(
                  color: glass.fill,
                  shape: CircleBorder(
                    side: BorderSide(color: glass.edge, width: glass.edgeWidth),
                  ),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Comes in from a little below with the one settling curve (at once with
/// reduce motion): each new line of the scene.
class ComesIn extends StatelessWidget {
  const ComesIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.enter,
      curve: AppMotion.settle,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// A ring of light that leaves the orb once, when the learner says their
/// take fits ("Passt") (never with reduce motion: nothing then).
class RingOfLight extends StatelessWidget {
  const RingOfLight({super.key, required this.light, required this.child});

  final Animation<double> light;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    final color = context.tutorColors.success;
    return AnimatedBuilder(
      animation: light,
      child: child,
      builder: (context, child) {
        final t = light.value;
        final on = light.isAnimating && t < 1;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (on)
              IgnorePointer(
                child: Container(
                  width: OrbSize.diameter * (1 + 0.6 * t),
                  height: OrbSize.diameter * (1 + 0.6 * t),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.6 * (1 - t)),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            child!,
          ],
        );
      },
    );
  }
}
