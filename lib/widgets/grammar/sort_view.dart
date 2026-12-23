import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../notebook/notebook_parts.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'deck_view.dart';
import 'sort_base.dart';
import 'stage/rule_scene_view.dart';
import 'stage/stage_layout.dart';

/// Sortieren (2026-12-21): words into two or three columns. Two are asked as a
/// deck of cards to swipe ([SortDeck], 2026-12-23), three one word at a time on
/// the paper.
class SortStepView extends StatelessWidget {
  const SortStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final SortStep step;
  final bool help;
  final int seed;
  final StepCues cues;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) => step.columns.length == 2
      ? SortDeck(
          step: step,
          help: help,
          seed: seed,
          cues: cues,
          onAnswer: onAnswer,
        )
      : _SortOnPaper(
          step: step,
          help: help,
          seed: seed,
          cues: cues,
          onAnswer: onAnswer,
        );
}

/// One word at a time stands on the paper, on a tile, and where the thumb is,
/// the columns. The learner carries it into the one it belongs to, throws it
/// there or taps that column ([InHand]): the word flies into its row and turns
/// into its finished form there ("Kind", "Kinder"). At the end the full columns
/// stand as a small overview, and on the paper, what decides.
class _SortOnPaper extends SortBase {
  const _SortOnPaper({
    required super.step,
    required super.help,
    required super.seed,
    required super.cues,
    required super.onAnswer,
  });

  @override
  State<_SortOnPaper> createState() => _SortOnPaperState();
}

/// The page's measures: the paper, and the word's tile on it.
class _Sheet extends SortSheet {
  /// The words on the paper as large as they can be, those in the columns as
  /// the room allows.
  factory _Sheet.of(
    SortStep step,
    List<SortWord> words, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
  }) {
    late _Sheet sheet;
    for (final (size, largest) in _sizes) {
      sheet = _Sheet._(
        step,
        words,
        text: text,
        scaler: scaler,
        room: room,
        help: help,
        size: size,
        largest: largest,
      );
      if (sheet.hasRoom(sheet._paperHeight) && (sheet.even || size <= 15)) {
        break;
      }
    }
    return sheet;
  }

  _Sheet._(
    super.step,
    super.words, {
    required super.text,
    required super.scaler,
    required super.room,
    required bool help,
    required super.size,
    required double largest,
  }) {
    // On the paper: all of them as large as each other, on their tiles.
    final inner = width - 2 * ExerciseMetrics.inset;
    final most = inner - 2 * (_tile.width - _over);
    for (final size in [...ExerciseMetrics.sentence, 18.0, 16.0, 14.0, 12.0]) {
      if (size > largest) continue;
      big = StageMeasure(
        // (Set like the words in the columns, it only gets smaller there.)
        style: RuleSceneView.styleOf(text)
            .copyWith(fontSize: size, height: small.style.height),
        scaler: scaler,
      );
      for (final word in words) {
        onPaper[word] = StageLayout.of(
          word.frames.take(1).toList(),
          measure: big,
          maxWidth: most,
          below: 0,
        );
      }
      if (onPaper.values.any((l) => l.size.width > most + 0.5)) continue;
      if (size <= ExerciseMetrics.sentence.last) break;
      if (onPaper.values.every(
        (l) => l.frames.first.words.last.line < ExerciseMetrics.lines,
      )) {
        break;
      }
    }
    final letters = onPaper.values.map((l) => l.size.height).reduce(math.max);
    final meaning = !help
        ? 0.0
        : [
            for (final w in words)
              ExerciseMetrics.heightOf(
                w.item.en,
                text.bodySmall,
                scaler: scaler,
                width: inner,
              ),
          ].reduce(math.max);
    under = meaning == 0 ? 0 : meaning + between;
    _paperHeight =
        (math.max(
                  letters + 2 * _tile.height + under,
                  heightOfRule(help: help),
                ) +
                SentencePaper.top +
                SentencePaper.bottom)
            .ceilToDouble();
    zones = PageZones.of(
      room,
      paper: _paperHeight,
      answers: height,
      stay: true,
    );
    magnet = Magnet(columns, rest: _middle);
  }

  /// How big the words in the columns may be, and the one on the paper then.
  static const _sizes = [
    (17.0, 26.0),
    (16.0, 26.0),
    (15.0, 26.0),
    (14.0, 24.0),
    (13.0, 22.0),
    (12.0, 20.0),
    (11.0, 20.0),
    (10.0, 20.0),
  ];

  /// A word's tile on the paper is this much wider and higher than its
  /// letters, at each side; a long one's may reach this far into the paper's
  /// edge.
  static const _tile = Size(18, 7), _over = 12.0;

  /// Its corners are round, but not more than this.
  static const _round = 26.0;

  /// Between a word's tile and its English.
  static const between = 5.0;

  @override
  late StageMeasure big;
  final onPaper = <SortWord, StageLayout>{};

  /// The room for a word's English under it.
  late final double under;
  late final double _paperHeight;
  @override
  late final PageZones zones;
  Rect get paper => zones.paper;

  /// Which column draws a word in the hand.
  late final Magnet magnet;

  /// The middle of the word on the paper.
  Offset get _middle => paper.center - Offset(0, under / 2);

  @override
  Rect homeOf(SortWord word) => Rect.fromCenter(
    center: _middle,
    width: onPaper[word]!.size.width + 2 * _tile.width,
    height: onPaper[word]!.size.height + 2 * _tile.height,
  );

  @override
  SortLetters lettersAtHome(SortWord word) {
    final StageLayout(:size, :frames) = onPaper[word]!;
    final words = frames.first.words;
    return (
      at: [for (final w in words) w.rect.topLeft - size.center(Offset.zero)],
      lines: [for (final w in words) w.line],
      size: big.style.fontSize!,
      height: big.height,
    );
  }

  @override
  double roundOf(Rect tile) => math.min(tile.height / 2, _round);
}

