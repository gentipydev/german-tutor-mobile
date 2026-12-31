import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../learner/learner_profile.dart';
import '../../level/level_change.dart';
import '../../level/level_lines.dart';
import '../../level/level_words.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../hint_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';

/// One part of the settings ("Sprechen", "Ziele"): a heading screen readers
/// hear as one, its English help for A0–A1, and its settings (a
/// [SettingsCard]).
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
    padding: const EdgeInsets.only(top: Space.lg),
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

/// A part's settings on the app's glass, as the menu's and the notebook's
/// cards are: a translucent fill, a hairline edge, no shadow. Its rows are
/// parted by hairlines that start where their words do.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  /// Its rows ([SettingRow]s).
  final List<Widget> children;

  static const radius = Radii.md;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(radius),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(color: glass.fill, shape: shape),
        // The edge on top: as the decoration it would pad the card by its
        // width.
        foregroundDecoration: ShapeDecoration(
          shape: shape.copyWith(
            side: BorderSide(color: glass.edge, width: glass.edgeWidth),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, row) in children.indexed) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: SettingRow.inset,
                  ),
                  child: SizedBox(
                    height: Hairline.shape,
                    child: ColoredBox(color: glass.edge),
                  ),
                ),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

/// One setting, as a row of its card: its name, under it what it's set to
/// now (in the accent, as a picked chip's words), each with its English for
/// A0–A1, and a chevron.
///
/// A tap on it opens its [choices] in its place ([open]): the value steps
/// out, the chevron turns, and the choices come in under the name; they
/// leave the same way. The page keeps one open at a time, and closes it
/// after a pick.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    required this.value,
    required this.open,
    required this.onToggle,
    required this.choices,
    this.help,
    this.valueHelp,
    this.valueLocale,
    this.valueLines,
  });

  /// Its name, in German.
  final String label;

  /// [label] in English, for A0–A1; null: none.
  final String? help;

  /// What it's set to now, in German (or in [valueLocale]). Empty: not known
  /// yet, and only its name shows.
  final String value;

  /// [value] in English, for A0–A1; null: none.
  final String? valueHelp;

  /// The language [value] is in when it isn't German (a language named in
  /// itself: "Español"), for screen readers.
  final Locale? valueLocale;

  /// At most this many lines of [value] and of [valueHelp] (a list of
  /// topics); null: all of it.
  final int? valueLines;

  /// Its [choices] show, under the name, in the value's place.
  final bool open;

  /// A tap on it: open or close. Null: it takes no taps.
  final VoidCallback? onToggle;

  /// What it can be set to: [SettingOption]s, or [SettingChips].
  final Widget choices;

  /// Where its words start, from the card's edge.
  static const inset = Space.md;

  /// How long its choices take to come in and to leave.
  static const openTime = AppMotion.enter;

  /// Its head's least height: a full tap target.
  static const minHeight = 52.0;

  static const _padV = Space.sm + 2;

  /// What screen readers say: "Sprechtempo: Automatisch · langsam" (only
  /// the name while it's open, as its choices follow), in German, the
  /// English after it for A0–A1.
  AttributedString _spoken() {
    final name = german(label);
    final nameEn = help;
    if (open || value.isEmpty) {
      return nameEn == null ? name : name + english(', $nameEn');
    }
    final now = switch (valueLocale) {
      final locale? => spoken(value, locale),
      null => german(value),
    };
    final said = name + german(': ') + now;
    return switch ((nameEn, valueHelp)) {
      (final n?, final v?) => said + english(', $n: $v'),
      (final n?, null) => said + english(', $n'),
      (null, final v?) => said + english(', $v'),
      (null, null) => said,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final help = this.help;
    final valueHelp = this.valueHelp;
    final head = Semantics(
      container: true,
      button: true,
      expanded: open,
      enabled: onToggle != null,
      onTap: onToggle,
      attributedLabel: _spoken(),
      excludeSemantics: true,
      child: _Pressable(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            inset,
            _padV,
            Space.sm + 4,
            _padV,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minHeight - 2 * _padV),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: context.text.bodyMedium?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      if (help != null) HelpLine(help),
                      _Reveal(
                        shown: !open && value.isNotEmpty,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                value,
                                maxLines: valueLines,
                                overflow: valueLines == null
                                    ? null
                                    : TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                              if (valueHelp != null)
                                HelpLine(valueHelp, maxLines: valueLines),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: context.motion(openTime),
                  curve: AppMotion.settle,
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 22,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          head,
          _Reveal(
            shown: open,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: choices,
            ),
          ),
        ],
      ),
    );
  }
}

