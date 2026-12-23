import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../notebook/notebook_parts.dart';

/// Why it is so, in a few words ("mit + Dativ"): in the accent's colour, as
/// the sign over it, and for A0–A1 the same in English under it. On a rule's
/// stage small, beside its big sentence; [large] under words that are sorted.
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
