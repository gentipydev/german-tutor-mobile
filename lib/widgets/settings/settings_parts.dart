import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';

/// One part of the settings ("Sprechen", "Ziele"): a heading screen readers
/// hear as one, its English help for A0–A1, and its settings.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.children,
    this.help,
  });

  final String title;

  /// [title] in English, for A0–A1; null: none.
  final String? help;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: GermanText(title, style: context.text.titleMedium),
        ),
        if (help case final help?) HelpLine(help),
        ...children,
      ],
    ),
  );
}

/// One setting: its name, its English help for A0–A1, and its choices as
/// chips that wrap onto more lines when the learner's text is large.
class SettingGroup extends StatelessWidget {
  const SettingGroup({
    super.key,
    required this.label,
    required this.chips,
    this.help,
  });

  /// Its name, in German; null: the section's heading names it.
  final String? label;
  final String? help;
  final List<Widget> chips;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label case final label?)
            GermanText(
              label,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          if (help case final help?) HelpLine(help),
          const SizedBox(height: Space.xs),
          // The chips' own margin lines them up with the words above.
          Transform.translate(
            offset: const Offset(-AnswerChip.margin, 0),
            child: Wrap(children: chips),
          ),
        ],
      ),
    ),
  );
}

/// The quiet line that opens the settings: changes apply from the next
/// conversation.
class SettingsNote extends StatelessWidget {
  const SettingsNote({super.key, required this.help});

  final bool help;

  static const text = 'Änderungen gelten ab dem nächsten Gespräch.';
  static const textEn = 'Changes apply from the next conversation.';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GermanText(
        text,
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (help) const HelpLine(textEn),
    ],
  );
}

/// A change that couldn't be saved, and went back: a quiet line at the top
/// of the band for a while ([unsaved]), wherever the list is scrolled. It
/// opens and closes in the band's own room, so the tutor never moves. Never
/// red: the page's quiet ink. Screen readers hear it come.
class SettingsUnsavedLine extends StatelessWidget {
  const SettingsUnsavedLine({
    super.key,
    required this.unsaved,
    required this.help,
  });

  final bool unsaved;
  final bool help;

  static const text =
      'Das ließ sich gerade nicht speichern. Es bleibt, wie '
      'es war.';
  static const textEn = "That couldn't be saved just now. It stays as it was.";

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(AppMotion.standard),
    switchInCurve: AppMotion.curveEnter,
    switchOutCurve: AppMotion.curve,
    transitionBuilder: (child, animation) => SizeTransition(
      sizeFactor: animation,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: unsaved
        ? Semantics(
            key: const ValueKey('unsaved'),
            liveRegion: true,
            container: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GermanText(
                    text,
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                  if (help) const HelpLine(textEn),
                ],
              ),
            ),
          )
        : const SizedBox(key: ValueKey('saved'), width: double.infinity),
  );
}

/// The settings couldn't be read: a line where they would be, and a way to
/// try again. Not a toast, not red.
class SettingsReadError extends StatelessWidget {
  const SettingsReadError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  static const text = 'Die Einstellungen lassen sich gerade nicht laden.';
  static const textEn = "The settings can't be loaded right now.";

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.md),
    child: Column(
      children: [
        GermanText(
          text,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        // Before the read, the level (and so the help) isn't known: the
        // English goes with it.
        const HelpLine(textEn, textAlign: TextAlign.center),
        const SizedBox(height: Space.xs),
        TextButton(
          onPressed: onRetry,
          child: Semantics(
            attributedLabel: german(NotebookErrorLine.retry),
            excludeSemantics: true,
            child: const Text(NotebookErrorLine.retry),
          ),
        ),
      ],
    ),
  );
}

/// A control that steps back while the page is busy (signing out): it
/// fades down and stops taking taps, and screen readers skip it.
class Dimmed extends StatelessWidget {
  const Dimmed({super.key, required this.dim, required this.child});

  final bool dim;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: dim ? 0.38 : 1,
    duration: context.motion(AppMotion.standard),
    curve: AppMotion.curve,
    child: IgnorePointer(
      ignoring: dim,
      child: ExcludeSemantics(excluding: dim, child: child),
    ),
  );
}
