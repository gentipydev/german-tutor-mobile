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
    this.icon,
  });

  final Both text;
  final bool help;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20),
          const SizedBox(width: Space.xs),
        ],
        Flexible(child: BothLines(text, help: help, inherit: true)),
      ],
    ),
  );
}

/// Something to tick, over the whole width of a card; with [onRemove] it can be
/// taken away.
class TickRow extends StatelessWidget {
  const TickRow(
    this.text, {
    super.key,
    required this.help,
    required this.ticked,
    required this.onTap,
    this.onRemove,
  });

  final Both text;
  final bool help, ticked;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: MergeSemantics(
          child: Semantics(
            // (Without this iOS calls it dimmed.)
            enabled: true,
            checked: ticked,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        ticked
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: ticked
                            ? context.tutorColors.success
                            : context.colors.outline,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(child: BothLines(text, help: help)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      if (onRemove != null)
        IconButton(
          tooltip: AppointmentWords.remove(text.de),
          onPressed: onRemove,
          icon: Icon(
            Icons.close_rounded,
            size: 18,
            color: context.colors.onSurfaceVariant,
          ),
        ),
    ],
  );
}

/// Where all of [facts] were read, and the earliest day of it.
Both whereFrom(List<CheckedFact> facts) => AppointmentWords.checked(
  facts.map((f) => f.read).reduce((a, b) => a.isBefore(b) ? a : b),
  {for (final fact in facts) fact.source}.join(', '),
);

/// How the page's text fields look.
InputDecoration fieldLook(BuildContext context, {required String hint}) {
  final color = context.colors.primary;
  OutlineInputBorder edge(double alpha) => OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radii.md),
    borderSide: BorderSide(
      color: color.withValues(alpha: alpha),
      width: Hairline.state,
    ),
  );
  return InputDecoration(
    filled: true,
    fillColor: color.withValues(alpha: 0.06),
    hintText: hint,
    hintMaxLines: 2,
    hintStyle: context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    ),
    border: edge(0.3),
    enabledBorder: edge(0.3),
    focusedBorder: edge(1),
  );
}

/// A field with a longest length that says nothing of it.
Widget? noCounter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) => null;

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
      onTap: SayIt.onTap(said),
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
