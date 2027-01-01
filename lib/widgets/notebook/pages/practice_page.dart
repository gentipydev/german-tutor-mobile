import 'package:flutter/material.dart';

import '../../../course/course_place.dart';
import '../../../notebook/german_dates.dart' show capitalized;
import '../../../notebook/notebook_lines.dart';
import '../../../notebook/notebook_models.dart';
import '../../../notebook/notebook_store.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../../tutors/tutor.dart';
import '../../../tutors/tutor_texts.dart';
import '../../grammar/practice_ring.dart';
import '../../hint_button.dart';
import '../notebook_parts.dart';
import 'book_layer.dart';
import 'book_page.dart';
import 'book_parts.dart';
import 'book_title.dart';

/// Üben: what keeps coming up in the conversations, each with the learner's own
/// sentence as it is right, and how far it is: first what is practised now, then
/// what is getting better, then what is mastered. The ring says which is which.
/// Before all of it the course's cards for today.
class PracticePage extends StatelessWidget {
  const PracticePage({
    super.key,
    required this.layer,
    required this.stage,
    required this.store,
    required this.tutor,
    required this.help,
    required this.onPattern,
    this.course,
  });

  final BookLayer layer;
  final BookStage stage;
  final NotebookStore store;

  /// Who teaches now.
  final Tutor tutor;
  final bool help;
  final void Function(PracticePattern pattern) onPattern;

  /// The course (A0–B1): today's review; null: none.
  final NotebookCourse? course;

  static const InBoth title = (de: 'Üben', en: 'Practice');
  static const InBoth review = (de: 'Wiederholen', en: 'Review');
  static const InBoth cards = (de: 'Die Karten von heute', en: 'Today’s cards');
  static const InBoth done = (de: 'Geschafft', en: 'Mastered');

  /// How far it is: "Noch 1 Gespräch bis geschafft".
  static InBoth leftOf(PracticePattern pattern) => switch (pattern.left) {
    final left? => (de: capitalized(left.de), en: capitalized(left.en)),
    null => done,
  };

  /// What stands on the page while there is nothing to practise.
  static InBoth nothing(Tutor tutor, {required String? level}) => level == 'A0'
      ? (
          de: 'Für den Anfang sammeln wir Wörter.',
          en: 'For a start, we collect words.',
        )
      : (de: tutor.nothingToPractise, en: tutor.nothingToPractiseEn);

  /// All of it in the page's order.
  static List<PracticePattern> inOrder(Practice practice) => [
    ...practice.practising,
    ...practice.improving,
    ...practice.mastered,
  ];

  @override
  Widget build(BuildContext context) {
    final practice = store.practice.data ?? const Practice();
    final reviews = course != null && !course!.review().isEmpty;
    final numbers = NotebookLines.practice(
      practice.practising.length,
      practice.improving.length,
      practice.mastered.length,
    );
    final away = bookPartAway(
      store.practice,
      isEmpty: (practice) => practice.isEmpty,
      empty: nothing(tutor, level: store.overview.data?.level),
      onRetry: store.retry,
      help: help,
    );
    return BookPage(
      layer: layer,
      stage: stage,
      title: title.de,
      titleEn: help ? title.en : null,
      line: practice.isEmpty ? null : BookLine(numbers, help: help),
      slivers: [
        if (reviews)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: _Review(
                  help: help,
                  onTap: () => course!.openReview(context),
                ),
              ),
            ),
          ),
        if (away != null)
          away
        else ...[
          if (store.practice.error != null)
            SliverToBoxAdapter(
              child: NotebookStaleLine(onRetry: store.retry, help: help),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
            sliver: SliverList.list(
              children: [
                for (final pattern in inOrder(practice))
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: _Pattern(
                      key: ValueKey(pattern.key),
                      pattern: pattern,
                      row: layer.row(placeOf(pattern)),
                      away: layer.rowAway(placeOf(pattern)),
                      help: help,
                      onTap: () => onPattern(pattern),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static BookPlace placeOf(PracticePattern pattern) =>
      (part: BookPart.pattern, id: pattern.key);
}

/// The course's cards for today.
class _Review extends StatelessWidget {
  const _Review({required this.help, required this.onTap});

  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    child: NotebookCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookName(PracticePage.review, help: help),
                const SizedBox(height: 2),
                BookLine(PracticePage.cards, help: help),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          ExcludeSemantics(
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 20,
              color: context.colors.primary,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Pattern extends StatelessWidget {
  const _Pattern({
    super.key,
    required this.pattern,
    required this.row,
    required this.away,
    required this.help,
    required this.onTap,
  });

  final PracticePattern pattern;
  final RowKeys row;
  final bool away, help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    child: NotebookCard(
      key: row.box,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BookTitle(
                  pattern.labelDe,
                  words: row.title,
                  away: away,
                  style: context.text.titleMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
                if (pattern.examples.firstOrNull case final example?) ...[
                  const SizedBox(height: 2),
                  RightText(said: example.said, correct: example.correct),
                ],
                const SizedBox(height: 6),
                BookLine(PracticePage.leftOf(pattern), help: help),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          PracticeRing(share: pattern.share),
        ],
      ),
    ),
  );
}

/// Something to practise: what it is about, up to three sentences of the
/// learner's, as they were said and as they are right, and the way to its rule
/// and exercises.
class PatternPage extends StatelessWidget {
  const PatternPage({
    super.key,
    required this.layer,
    required this.stage,
    required this.store,
    required this.help,
    this.course,
  });

  final BookLayer layer;
  final BookStage stage;
  final NotebookStore store;
  final bool help;
  final NotebookCourse? course;

  static const InBoth rule = (
    de: 'Regel und Übungen',
    en: 'Rule and exercises',
  );

  /// (Of calls, text talks and exam letters alike.)
  static const InBoth said = (
    de: 'Gesagt und geschrieben',
    en: 'Said and written',
  );
  static const examplesAtMost = 3;

  PracticePattern? get _pattern => switch (store.practice.data) {
    final practice? => PracticePage.inOrder(
      practice,
    ).where((pattern) => pattern.key == layer.place.id).firstOrNull,
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final pattern = _pattern;
    final ink = context.colors.onSurface;
    return BookPage(
      layer: layer,
      stage: stage,
      title: pattern?.labelDe ?? layer.known ?? PracticePage.title.de,
      line: pattern == null
          ? null
          : BookLine(PracticePage.leftOf(pattern), help: help),
      foot: switch (course) {
        final course? when course.grammar.has(layer.place.id!) => HintButton(
          text: rule.de,
          hint: help ? rule.en : null,
          primary: true,
          onPressed: () => course.openGrammar(context, layer.place.id),
        ),
        _ => null,
      },
      slivers: [
        if (pattern != null)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
            sliver: SliverList.list(
              children: [
                if (help)
                  Text(
                    pattern.descriptionEn,
                    style: context.text.bodyLarge?.copyWith(color: ink),
                  )
                else
                  GermanText(
                    pattern.descriptionDe,
                    style: context.text.bodyLarge?.copyWith(color: ink),
                  ),
                if (pattern.examples.isNotEmpty) ...[
                  const SizedBox(height: Space.sm),
                  BookHeading(said, help: help),
                  BookSurface(
                    children: [
                      for (final example in pattern.examples.take(
                        examplesAtMost,
                      ))
                        BookRow(
                          child: SaidAndRight(
                            said: example.said,
                            correct: example.correct,
                            large: true,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
