import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/marked_text.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import 'exam_sheet.dart';

typedef Both = ({String de, String en});

/// The words of the sheet that all exams share.
abstract final class SheetWords {
  static Both of(double points, double most) => (
    de: '${number(points)} von ${number(most)}',
    en: '${number(points)} of ${number(most)}',
  );
  static const Both notYet = (de: 'noch nicht bewertet', en: 'not judged yet');
  static const better = 'Besser';
  static const Both without = (
    de: 'Ohne das, was noch nicht bewertet ist.',
    en: 'Without what is not judged yet.',
  );

  /// "7,5"; "7" without a rest.
  static String number(double n) => n == n.roundToDouble()
      ? '${n.round()}'
      : n.toStringAsFixed(1).replaceAll('.', ',');
}

/// The sheet of an exam: each of its criteria with its points and, where there
/// is one, a sentence of the learner's own and how it would be better. The
/// letter and the talk show the same; what stands around it is theirs.
class ExamSheetView extends StatelessWidget {
  const ExamSheetView({super.key, required this.sheet, required this.help});

  final ExamSheet sheet;

  /// English under the German.
  final bool help;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, criterion) in sheet.criteria.indexed) ...[
        if (i > 0) const SizedBox(height: Space.sm),
        _Criterion(criterion, help: help),
      ],
      if (!sheet.complete) ...[
        const SizedBox(height: Space.sm),
        GermanText(
          SheetWords.without.de,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (help) HelpLine(SheetWords.without.en),
      ],
    ],
  );
}

class _Criterion extends StatelessWidget {
  const _Criterion(this.criterion, {required this.help});

  final ExamCriterion criterion;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final points = criterion.points;
    final says = points == null
        ? SheetWords.notYet
        : SheetWords.of(points, criterion.most);
    return NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            attributedLabel: german('${criterion.title}: ${says.de}'),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: Space.sm,
                  children: [
                    Expanded(
                      child: Text(
                        criterion.title,
                        style: context.text.titleMedium,
                      ),
                    ),
                    Text(
                      says.de,
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (points != null) ...[
                  const SizedBox(height: Space.sm),
                  _Steps(points: points, most: criterion.most),
                ],
              ],
            ),
          ),
          if (criterion.said case final said?) ...[
            const SizedBox(height: Space.sm),
            SaidAndBetter(said: said, better: criterion.better),
          ],
        ],
      ),
    );
  }
}

/// What the learner said or wrote and, if there is one, a better way.
class SaidAndBetter extends StatelessWidget {
  const SaidAndBetter({super.key, required this.said, this.better});

  final String said;
  final String? better;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GermanText('„$said“', style: context.text.bodyMedium),
      if (better case final better?) ...[
        const SizedBox(height: Space.xs),
        CorrectForm(better),
      ],
    ],
  );
}

/// One step for each point that can be reached, filled as far as it was.
class _Steps extends StatelessWidget {
  const _Steps({required this.points, required this.most});

  final double points, most;

  @override
  Widget build(BuildContext context) => Row(
    spacing: Space.xs,
    children: [
      for (var i = 0; i < most.ceil(); i++)
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radii.full),
            child: SizedBox(
              height: 6,
              child: ColoredBox(
                color: context.colors.onSurface.withValues(alpha: 0.1),
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: (points - i).clamp(0, 1).toDouble(),
                  child: ColoredBox(color: context.colors.primary),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
