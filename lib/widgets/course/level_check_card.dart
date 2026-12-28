import 'package:flutter/material.dart';

import '../../course/level_check.dart';
import '../../learner/learner_profile.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../screens/level_check_screen.dart';
import '../notebook/notebook_parts.dart';

/// The Stufen-Check on the Themen page, under the units of the level's core
/// once it is open: what it is, or (passed) the next level waiting. (It asks
/// "Bereit?", not "Alles fertig?": more topics may follow under it.)
class LevelCheckCard extends StatelessWidget {
  const LevelCheckCard({
    super.key,
    required this.level,
    required this.passed,
    required this.help,
    required this.onTap,
  });

  final CefrLevel level;
  final bool passed, help;
  final VoidCallback onTap;

  static const line = 'Bereit? Ein kurzer Check, dann geht es weiter.';
  static const lineEn = 'Ready? A short check, then on you go.';
  static const passedLine = 'Die nächste Stufe wartet auf dich.';
  static const passedLineEn = 'The next level is waiting for you.';

  @override
  Widget build(BuildContext context) {
    final next = LevelCheck.after(level);
    return NotebookCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(
                  passed && next != null
                      ? LevelCheckScreen.next(next)
                      : '${LevelCheckScreen.heading} ${level.code}',
                  style: context.text.titleMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                GermanText(
                  passed ? passedLine : line,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                if (help) HelpLine(passed ? passedLineEn : lineEn),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          ExcludeSemantics(
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 20,
              color: context.colors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
