import 'package:flutter/material.dart';

import '../exam/exam_sheet.dart';
import '../exam/exam_sheet_view.dart' show ExamSheetView, SaidAndBetter;
import '../notebook/german_dates.dart';
import '../notebook/notebook_models.dart';
import '../places/place.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/hint_button.dart';
import '../widgets/notebook/marked_text.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import 'letter_models.dart';
import 'letter_parts.dart';
import 'letters_words.dart';

/// What came of a letter: the sum, the exam's four criteria, the task's four
/// points, the letter with its corrections, and what to practise now.
class LetterResult extends StatefulWidget {
  const LetterResult({
    super.key,
    required this.letter,
    required this.host,
    required this.now,
    required this.onAgain,
    this.unreached = false,
  });

  final Letter letter;
  final PlaceHost host;
  final DateTime now;

  /// Marks one again that couldn't be marked.
  final VoidCallback onAgain;

  /// That didn't get through to the backend.
  final bool unreached;

  @override
  State<LetterResult> createState() => _LetterResultState();
}

class _LetterResultState extends State<LetterResult> {
  CorrectionMark? _open;

  bool get _help => widget.host.help;

  @override
  Widget build(BuildContext context) {
    final letter = widget.letter;
    final now = widget.now;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LetterLines(
          (
            de:
                '${LetterWords.to(letter.to)}, '
                '${germanDay(letter.at, now: now)}',
            en: capitalized(englishDay(letter.at, now: now)),
          ),
          help: _help,
          quiet: true,
        ),
        const SizedBox(height: Space.sm),
        if (letter.sheet case final sheet?)
          ..._marked(context, letter, sheet)
        else ...[
          LetterLines(
            LetterWords.notMarked,
            help: _help,
            style: context.text.titleMedium,
            live: true,
          ),
          if (widget.unreached) ...[
            const SizedBox(height: Space.sm),
            LetterLines(LetterWords.notReached, help: _help, live: true),
          ],
          if (letter.again) ...[
            const SizedBox(height: Space.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: HintButton(
                text: LetterWords.retry.de,
                hint: _help ? LetterWords.retry.en : null,
                primary: true,
                onPressed: widget.onAgain,
              ),
            ),
          ],
          ..._text(context, letter),
        ],
        const SizedBox(height: Space.lg),
        LetterLines(
          LetterWords.ours,
          help: _help,
          quiet: true,
          style: context.text.bodySmall,
        ),
      ],
    );
  }

  Widget _heading(Both text) =>
      SectionHeading(text.de, help: _help ? text.en : null);

  List<Widget> _marked(BuildContext context, Letter letter, ExamSheet sheet) {
    final sum = LetterWords.sum(sheet.points.round(), sheet.most.round());
    return [
      LetterLines(
        sum,
        help: _help,
        style: context.text.headlineMedium,
        header: true,
        live: true,
      ),
      if (sheet.roughly case final roughly?)
        GermanText(roughly, style: context.text.titleMedium),
      const SizedBox(height: Space.md),
      PointsLine(points: sheet.points),
      const SizedBox(height: Space.sm),
      LetterLines(LetterWords.means(sheet.points), help: _help),
      const SizedBox(height: Space.lg),
      ExamSheetView(sheet: sheet, help: _help),
      if (letter.points.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        _heading(LetterWords.task),
        NotebookCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, point) in letter.points.indexed) ...[
                if (i > 0) const SizedBox(height: Space.md),
                _Point(point, help: _help),
              ],
            ],
          ),
        ),
      ],
      ..._text(context, letter),
      if (sheet.nextSteps.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        _heading(LetterWords.next),
        for (final step in sheet.nextSteps)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: _step(context, step),
          ),
      ],
      const SizedBox(height: Space.md),
      B1Rule(help: _help),
    ];
  }

  Widget _step(BuildContext context, ExamNextStep step) {
    final open = switch (step.kind) {
      'grammar' => () => widget.host.openGrammar(step.key),
      'topic' => () => widget.host.openTopic(step.key),
      _ => null,
    };
    // (The review has no page of its own to open: its turn comes by itself.)
    if (open == null) {
      return step.kind == 'review'
          ? LetterLines(LetterWords.nextReview, help: _help)
          : GermanText(step.line, style: context.text.bodyMedium);
    }
    return Semantics(
      button: true,
      attributedLabel: german(step.line),
      excludeSemantics: true,
      onTap: open,
      child: NotebookCard(
        onTap: open,
        child: Row(
          children: [
            Expanded(
              child: GermanText(step.line, style: context.text.bodyMedium),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: context.colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  /// The letter as they wrote it, with its corrections.
  List<Widget> _text(BuildContext context, Letter letter) {
    final marks = MarkedText.split(letter.text, letter.marks);
    final open = _open;
    void tap(CorrectionMark mark) =>
        setState(() => _open = identical(_open, mark) ? null : mark);
    return [
      const SizedBox(height: Space.md),
      _heading(LetterWords.text),
      if (letter.text.isEmpty)
        LetterLines(LetterWords.forgotten, help: _help, quiet: true)
      else ...[
        NotebookCard(
          child: MarkedText(
            text: letter.text,
            marks: marks.inside,
            onTap: tap,
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
        ),
        if (open != null && marks.inside.contains(open)) ...[
          const SizedBox(height: Space.sm),
          Semantics(
            liveRegion: true,
            child: MarkCard(mark: open, tutor: widget.host.tutor, help: _help),
          ),
        ],
        if (letter.sheet != null) ...[
          const SizedBox(height: Space.xs),
          LetterLines(
            letter.marks.isEmpty ? LetterWords.noMistakes : LetterWords.tap,
            help: _help,
            quiet: true,
            style: context.text.bodySmall,
          ),
        ],
      ],
      for (final mark in marks.under)
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: MarkCard(mark: mark, tutor: widget.host.tutor, help: _help),
        ),
    ];
  }
}

/// One of the task's points: whether it is in the letter, and where.
class _Point extends StatelessWidget {
  const _Point(this.point, {required this.help});

  final PointSeen point;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final done = LetterWords.done(point.done);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.sm,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            switch (point.done) {
              PointDone.clear => Icons.check_circle_outline_rounded,
              PointDone.helped => Icons.adjust_rounded,
              PointDone.missing => Icons.circle_outlined,
            },
            size: 20,
            color: point.done == PointDone.missing
                ? context.colors.onSurfaceVariant
                : context.colors.primary,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                attributedLabel: german('${point.point}: ${done.de}'),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GermanText(point.point, style: context.text.titleMedium),
                    LetterLines(
                      done,
                      help: help,
                      quiet: true,
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              if (point.done != PointDone.clear && point.said != null) ...[
                const SizedBox(height: Space.xs),
                SaidAndBetter(said: point.said!, better: point.better),
              ] else if (point.done != PointDone.clear &&
                  point.better != null) ...[
                const SizedBox(height: Space.xs),
                CorrectForm(point.better!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
