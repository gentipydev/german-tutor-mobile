import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart' show RuleReason;
import '../notebook/notebook_parts.dart';

/// Why it is so, in a few words ("mit + Dativ"): in the accent's colour, as
/// the sign over it, and for A0–A1 the same in English under it. On a rule's
/// stage small, beside its big sentence; [large] under an answered exercise.
class RuleWords extends StatelessWidget {
  const RuleWords({
    super.key,
    required this.de,
    required this.en,
    required this.help,
    this.large = false,
  });

  final String de, en;
  final bool help, large;

  static TextStyle? styleOf(TextTheme text, {required bool large}) =>
      large ? text.labelLarge : text.labelMedium;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      GermanText(
        de,
        textAlign: TextAlign.center,
        style: styleOf(
          context.text,
          large: large,
        )?.copyWith(color: context.colors.primary, height: 1.4),
      ),
      // (Not twice the same: "sein: ihr seid" is both.)
      if (help && en.isNotEmpty && en != de)
        HelpLine(en, textAlign: TextAlign.center),
    ],
  );
}

/// What stands under an answered exercise: after a wrong answer why it is
/// wrong ([why], in the plain ink), then why the right one is right ([show]).
class AnswerReason extends StatelessWidget {
  const AnswerReason({
    super.key,
    required this.help,
    required this.show,
    this.why,
  });

  final RuleShow? show;
  final RuleReason? why;
  final bool help;

  /// Whether there is anything to say.
  static bool says(RuleShow? show, RuleReason? why) =>
      why != null || (show != null && show.de.isNotEmpty);

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (why case final why?) ...[
        GermanText(
          why.de,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurface,
            height: 1.4,
          ),
        ),
        if (help) HelpLine(why.en, textAlign: TextAlign.center),
        if (show != null) const SizedBox(height: Space.sm),
      ],
      if (show case final show? when show.de.isNotEmpty)
        RuleWords(de: show.de, en: show.en, help: help, large: true),
    ],
  );
}
