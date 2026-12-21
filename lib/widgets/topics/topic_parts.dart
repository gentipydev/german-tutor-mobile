import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../rise.dart';
import '../spoken_language.dart';

/// The trainings' timing, in the placement check's measure.
abstract final class TopicTiming {
  /// A card comes in over [cardIn], each [cardStep] after the one before,
  /// taking taps once [ready] of the way in.
  static const cardIn = Duration(milliseconds: 480);
  static const cardStep = Duration(milliseconds: 60);
  static const ready = 0.6;

  /// A word on its way into its slot, or a reply into the chat.
  static const toPlace = Duration(milliseconds: 480);

  /// Cards that leave or step aside.
  static const away = Duration(milliseconds: 300);
  static const aside = Duration(milliseconds: 160);

  /// A pick is taken in for this long before it shows right or wrong (the
  /// word is in its slot by then).
  static const takeIn = Duration(milliseconds: 420);

  /// A right answer's ring of light leaves it this long after it turns sage.
  static const ringAfter = Duration(milliseconds: 170);

  /// A gap's wrong word steps down; the right one sets off this long after.
  static const swap = Duration(milliseconds: 120);

  /// A built sentence turns sage tile by tile, this far apart.
  static const ripple = Duration(milliseconds: 60);

  /// After a right answer the page goes on by itself this long after; after a
  /// wrong one it waits for "Weiter", so the right one can be read.
  static const onAfterRight = Duration(milliseconds: 1100);

  /// A rule shows itself in the answered sentence this long after a right
  /// answer has turned sage, or (wrong) once the right word is in its place.
  static const ruleAfter = Duration(milliseconds: 450);
  static const ruleAfterWrong = Duration(milliseconds: 700);

  /// How long the few words that say why stay before the page goes on by
  /// itself: as long as it takes to read them. "Weiter" is there meanwhile.
  static Duration reading(String de, [String en = '']) => Duration(
    milliseconds: (1300 + 45 * (de.length + en.length)).clamp(1800, 4500),
  );

  /// One step leaves as the next comes.
  static const stepChange = Duration(milliseconds: 300);

  /// "Weiter", or a dot next door: the next step slides in.
  static const pageTurn = Duration(milliseconds: 420);

  /// A dot farther off: the page fades out and the step comes in there.
  static const jumpFade = Duration(milliseconds: 180);
}

/// A step's heading: what to do, in German, with its English for A0–A1, and
/// for those an English line of what's on the page ([more]).
class StepHeading extends StatelessWidget {
  const StepHeading(
    this.german, {
    super.key,
    required this.english,
    required this.help,
    this.more,
  });

  final String german, english;
  final bool help;

  /// More English under the heading (a sentence's meaning), with [help].
  final String? more;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: GermanText(
            german,
            style: context.text.titleMedium?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
        ),
        if (help) HelpLine(english),
        if (help && more != null && more!.isNotEmpty) ...[
          const SizedBox(height: 2),
          HelpLine('“${more!}”'),
        ],
      ],
    ),
  );
}

/// The topics couldn't be read: a line, not a toast, never red; with a way
/// to try again.
class TopicsErrorLine extends StatelessWidget {
  const TopicsErrorLine({
    super.key,
    required this.onRetry,
    this.help = false,
    this.one = false,
  });

  final VoidCallback onRetry;
  final bool help;

  /// One topic (its steps), not the list.
  final bool one;

  static const text = 'Die Themen lassen sich gerade nicht laden.';
  static const textEn = "The topics can't be loaded right now.";
  static const oneText = 'Dieses Thema lässt sich gerade nicht laden.';
  static const oneTextEn = "This topic can't be loaded right now.";
  static const retry = 'Nochmal versuchen';

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: Space.md),
        GermanText(
          one ? oneText : text,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (help)
          HelpLine(one ? oneTextEn : textEn, textAlign: TextAlign.center),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: onRetry,
          child: Semantics(
            attributedLabel: german(retry),
            excludeSemantics: true,
            child: const Text(retry),
          ),
        ),
      ],
    ),
  );
}

/// Item [i] of [count] coming in from below as [progress] runs 0 → 1, one
/// after the other ([TopicTiming.cardStep] apart), as the placement check's
/// answers do; it takes taps once [TopicTiming.ready] of its way in.
class RiseIn extends StatelessWidget {
  const RiseIn({
    super.key,
    required this.progress,
    required this.index,
    required this.count,
    required this.child,
    this.rise = AppMotion.enterRise,
  });

  final Animation<double> progress;
  final int index, count;
  final double rise;
  final Widget child;

  /// The whole run's length for [count] items.
  static Duration total(int count) =>
      TopicTiming.cardIn + TopicTiming.cardStep * math.max(0, count - 1);

  @override
  Widget build(BuildContext context) {
    final all = total(count).inMicroseconds;
    final from = (TopicTiming.cardStep * index).inMicroseconds / all;
    final to = math.min(1.0, from + TopicTiming.cardIn.inMicroseconds / all);
    final mine = progress.drive(
      CurveTween(curve: Interval(from, to, curve: AppMotion.settle)),
    );
    return AnimatedBuilder(
      animation: mine,
      builder: (context, child) => IgnorePointer(
        ignoring: mine.value < TopicTiming.ready,
        child: ExcludeSemantics(
          excluding: mine.value < TopicTiming.ready,
          child: child,
        ),
      ),
      child: Rise(
        progress: mine,
        rise: rise,
        fromScale: AppMotion.enterScale,
        child: child,
      ),
    );
  }
}

/// A card's glass made solid over the wash: what a card growing into the
/// page fills it with (a topic's into its training, a word's tile into its
/// plate), so it covers what's under it as it grows.
Color solidGlass(BuildContext context) => Color.alphaBlend(
  AnswerChip.colorsFor(selected: false, scheme: context.colors).fill,
  context.tutorColors.ambientWashTop,
);
