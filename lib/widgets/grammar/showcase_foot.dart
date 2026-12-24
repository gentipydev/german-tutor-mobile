import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'grammar_card_view.dart';

/// The foot of a rule's page (2026-12-23): "Üben" in the middle, only an
/// outline while the keys over it are still being found, filled with the
/// accent once they are. It works from the start. Beside it, small and quiet,
/// "Regel lesen".
class ShowcaseFoot extends StatelessWidget {
  const ShowcaseFoot({
    super.key,
    required this.filled,
    required this.help,
    required this.onPractise,
    required this.onRead,
  });

  /// The learner has seen all of it.
  final bool filled;

  /// English for a screen reader, too (A0-A1).
  final bool help;
  final VoidCallback onPractise, onRead;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    // (On a small phone everything stands a little closer.)
    final small = MediaQuery.sizeOf(context).height < 660;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        small ? Space.sm : Space.md - 2,
        Space.lg,
        small ? Space.sm : Space.md,
      ),
      child: _Foot(
        button: _practise(context, scheme),
        link: _read(context, scheme),
      ),
    );
  }

  Widget _practise(BuildContext context, ColorScheme scheme) =>
      TweenAnimationBuilder(
        tween: Tween<double>(end: filled ? 1 : 0),
        duration: context.motion(const Duration(milliseconds: 400)),
        curve: Curves.easeOut,
        builder: (context, full, child) => FilledButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            onPractise();
          },
          style: FilledButton.styleFrom(
            backgroundColor: scheme.primary.withValues(alpha: full),
            foregroundColor: Color.lerp(
              scheme.primary,
              SpeechBubble.fillFor(scheme),
              full,
            ),
            elevation: 0,
            side: BorderSide(
              color: scheme.primary.withValues(alpha: 0.7 + 0.3 * full),
              width: Hairline.state,
            ),
          ),
          child: child!,
        ),
        child: Semantics(
          attributedLabel: german(GrammarCardView.practise),
          excludeSemantics: true,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.sm,
            children: [
              Flexible(child: Text(GrammarCardView.practise)),
              Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
        ),
      );

  Widget _read(BuildContext context, ColorScheme scheme) => Semantics(
    container: true,
    button: true,
    attributedLabel: help
        ? german(GrammarCardView.read) + english(', ${GrammarCardView.readEn}')
        : german(GrammarCardView.read),
    onTap: onRead,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onRead,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: height),
        child: Center(
          widthFactor: 1,
          child: Text(
            GrammarCardView.read,
            textAlign: TextAlign.center,
            style: context.text.bodySmall!.copyWith(
              color: scheme.onSurfaceVariant,
              decoration: TextDecoration.underline,
              decorationColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The button in the middle of the page, the link at its right end; where
/// both don't fit beside each other (large text), one under the other.
class _Foot extends StatelessWidget {
  const _Foot({required this.button, required this.link});

  final Widget button, link;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = context.text.bodySmall!;
      double wide(String words, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: words, style: style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      // (Its arrow and the room round both.)
      final middle =
          wide(GrammarCardView.practise, context.text.labelLarge!) + 76;
      final side = wide(GrammarCardView.read, style);
      if (middle / 2 + Space.sm + side <= constraints.maxWidth / 2) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Center(heightFactor: 1, child: button),
            Positioned(right: 0, child: link),
          ],
        );
      }
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.md,
        children: [button, link],
      );
    },
  );
}
