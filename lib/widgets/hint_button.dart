import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'spoken_language.dart';

/// One of a page's or a card's choices: German, with its English under it
/// ([hint]) for a learner who may need it. The first is a soft filled pill in
/// the orb's resting colour ([primary], as onboarding's "Weiter"), the other
/// a quiet text button.
class HintButton extends StatelessWidget {
  const HintButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.hint,
    this.primary = false,
    this.icon,
    this.inset = Space.lg,
  });

  final String text;
  final String? hint;
  final bool primary;
  final IconData? icon;

  /// The room beside the words: less, where two long ones share a row.
  final double inset;
  final VoidCallback onPressed;

  static const minHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final label = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.sm,
          children: [
            if (icon case final icon?) Icon(icon, size: 20),
            // Large text wraps rather than overflow a narrow phone.
            Flexible(child: Text(text, textAlign: TextAlign.center)),
          ],
        ),
        if (hint case final hint?)
          Text(
            hint,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: primary
                  ? context.colors.onPrimaryContainer.withValues(alpha: 0.75)
                  : context.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
    final semantic = Semantics(
      attributedLabel: german(text),
      attributedHint: hint == null ? null : english(hint!),
      excludeSemantics: true,
      child: label,
    );
    final padding = EdgeInsets.symmetric(horizontal: inset, vertical: Space.sm);
    if (primary) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: context.colors.primaryContainer,
          foregroundColor: context.colors.onPrimaryContainer,
          elevation: 0,
          minimumSize: const Size(0, minHeight),
          padding: padding,
        ),
        child: semantic,
      );
    }
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.colors.onSurfaceVariant,
        minimumSize: const Size(0, minHeight),
        padding: padding,
      ),
      child: semantic,
    );
  }
}