/// A row of the settings that leads to a page of its own: its name, with its
/// English for A0–A1, and a chevron that points there.
class SettingLink extends StatelessWidget {
  const SettingLink({
    super.key,
    required this.label,
    required this.onTap,
    this.help,
  });

  /// Its name, in German.
  final String label;

  /// [label] in English, for A0–A1; null: none.
  final String? help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    onTap: onTap,
    attributedLabel: switch (help) {
      final help? => german(label) + english(', $help'),
      null => german(label),
    },
    excludeSemantics: true,
    child: _Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          SettingRow.inset,
          SettingRow._padV,
          Space.sm + 4,
          SettingRow._padV,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: SettingRow.minHeight - 2 * SettingRow._padV,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurface,
                      ),
                    ),
                    if (help case final help?) HelpLine(help),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: context.colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One of a setting's choices, in its open row, on a line of its own: its
/// words (German, or a language's name in itself, read in its own voice)
/// with their English under them for A0–A1. The one picked has a check
/// mark and the accent's ink, as a picked chip's words; no fill and no
/// outline of its own.
class SettingOption extends StatelessWidget {
  const SettingOption({
    super.key,
    required this.text,
    required this.selected,
    required this.onPressed,
    this.hint,
    this.locale,
  });

  /// What it says, in German (or in [locale]).
  final String text;

  /// The same in English, under it; null: none.
  final String? hint;

  /// The language [text] is in, for screen readers, when it isn't German.
  final Locale? locale;

  final bool selected;
  final VoidCallback? onPressed;

  /// Where its words start: a step in from the row's name, so the choices
  /// read as the name's.
  static const indent = SettingRow.inset + Space.sm + 4;

  /// Its least height: a full tap target.
  static const minHeight = 44.0;

  static const _padV = Space.sm + 2;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hint = this.hint;
    final said = switch (locale) {
      final locale? => spoken(text, locale),
      null => german(text),
    };
    final change = context.motion(AppMotion.quick);
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: onPressed,
      attributedLabel: hint == null ? said : said + english(', $hint'),
      excludeSemantics: true,
      child: _Pressable(
        onTap: onPressed,
        haptic: true,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            indent,
            _padV,
            Space.sm + 4,
            _padV,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minHeight - 2 * _padV),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: change,
                        curve: AppMotion.curve,
                        style: context.text.bodyMedium!.copyWith(
                          color: selected ? colors.primary : colors.onSurface,
                        ),
                        child: Text(text),
                      ),
                      if (hint != null)
                        AnimatedDefaultTextStyle(
                          duration: change,
                          curve: AppMotion.curve,
                          style: context.text.bodySmall!.copyWith(
                            color: selected
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          child: Text(hint),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: change,
                  curve: AppMotion.curve,
                  child: Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The interests in their open row: several can be picked, so they stay
/// chips, wrapping onto more lines, lined up with the choices' words (their
/// own margin taken off).
class SettingChips extends StatelessWidget {
  const SettingChips({super.key, required this.chips});

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(
      SettingOption.indent - AnswerChip.margin,
      0,
      Space.sm,
      0,
    ),
    child: Wrap(children: chips),
  );
}

/// What a finger presses in a card: a faint tint of the accent while it's
/// down, then [onTap] (with a light tick, for a pick).
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.onTap,
    required this.child,
    this.haptic = false,
  });

  final VoidCallback? onTap;
  final bool haptic;
  final Widget child;

  static Color tintOf(ColorScheme scheme) => scheme.primary.withValues(
    alpha: scheme.brightness == Brightness.dark ? 0.12 : 0.07,
  );

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    final tint = _Pressable.tintOf(context.colors);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: onTap == null ? null : (_) => _press(true),
      onTapUp: onTap == null ? null : (_) => _press(false),
      onTapCancel: onTap == null ? null : () => _press(false),
      onTap: onTap == null
          ? null
          : () {
              if (widget.haptic) {
                unawaited(HapticFeedback.selectionClick());
              }
              onTap();
            },
      child: AnimatedContainer(
        duration: context.motion(AppMotion.quick),
        curve: AppMotion.curve,
        color: _down ? tint : tint.withValues(alpha: 0),
        child: widget.child,
      ),
    );
  }
}

