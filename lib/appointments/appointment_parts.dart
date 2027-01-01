import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import 'appointment.dart';
import 'appointment_sound.dart';
import 'appointments_words.dart';

/// German, with its English under it for A0–A1.
class BothLines extends StatelessWidget {
  const BothLines(
    this.text, {
    super.key,
    required this.help,
    this.quiet = false,
    this.large = false,
    this.inherit = false,
  });

  final Both text;

  /// [quiet]: small and in the second ink; [large]: a card's title; [inherit]:
  /// a button's own style.
  final bool help, quiet, large, inherit;

  @override
  Widget build(BuildContext context) {
    final style = quiet
        ? context.text.bodySmall
        : large
        ? context.text.titleMedium
        : context.text.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GermanText(
          text.de,
          style: inherit
              ? null
              : style?.copyWith(
                  color: quiet
                      ? context.colors.onSurfaceVariant
                      : context.colors.onSurface,
                ),
        ),
        if (help && !text.same) HelpLine(text.en),
      ],
    );
  }
}

/// Something small to tap, without a button's shape.
class QuietButton extends StatelessWidget {
  const QuietButton(
    this.text, {
    super.key,
    required this.help,
    required this.onPressed,
  });

  final Both text;
  final bool help;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    child: BothLines(text, help: help, inherit: true),
  );
}

/// One sentence to read, with its speaker where it is recorded (the phone's own
/// voice said it until 2026-12-28). A small tick stays on one of the learner's
/// own once it has [worked] in a rehearsal.
class SentenceCard extends StatelessWidget {
  const SentenceCard(
    this.said, {
    super.key,
    required this.help,
    this.worked = false,
  });

  final Said said;
  final bool help, worked;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: NotebookCard(
      child: Row(
        children: [
          Expanded(child: BothLines(said.text, help: help, large: true)),
          if (worked)
            Padding(
              padding: const EdgeInsets.only(left: Space.sm),
              child: Semantics(
                attributedLabel: german(AppointmentWords.worked),
                child: Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: context.tutorColors.success,
                ),
              ),
            ),
          SayIt(said),
        ],
      ),
    ),
  );
}
