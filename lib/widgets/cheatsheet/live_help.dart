import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../cheatsheet/cheat_sheet_items.dart';
import '../../cheatsheet/help_words.dart';
import '../../live/call_help.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../hint_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'cheat_sheet_drawings.dart';

/// Help for this moment, at the top of the open sheet: two or three keywords
/// first, whole answers on the next tap, and a tap on one of them has the
/// tutor say it slowly. Below: slower, and an explanation in the learner's
/// language; both are his to do, so the sheet makes way ([onDone]).
///
/// What a line means stands under it at once: whoever is stuck has no time to
/// turn a tile.
class LiveHelp extends StatelessWidget {
  const LiveHelp({
    super.key,
    required this.help,
    required this.tutor,
    required this.onDone,
    this.english = false,
  });

  final CallHelp help;

  /// The tutor's name.
  final String tutor;

  /// The app's own words with their English under them (A0–A1).
  final bool english;

  final VoidCallback onDone;

  String? _en(Said said) => english ? said.en : null;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: help,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (help.question.isNotEmpty) _Question(help.question, tutor: tutor),
        AnimatedSize(
          duration: context.motion(AppMotion.standard),
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            key: ValueKey(help.stage),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: _now(context),
          ),
        ),
        const SizedBox(height: Space.xs),
        Wrap(
          children: [
            AnswerChip(
              text: HelpWords.slower.de,
              hint: _en(HelpWords.slower),
              selected: help.slower,
              onPressed: () {
                help.setSlower(!help.slower);
                onDone();
              },
            ),
            AnswerChip(
              text: HelpWords.explain.de,
              hint: _en(HelpWords.explain),
              selected: false,
              onPressed: () {
                help.explain();
                onDone();
              },
            ),
          ],
        ),
      ],
    ),
  );

  List<Widget> _now(BuildContext context) => switch (help.stage) {
    HelpStage.none => [_button(HelpWords.ask, help.ask)],
    HelpStage.coming => [
      Semantics(
        liveRegion: true,
        child: SizedBox(
          height: HintButton.minHeight,
          child: Center(
            child: GermanText(
              HelpWords.coming.de,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    ],
    HelpStage.keywords => [
      _Heading(HelpWords.keywords, english: english),
      NotebookCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: Space.sm,
          children: [for (final line in help.keywords) _Line(line)],
        ),
      ),
      if (help.answers.isNotEmpty) ...[
        const SizedBox(height: Space.sm),
        _button(HelpWords.more, help.more),
      ],
    ],
    HelpStage.answers => [
      _Heading(HelpWords.answers, english: english),
      for (final (n, line) in help.answers.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: _Answer(
            line,
            said: help.said == n,
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              help.say(n);
            },
          ),
        ),
      GermanText(
        HelpWords.sayOne(tutor).de,
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (english) HelpLine(HelpWords.sayOne(tutor).en!),
    ],
  };

  Widget _button(Said said, VoidCallback onPressed) => HintButton(
    text: said.de,
    hint: _en(said),
    primary: true,
    onPressed: onPressed,
  );
}

/// What the tutor has asked: the sheet lies over it on the page.
class _Question extends StatelessWidget {
  const _Question(this.text, {required this.tutor});

  final String text;
  final String tutor;

  @override
  Widget build(BuildContext context) {
    // (Quotation marks within others are single ones.)
    final inner = text.replaceAll('„', '‚').replaceAll(RegExp('[“”]'), '‘');
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm + 2),
      child: Semantics(
        attributedLabel: german('$tutor: $text'),
        excludeSemantics: true,
        child: GermanText(
          '„$inner“',
          maxLines: 2,
          style: context.text.bodyLarge?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.said, {required this.english});

  final Said said;
  final bool english;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: Space.sm - 2),
      child: Row(
        spacing: Space.xs + 2,
        children: [
          const SizedBox.square(
            dimension: 18,
            child: SheetDrawingView(drawing: SheetDrawing.help, stroke: 1.25),
          ),
          Flexible(
            child: Text.rich(
              TextSpan(
                text: said.de,
                children: [
                  if (english)
                    TextSpan(
                      text: '  ·  ${said.en}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w400,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A line in German, with what it means under it.
class _Line extends StatelessWidget {
  const _Line(this.line);

  final HelpText line;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      GermanText(
        line.de,
        style: context.text.titleMedium?.copyWith(
          color: context.colors.onSurface,
          fontSize: 16,
        ),
      ),
      if (line.gloss case final gloss?)
        Text(
          gloss,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
    ],
  );
}

/// An answer the learner could give: to read out, or, with a tap, to hear
/// first.
class _Answer extends StatelessWidget {
  const _Answer(this.line, {required this.said, required this.onTap});

  final HelpText line;

  /// The tutor was asked to say this one.
  final bool said;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      selected: said,
      child: NotebookCard(
        onTap: onTap,
        color: said
            ? AnswerChip.colorsFor(selected: true, scheme: context.colors).fill
            : null,
        child: Row(
          spacing: Space.sm,
          children: [
            Expanded(child: _Line(line)),
            Icon(
              Icons.volume_up_rounded,
              size: 20,
              color: context.colors.primary,
            ),
          ],
        ),
      ),
    ),
  );
}
