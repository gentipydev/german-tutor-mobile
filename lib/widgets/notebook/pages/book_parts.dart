import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../notebook/changed_words.dart';
import '../../../notebook/notebook_lines.dart';
import '../../../notebook/notebook_store.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../grammar/stage/laid_text.dart';
import '../../spoken_language.dart';
import '../notebook_parts.dart';

/// A quiet line, in one language: English at A0 and A1 ([help]), German from
/// A2 on.
class BookLine extends StatelessWidget {
  const BookLine(this.text, {super.key, required this.help, this.maxLines});

  final InBoth text;
  final bool help;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => help
      ? HelpLine(text.en, maxLines: maxLines)
      : GermanText(
          text.de,
          maxLines: maxLines,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        );
}

/// What stands over a group of rows, with its English beside it at A0 and A1.
class BookHeading extends StatelessWidget {
  const BookHeading(
    this.text, {
    super.key,
    required this.help,
    this.first = false,
  });

  final InBoth text;
  final bool help;

  /// Right under the page's top, which keeps its own distance.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.onSurfaceVariant;
    return Padding(
      padding: EdgeInsets.only(
        top: first ? Space.xs : Space.md,
        bottom: Space.sm,
      ),
      child: Semantics(
        header: true,
        attributedLabel: help
            ? german('${text.de}, ') + english(text.en)
            : german(text.de),
        excludeSemantics: true,
        child: Text.rich(
          TextSpan(
            text: text.de,
            style: context.text.labelMedium?.copyWith(color: color),
            children: [
              if (help)
                TextSpan(
                  text: '  ${text.en}',
                  style: context.text.bodySmall?.copyWith(color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name of something on the first page or in a list, with its English
/// beside it at A0 and A1.
class BookName extends StatelessWidget {
  const BookName(this.text, {super.key, required this.help});

  final InBoth text;
  final bool help;

  @override
  Widget build(BuildContext context) => Semantics(
    attributedLabel: help
        ? german('${text.de}, ') + english(text.en)
        : german(text.de),
    excludeSemantics: true,
    child: Text.rich(
      TextSpan(
        text: text.de,
        style: context.text.titleMedium?.copyWith(
          color: context.colors.onSurface,
        ),
        children: [
          if (help)
            TextSpan(
              text: '  ${text.en}',
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    ),
  );
}

/// One quiet surface for rows that belong together, a hairline between them.
class BookSurface extends StatelessWidget {
  const BookSurface({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => NotebookCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in children.indexed) ...[
          if (i > 0) const _Line(),
          row,
        ],
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.md),
    child: SizedBox(
      height: Hairline.shape,
      child: ColoredBox(color: context.colors.onSurface.withValues(alpha: 0.1)),
    ),
  );
}

/// A row of a [BookSurface]. One that [opens] where it stands grows softly.
class BookRow extends StatelessWidget {
  const BookRow({
    super.key,
    required this.child,
    this.onTap,
    this.opens = false,
    this.endsInWay = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool opens;

  /// It ends in a [BookWay], which has its own room under it.
  final bool endsInWay;

  /// (With a word's line, 22 high, a row is as high as a finger needs.)
  static const _above = (OrbSize.minTapTarget - 22) / 2;

  @override
  Widget build(BuildContext context) {
    final inside = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: OrbSize.minTapTarget),
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Space.md,
            _above,
            Space.md,
            endsInWay ? 0 : _above,
          ),
          child: child,
        ),
      ),
    );
    return InkWell(
      onTap: onTap,
      child: opens
          ? AnimatedSize(
              duration: context.motion(AppMotion.standard),
              curve: AppMotion.curve,
              alignment: Alignment.topCenter,
              child: inside,
            )
          : inside,
    );
  }
}

/// A way on, at the end of what it belongs to: its words and an arrow.
class BookWay extends StatelessWidget {
  const BookWay(
    this.text, {
    super.key,
    required this.help,
    required this.onTap,
  });

  final InBoth text;
  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radii.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: OrbSize.minTapTarget),
        child: Row(
          children: [
            Flexible(child: BookLine(text, help: help)),
            const SizedBox(width: Space.sm),
            ExcludeSemantics(
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: context.colors.primary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What stands on a page in place of a part of the notebook that isn't there:
/// while it loads, that it couldn't be loaded, or that nothing is in it yet.
/// Null: it is there.
Widget? bookPartAway<T>(
  NotebookPart<T> part, {
  required bool Function(T data) isEmpty,
  required InBoth empty,
  required VoidCallback onRetry,
  required bool help,
}) => switch (part.state(isEmpty)) {
  PartState.loading => const SliverToBoxAdapter(
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: Space.lg),
      child: NotebookPlaceholders(rows: 6, inList: true),
    ),
  ),
  PartState.failed => SliverToBoxAdapter(
    child: NotebookErrorLine(onRetry: onRetry, help: help),
  ),
  PartState.empty => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: BookLine(empty, help: help),
    ),
  ),
  PartState.there => null,
};

/// The end of a list that has more: it is loading, or it couldn't be loaded
/// ([failed]) and a tap tries again.
class BookMore extends StatelessWidget {
  const BookMore({
    super.key,
    required this.failed,
    required this.onRetry,
    required this.help,
  });

  final bool failed, help;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => failed
      ? NotebookStaleLine(onRetry: onRetry, help: help)
      : const NotebookPlaceholders(rows: 1, inList: true);
}

/// A word: its article in its own colour, in a column of its own, the word,
/// and what it means on the same line, or under it if that is too long.
class WordLine extends StatelessWidget {
  const WordLine({super.key, required this.lemma, this.article, this.gloss});

  final String lemma;
  final String? article, gloss;

  static const _articles = ['der', 'die', 'das'];
  static final _laid = LaidText(most: 24);

  /// The column of the articles: as wide as the widest, so that all the words
  /// of a page begin under each other.
  static double column(BuildContext context) {
    final style = context.text.titleMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    return _articles
            .map((a) => _laid.of(a, style, scaler).width)
            .reduce(math.max)
            .ceilToDouble() +
        scaler.scale(Space.sm);
  }

  @override
  Widget build(BuildContext context) {
    final style = context.text.titleMedium!.copyWith(
      color: context.colors.onSurface,
    );
    final small = context.text.bodySmall!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: column(context),
          child: switch (article) {
            final article? => GermanText(
              article,
              style: style.copyWith(
                color: context.tutorColors.ofArticle(article).edge,
              ),
            ),
            null => null,
          },
        ),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: Space.md,
            children: [
              GermanText(lemma, style: style),
              if (gloss case final gloss?)
                Text(
                  gloss,
                  style: small.copyWith(
                    color: context.colors.onSurfaceVariant,
                    // (As high as the word's line: both stand on one line.)
                    height: style.fontSize! * style.height! / small.fontSize!,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the learner said, and under it how it is right.
class SaidAndRight extends StatelessWidget {
  const SaidAndRight({
    super.key,
    required this.said,
    required this.correct,
    this.large = false,
  });

  final String said, correct;

  /// How it is right is the largest thing there.
  final bool large;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GermanText(
        said,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      RightText(
        said: said,
        correct: correct,
        style: large ? context.text.bodyLarge : null,
      ),
    ],
  );
}

/// How it is right, with what was put right in it bold.
class RightText extends StatelessWidget {
  const RightText({
    super.key,
    required this.said,
    required this.correct,
    this.style,
    this.maxLines,
  });

  final String said, correct;
  final TextStyle? style;
  final int? maxLines;

  /// (The two begin alike: a capital that only the one has isn't a mistake.)
  String get _right =>
      correct.isNotEmpty &&
          said.isNotEmpty &&
          said[0] != correct[0] &&
          said[0] == correct[0].toUpperCase()
      ? said[0] + correct.substring(1)
      : correct;

  @override
  Widget build(BuildContext context) {
    final correct = _right;
    const bold = TextStyle(fontWeight: FontWeight.w700);
    final spans = <TextSpan>[];
    var at = 0;
    for (final (:start, :end) in changedWords(said, correct)) {
      spans
        ..add(TextSpan(text: correct.substring(at, start)))
        ..add(TextSpan(text: correct.substring(start, end), style: bold));
      at = end;
    }
    spans.add(TextSpan(text: correct.substring(at)));
    return Semantics(
      attributedLabel: german(correct),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(children: spans),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: (style ?? context.text.bodyMedium)?.copyWith(
          color: context.colors.onSurface,
        ),
      ),
    );
  }
}