class _SortOnPaperState extends SortBaseState<_SortOnPaper, _Sheet> {
  @override
  Duration get turnTakes => const Duration(milliseconds: 900);
  @override
  Duration get atTheDoor => const Duration(milliseconds: 260);
  @override
  double get tint => 0.12;

  /// The word that leaves is off the paper's middle by then.
  static const _clears = Duration(milliseconds: 90);

  @override
  _Sheet measure(BuildContext context, PageRoom room, TextScaler scaler) =>
      _Sheet.of(
        widget.step,
        words,
        text: context.text,
        scaler: scaler,
        room: room,
        help: widget.help,
      );

  @override
  void firstComes({required bool atOnce}) {
    if (atOnce) {
      words.first.rise.value = 1;
      return;
    }
    after(const Duration(milliseconds: 240), () {
      unawaited(words.first.rise.forward());
      after(AppMotion.enter * TopicTiming.ready, counts);
    });
  }

  @override
  void nextComes() {
    final next = words[now];
    context.reduceMotion
        ? next.rise.value = 1
        : after(_clears, () => unawaited(next.rise.forward()));
  }

  @override
  ({int? column, double strength}) drawnTo(SortWord word) {
    final to = sheet.magnet.nearest(word.body.at, now: opens);
    return (column: to, strength: to == null ? 0 : 1);
  }

  @override
  int? goesTo(SortWord word, Offset speed) {
    final to = opens;
    if (to == null) {
      return InHand.thrownTo(
        [for (final c in sheet.columns) c.center],
        word.body.at,
        speed,
      );
    }
    // (Thrown back up, it isn't for the column it is over.)
    final back = speed.dy <= -InHand.flick && -speed.dy > speed.dx.abs();
    return back ? null : to;
  }

  @override
  Iterable<SortWord> get waiting => [if (!done) words[now]];

  @override
  Rect get reach =>
      sheet.homeOf(words[now]).inflate(Space.md).intersect(sheet.paper);

  @override
  Widget paper(BuildContext context) => rises(0, _paper(context));

  Widget _paper(BuildContext context) {
    final word = done ? null : words[now];
    final help = widget.help ? word?.item.en ?? '' : '';
    return PagePaper(
      height: sheet.paper.height,
      ring: ring,
      child: SizedBox(
        height: sheet.paper.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The word itself is drawn over everything, on its way; here is
            // what a screen reader says, and what it means.
            if (word != null) asked(),
            ExcludeSemantics(
              child: AnimatedSwitcher(
                duration: context.motion(AppMotion.quick),
                child: word == null || help.isEmpty
                    ? const SizedBox.expand()
                    : Stack(
                        key: ValueKey(now),
                        fit: StackFit.expand,
                        children: [
                          Positioned(
                            left: ExerciseMetrics.inset,
                            right: ExerciseMetrics.inset,
                            top:
                                sheet.homeOf(word).bottom -
                                sheet.paper.top +
                                _Sheet.between,
                            child: FadeTransition(
                              opacity: word.rise,
                              child: HelpLine(
                                help,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            decides(),
          ],
        ),
      ),
    );
  }
}