/// [child] while [shown]: it comes in growing down from its top as it fades
/// in, on the page's one way to move, and leaves shrinking back up as it
/// fades. What's leaving takes no taps, and screen readers skip it.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(SettingRow.openTime),
    switchInCurve: AppMotion.settle,
    // Leaving runs backwards: flipped, it starts quick and lands softly too.
    switchOutCurve: AppMotion.settle.flipped,
    layoutBuilder: (current, previous) => Stack(
      alignment: AlignmentDirectional.topStart,
      children: [...previous, ?current],
    ),
    transitionBuilder: (child, animation) => SizeTransition(
      sizeFactor: animation,
      alignment: AlignmentDirectional.topStart,
      child: FadeTransition(
        opacity: animation,
        child: _Leaving(animation: animation, child: child),
      ),
    ),
    child: shown
        ? KeyedSubtree(key: const ValueKey(true), child: child)
        : const SizedBox(key: ValueKey(false), width: double.infinity),
  );
}

/// [child], untouchable and unheard while [animation] runs it out.
class _Leaving extends AnimatedWidget {
  const _Leaving({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final status = (listenable as Animation<double>).status;
    final leaving =
        status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed;
    return IgnorePointer(
      ignoring: leaving,
      child: ExcludeSemantics(excluding: leaving, child: child),
    );
  }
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

/// A level in its open row. Once it is touched, what it would change for
/// this learner stands under it, with the two ways on ([change]; null: it
/// isn't asked about): only the first button changes anything. The two stay
/// on one soft tint, as if still pressed, and screen readers hear the
/// question come.
class LevelOption extends StatelessWidget {
  const LevelOption({
    super.key,
    required this.level,
    required this.hint,
    required this.selected,
    required this.onTouch,
    required this.change,
    required this.tutor,
    required this.onSwitch,
    required this.onStay,
  });

  final CefrLevel level;

  /// What the level means, in English, for A0–A1; null: none.
  final String? hint;
  final bool selected;

  /// A tap on the level, and the yes to it, with where all of this stands.
  final ValueChanged<BuildContext> onTouch, onSwitch;
  final LevelChange? change;

  /// The name of the learner's tutor.
  final String tutor;
  final VoidCallback onStay;

  @override
  Widget build(BuildContext context) {
    final change = this.change;
    final tint = _Pressable.tintOf(context.colors);
    return AnimatedContainer(
      duration: context.motion(AppMotion.standard),
      curve: AppMotion.curve,
      color: change == null ? tint.withValues(alpha: 0) : tint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingOption(
            text: level.label,
            hint: hint,
            selected: selected,
            onPressed: () => onTouch(context),
          ),
          _Reveal(
            shown: change != null,
            child: change == null
                ? const SizedBox.shrink()
                : _question(context, change),
          ),
        ],
      ),
    );
  }

  Widget _question(BuildContext context, LevelChange change) {
    final colors = context.colors;
    final title = LevelWords.title(change);
    const inset = SettingOption.indent;
    Widget button(Both words, Color color, VoidCallback onPressed) =>
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: color,
            minimumSize: const Size(0, HintButton.minHeight),
            padding: const EdgeInsets.symmetric(
              horizontal: inset,
              vertical: Space.sm,
            ),
          ),
          child: _TwoLines(words.de, words.en),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              inset,
              Space.xs,
              Space.md,
              Space.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(title.de, style: context.text.titleMedium),
                HelpLine(title.en),
                const SizedBox(height: Space.sm),
                LevelLines(LevelWords.lines(change, tutor)),
              ],
            ),
          ),
        ),
        Wrap(
          children: [
            button(
              LevelWords.switchTo(change.to),
              colors.primary,
              () => onSwitch(context),
            ),
            button(
              LevelWords.stayAt(change.from),
              colors.onSurfaceVariant,
              onStay,
            ),
          ],
        ),
      ],
    );
  }
}

