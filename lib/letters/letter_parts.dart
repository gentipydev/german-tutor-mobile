import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/notebook_parts.dart';
import 'letters_words.dart';

/// Something the letter's page says, with its English for A0–A1.
class LetterLines extends StatelessWidget {
  const LetterLines(
    this.text, {
    super.key,
    required this.help,
    this.style,
    this.quiet = false,
    this.header = false,
    this.centred = false,
    this.live = false,
  });

  final Both text;
  final bool help;

  /// Null: the body's.
  final TextStyle? style;
  final bool quiet, header, centred;

  /// Said by a screen reader as it comes.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final align = centred ? TextAlign.center : null;
    return Semantics(
      header: header,
      liveRegion: live,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centred
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          GermanText(
            text.de,
            textAlign: align,
            style: (style ?? context.text.bodyMedium)?.copyWith(
              color: quiet
                  ? context.colors.onSurfaceVariant
                  : context.colors.onSurface,
            ),
          ),
          if (help) HelpLine(text.en, textAlign: align),
        ],
      ),
    );
  }
}

/// The exam's rule since November 2026 as a picture: the two ways to B1, one
/// under the other.
class B1Rule extends StatelessWidget {
  const B1Rule({super.key, required this.help});

  final bool help;

  @override
  Widget build(BuildContext context) {
    final small = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    Widget cell(String level, {required bool full}) => Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      decoration: BoxDecoration(
        color: full ? context.colors.primaryContainer : null,
        borderRadius: const BorderRadius.all(Radii.sm),
        border: Border.all(
          color: full
              ? context.colors.primaryContainer
              : context.colors.outlineVariant,
          width: Hairline.state,
        ),
      ),
      child: Text(
        level,
        textAlign: TextAlign.center,
        style: context.text.titleMedium?.copyWith(
          color: full
              ? context.colors.onPrimaryContainer
              : context.colors.onSurface,
        ),
      ),
    );
    Widget row(List<Widget> cells) => Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: Space.sm,
      children: [for (final c in cells) Expanded(child: c)],
    );
    return NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LetterLines(
            LetterWords.rule,
            help: help,
            style: context.text.titleMedium,
            header: true,
          ),
          const SizedBox(height: Space.md),
          ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row([
                  for (final part in const [
                    LetterWords.speaking,
                    LetterWords.listening,
                    LetterWords.writing,
                  ])
                    Text(part, textAlign: TextAlign.center, style: small),
                ]),
                const SizedBox(height: Space.xs),
                row([
                  cell('B1', full: true),
                  cell('B1', full: true),
                  cell('ab A2', full: false),
                ]),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.xs),
                  child: Text(
                    LetterWords.or,
                    textAlign: TextAlign.center,
                    style: small,
                  ),
                ),
                row([
                  cell('B1', full: true),
                  cell('ab A2', full: false),
                  cell('B1', full: true),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          LetterLines(LetterWords.ruleSays, help: help),
          const SizedBox(height: Space.sm),
          LetterLines(LetterWords.ruleWriting, help: help),
        ],
      ),
    );
  }
}

/// Where a sum lies between 0 and 20, and from where on it is A2 and B1.
class PointsLine extends StatelessWidget {
  const PointsLine({super.key, required this.points});

  final double points;

  static const _most = 20.0, _a2 = 7.0, _b1 = 15.0;

  @override
  Widget build(BuildContext context) {
    final small = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          double at(double p) => w * (p / _most).clamp(0, 1);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.all(Radii.full),
                child: SizedBox(
                  height: 12,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: context.colors.onSurface.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: at(points),
                        child: ColoredBox(color: context.colors.primary),
                      ),
                      for (final from in const [_a2, _b1])
                        Positioned(
                          left: at(from) - 1,
                          top: 0,
                          bottom: 0,
                          width: 2,
                          child: ColoredBox(color: context.colors.surface),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.xs),
              // Each name at the place from which on it is reached.
              Row(
                children: [
                  SizedBox(width: at(_a2)),
                  SizedBox(
                    width: at(_b1) - at(_a2),
                    child: Text('A2', style: small),
                  ),
                  Expanded(child: Text('B1', style: small)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
