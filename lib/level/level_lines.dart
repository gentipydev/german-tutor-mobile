import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/notebook_parts.dart';
import 'level_words.dart';

/// Lines of German, each with its English under it at every level: what
/// another one changes, in the settings and on the card that suggests one.
class LevelLines extends StatelessWidget {
  const LevelLines(this.lines, {super.key, this.style});

  final List<Both> lines;

  /// The German's; null: a card's body text.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, line) in lines.indexed) ...[
        if (i > 0) const SizedBox(height: Space.sm),
        GermanText(
          line.de,
          style:
              style ??
              context.text.bodyMedium?.copyWith(
                color: context.colors.onSurface,
              ),
        ),
        HelpLine(line.en),
      ],
    ],
  );
}