/// "Konto löschen", the last thing on the page. A tap opens, under it, what
/// that means and the two ways on ([open], as a [SettingRow]'s choices come
/// in); only "Endgültig löschen" does it. Nothing red: the accent is on the
/// way back. While it's under way it says so in that button's place, and if
/// it didn't work, a quiet line says that.
///
/// The question's English shows at every level, not only for A0–A1 ([help]):
/// it is the one thing in the app that can't be undone.
class DeleteAccount extends StatelessWidget {
  const DeleteAccount({
    super.key,
    required this.open,
    required this.busy,
    required this.failed,
    required this.help,
    required this.onToggle,
    required this.onDelete,
  });

  final bool open, busy, failed, help;
  final VoidCallback onToggle, onDelete;

  static const label = 'Konto löschen';
  static const labelEn = 'Delete account';
  static const goes =
      'Dein Konto, deine Gespräche, dein Notizbuch und dein Fortschritt '
      'werden gelöscht. Das lässt sich nicht rückgängig machen.';
  static const goesEn =
      'Your account, your conversations, your notebook and your progress '
      "will be deleted. This can't be undone.";
  static const delete = 'Endgültig löschen';
  static const deleteEn = 'Delete for good';
  static const keep = 'Abbrechen';
  static const keepEn = 'Cancel';
  static const deleting = 'Wird gelöscht …';
  static const deletingEn = 'Deleting …';
  static const failedText =
      'Das hat nicht geklappt. Bitte versuche es noch einmal.';
  static const failedTextEn = "That didn't work. Please try again.";
  static const done = 'Dein Konto ist gelöscht.';
  static const doneEn = 'Your account has been deleted.';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          expanded: open,
          child: TextButton.icon(
            onPressed: busy ? () {} : onToggle,
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurfaceVariant,
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            label: _TwoLines(label, help ? labelEn : null),
          ),
        ),
        _Reveal(
          shown: open,
          child: SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, Space.md, 0, Space.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: SettingRow.inset,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GermanText(
                            goes,
                            style: context.text.bodyMedium?.copyWith(
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: Space.xs),
                          const HelpLine(goesEn),
                          _Reveal(
                            shown: failed,
                            child: Semantics(
                              liveRegion: true,
                              child: Padding(
                                padding: const EdgeInsets.only(top: Space.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    GermanText(
                                      failedText,
                                      style: context.text.bodyMedium?.copyWith(
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const HelpLine(failedTextEn),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Wrap(
                      children: [
                        // First, so it stays where it is when the other
                        // button's words change.
                        Dimmed(
                          dim: busy,
                          child: TextButton(
                            onPressed: onToggle,
                            style: TextButton.styleFrom(
                              foregroundColor: colors.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: SettingRow.inset,
                                vertical: Space.sm,
                              ),
                            ),
                            child: const _TwoLines(keep, keepEn),
                          ),
                        ),
                        TextButton(
                          onPressed: busy ? () {} : onDelete,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.onSurface,
                            padding: const EdgeInsets.symmetric(
                              horizontal: SettingRow.inset,
                              vertical: Space.sm,
                            ),
                          ),
                          child: Semantics(
                            liveRegion: busy,
                            child: AnimatedSwitcher(
                              duration: context.motion(AppMotion.standard),
                              child: busy
                                  ? const _TwoLines(
                                      deleting,
                                      deletingEn,
                                      key: ValueKey('deleting'),
                                    )
                                  : const _TwoLines(
                                      delete,
                                      deleteEn,
                                      key: ValueKey('delete'),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A button's words, and under them their English, if any.
class _TwoLines extends StatelessWidget {
  const _TwoLines(this.text, this.english, {super.key});

  final String text;
  final String? english;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      GermanText(text),
      if (english case final english?) HelpLine(english),
    ],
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
