import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'spoken_language.dart';

/// A page's way on: onboarding's "Weiter", the placement check's "Los
/// geht's!". A soft, filled pill in the mic orb's resting colour, flat like
/// everything on the page, with an arrow. A press gives a light tap under
/// the finger (2026-12-12).
class ContinueButton extends StatelessWidget {
  const ContinueButton({
    super.key,
    required this.onPressed,
    this.text = 'Weiter',
  });

  /// Null: it rests, and nothing can be done now.
  final VoidCallback? onPressed;

  /// What it says (German).
  final String text;

  /// The room to keep for it.
  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: switch (onPressed) {
        final on? => () {
          HapticFeedback.lightImpact();
          on();
        },
        null => null,
      },
      style: FilledButton.styleFrom(
        backgroundColor: context.colors.primaryContainer,
        foregroundColor: context.colors.onPrimaryContainer,
        elevation: 0,
      ),
      child: Semantics(
        attributedLabel: german(text),
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.sm,
          children: [
            // (Large text on a small phone: two lines.)
            Flexible(child: Text(text)),
            const Icon(Icons.arrow_forward_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}
