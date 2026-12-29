import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../theme/tutor_colors.dart';
import '../grammar/stage/stage_painter.dart';
import '../light.dart';
import '../placement/answer_card.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'exercise_metrics.dart';
import 'exercise_parts.dart' show StruckWords;
import 'in_hand.dart';
import 'turning_word.dart';
import 'verdict.dart';

/// Everything on an exercise's page that can be tapped looks the same: the
/// paper's fill, and a thin edge in the primary ([CardLook.offered]).
typedef ExerciseLook = ({Color fill, Color edge, Color ink});

/// The fill, edge and ink of something that looks like [look]. Every edge
/// holds 3:1 on the page and on the paper (exercise_page_test.dart).
ExerciseLook exerciseLook(
  CardLook look, {
  required ColorScheme scheme,
  required TutorColors tutor,
  String? article,
}) {
  final paper = SpeechBubble.fillFor(scheme);
  Color over(Color color) => Color.alphaBlend(color, paper);
  if (article != null) {
    final (:fill, :ink, :edge) = tutor.ofArticle(article);
    // (Its colour is what the learner is to take along, also where the word stands
    // there for them: paler then.)
    final shown = look == CardLook.reveal;
    return (
      fill: shown ? over(fill.withValues(alpha: 0.45)) : fill,
      edge: edge,
      ink: ink,
    );
  }
  final dark = scheme.brightness == Brightness.dark;
  return switch (look) {
    CardLook.offered || CardLook.dimmed => (
      fill: paper,
      edge: scheme.primary.withValues(alpha: 0.8),
      ink: scheme.onSurface,
    ),
    // (It only stands there: nobody has judged it, or will.)
    CardLook.idle => (
      fill: paper,
      edge: scheme.onSurfaceVariant.withValues(alpha: 0.8),
      ink: scheme.onSurface,
    ),
    CardLook.chosen => (
      fill: over(scheme.primary.withValues(alpha: dark ? 0.18 : 0.12)),
      edge: scheme.primary.withValues(alpha: 0.8),
      ink: scheme.primary,
    ),
    CardLook.right => (
      fill: over(tutor.success.withValues(alpha: dark ? 0.22 : 0.16)),
      edge: tutor.success.withValues(alpha: 0.8),
      ink: tutor.onSuccessContainer,
    ),
    // (What stands there for the learner: [LookEdge] draws its edge broken.)
    CardLook.reveal => (
      fill: over(tutor.correction.withValues(alpha: dark ? 0.18 : 0.10)),
      edge: tutor.correction,
      ink: scheme.onSurface,
    ),
    CardLook.struck => (
      fill: paper,
      edge: scheme.onSurfaceVariant.withValues(alpha: 0.8),
      ink: scheme.onSurfaceVariant,
    ),
  };
}

/// A word to put into the sentence, or an answer of a word or two: a pill.
///
/// It fills the box it is given. In the sentence ([inset] over 0) it is drawn
/// that much lower at its top and bottom edge than its box, which a finger
/// still finds. Its letters change their size with it ([style], over [move]).
/// Where it says another word than before, its letters turn into those of the
/// new one ([TurningWord]). With a [hand] it can be carried as well as tapped,
/// and is lifted while it is ([held]).
class AnswerPill extends StatefulWidget {
  const AnswerPill({
    super.key,
    required this.text,
    required this.style,
    required this.onTap,
    this.look = CardLook.offered,
    this.article,
    this.inset = 0,
    this.move = Duration.zero,
    this.ring,
    this.hand,
    this.held = false,
    this.typed = false,
    this.english,
    this.drawn,
  });

  final String text;
  final TextStyle style;
  final CardLook look;

  /// der, die or das: it has that article's colour, and keeps it.
  final String? article;
  final double inset;
  final Duration move;

  /// The ring of light leaving it once as this runs 0 → 1; null: none.
  final Animation<double>? ring;

  /// Null: it takes no taps, and can't be carried.
  final VoidCallback? onTap;

  /// It can be carried. (For as long as it is there, or never.)
  final InFinger? hand;

  /// It is in the learner's hand.
  final bool held;

  /// It was only written so far: in its first frame its letters stand there as they
  /// did. The pill comes round them sooner than the line leaves that they were written
  /// on: it is there before they pass over anything that can be read.
  final bool typed;

  /// Its English, small under it.
  final String? english;

  /// What stands on it instead of its letters, in their ink: [text] is what is
  /// read out then. (As they turn into those of a new [text], it draws them
  /// itself.)
  final Widget Function(Color ink)? drawn;

  /// Beside its word: among the answers, and in the sentence; there [snug]
  /// where two would else miss each other's line by a hair.
  static const padding = 20.0, seated = 14.0, snug = 10.0;

  /// A wrong word that stands under the sentence is this much smaller.
  static const struck = 0.86;

  /// How much shows of one that isn't in the running any more.
  static const dimmed = 0.42;

  @override
  State<AnswerPill> createState() => _AnswerPillState();
}

class _AnswerPillState extends State<AnswerPill> {
  bool _down = false;

  /// What it said, while its letters turn into those of its new word.
  String? _was;

  /// What was [AnswerPill.typed] is no pill yet; and it is just becoming one.
  bool? _bare;
  bool _comes = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bare != null) return;
    if (_bare = widget.typed && !context.reduceMotion) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _bare = false;
          _comes = true;
        });
      });
    }
  }

  @override
  void didUpdateWidget(AnswerPill old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text && !context.reduceMotion) _was = old.text;
  }

  void _press(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    if (down) HapticFeedback.selectionClick();
  }

  /// What finds the finger: a tap, or the whole of its way.
  Widget _touched(Widget child) {
    if (widget.hand case final hand?) {
      return Grip(hand: hand, onTap: widget.onTap, child: child);
    }
    return Listener(
      onPointerDown: widget.onTap == null ? null : (_) => _press(true),
      onPointerUp: (_) => _press(false),
      onPointerCancel: (_) => _press(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        excludeFromSemantics: true,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var look = exerciseLook(
      widget.look,
      scheme: context.colors,
      tutor: context.tutorColors,
      article: widget.look == CardLook.struck ? null : widget.article,
    );
    if (_bare!) {
      look = (
        fill: look.fill.withValues(alpha: 0),
        edge: look.edge.withValues(alpha: 0),
        ink: context.colors.onSurface,
      );
    }
    final struck = widget.look == CardLook.struck;
    final change = context.motion(
      _comes ? ExerciseTiming.leaves * 0.6 : AppMotion.standard,
    );
    final hint = widget.english;
    final words = AnimatedDefaultTextStyle(
      duration: widget.move,
      curve: AppMotion.settle,
      style: widget.style,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: look.ink),
        duration: change,
        curve: AppMotion.settle,
        builder: (context, ink, _) => switch (_was) {
          // (Its size may be on its way as well.)
          final was? => Transform.scale(
            scale:
                DefaultTextStyle.of(context).style.fontSize! /
                widget.style.fontSize!,
            child: TurningWord(
              key: ValueKey(widget.text),
              from: was,
              to: widget.text,
              style: widget.style,
              ink: ink!,
              onTurned: () => setState(() => _was = null),
            ),
          ),
          null when widget.drawn != null => widget.drawn!(ink!),
          null => Text(
            widget.text,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: ink,
              decoration: struck ? TextDecoration.lineThrough : null,
              decorationColor: ink,
              decorationThickness: 1.6,
            ),
          ),
        },
      ),
    );
    final pill = LayoutBuilder(
      builder: (context, constraints) {
        final radius = math.max(
          0.0,
          (constraints.maxHeight - 2 * widget.inset) / 2,
        );
        return AnimatedPadding(
          duration: widget.move,
          curve: AppMotion.settle,
          padding: EdgeInsets.symmetric(vertical: widget.inset),
          child: LightRing(
            progress: widget.ring ?? kAlwaysDismissedAnimation,
            color: context.tutorColors.success,
            radius: radius,
            child: _Lifted(
              held: widget.held,
              radius: radius,
              child: AnimatedContainer(
                duration: change,
                curve: AppMotion.settle,
                onEnd: !_comes ? null : () => setState(() => _comes = false),
                decoration: BoxDecoration(
                  color: look.fill,
                  borderRadius: BorderRadius.circular(radius),
                ),
                foregroundDecoration: ShapeDecoration(
                  shape: LookEdge.of(widget.look, look.edge, radius: radius),
                ),
                // (Its word is as wide as its box says, give or take a hair, and
                // while both are on their way.)
                // Letters roll on the pill, never past it.
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  clipBehavior: _was == null ? Clip.none : Clip.antiAlias,
                  child: Center(
                    child: OverflowBox(
                      maxWidth: double.infinity,
                      maxHeight: double.infinity,
                      child: hint == null
                          ? words
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                words,
                                Text(
                                  hint,
                                  maxLines: 1,
                                  style: context.text.bodySmall?.copyWith(
                                    height: 1.25,
                                    color: context.colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    return Semantics(
      container: true,
      button: true,
      enabled: widget.onTap != null,
      attributedLabel: switch (widget.english) {
        _ when struck => StruckWords.heard(widget.text),
        final en? => german(widget.text) + english(', $en'),
        null => german(widget.text.replaceAll('\u00A0', ' ')),
      },
      onTap: widget.onTap,
      excludeSemantics: true,
      child: _touched(
        AnimatedScale(
          scale: widget.held
              ? InHand.lift
              : _down
              ? 0.97
              : struck
              ? AnswerPill.struck
              : 1,
          duration: struck ? change : context.motion(AppMotion.quick),
          curve: struck ? AppMotion.settle : Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: widget.look == CardLook.dimmed ? AnswerPill.dimmed : 1,
            duration: change,
            curve: AppMotion.settle,
            child: pill,
          ),
        ),
      ),
    );
  }
}

/// The deeper shadow under a pill in the hand.
class _Lifted extends StatelessWidget {
  const _Lifted({
    required this.held,
    required this.radius,
    required this.child,
  });

  final bool held;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: held ? 1 : 0),
    duration: context.motion(AppMotion.quick),
    builder: (context, up, child) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: up == 0 ? null : StageColors.lifted(context.colors, up),
      ),
      child: child,
    ),
    child: child,
  );
}

/// Where the pills stand among the answers, from their zone's top left corner:
/// in as few rows as they need, each in the middle and all about as wide, so
/// none is left alone in the last one.
@immutable
class PillRows {
  const PillRows._(this.size, this.pills, this.height);

  /// Their words as large as they can be ([ExerciseMetrics.pillText], but not
  /// larger than [largest]): smaller only where they would be taller than
  /// [most] in all, or one wider than the zone; and two or three, where a
  /// little smaller they stand in one row. [least]: so wide each of them is,
  /// also with a single letter on it: never narrower than a finger.
  factory PillRows.of(
    List<String> texts, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    required double most,
    List<String?>? english,
    double largest = double.infinity,
    double least = ExerciseMetrics.touch,
  }) {
    late PillRows rows;
    if (texts.length <= 3) {
      for (final size in ExerciseMetrics.pillText) {
        if (size > largest || scaler.scale(size) < 16) continue;
        rows = PillRows._at(
          size,
          texts,
          text: text,
          scaler: scaler,
          width: width,
          english: english,
          least: least,
        );
        if (rows.pills.every((p) => p.top == 0 && p.left >= -0.5)) return rows;
      }
    }
    final sizes = ExerciseMetrics.withLarge(ExerciseMetrics.pillText, scaler);
    for (final size in sizes) {
      // (The least is never too large: a sentence is only smaller than that for a
      // word as wide as the paper, on a small phone.)
      if (size > largest && size != sizes.last) continue;
      rows = PillRows._at(
        size,
        texts,
        text: text,
        scaler: scaler,
        width: width,
        english: english,
        least: least,
      );
      final fits = rows.pills.every((p) => p.left >= -0.5);
      if (fits && rows.height <= most) break;
    }
    return rows;
  }

  factory PillRows._at(
    double size,
    List<String> texts, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    required double least,
    List<String?>? english,
  }) {
    // (The smaller ones stand closer.)
    final tight = size < ExerciseMetrics.pillText.first;
    final gap = tight ? Space.sm : ExerciseMetrics.between;
    Size measure(String s, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final style = ExerciseMetrics.answerStyle(text, size);
    var height = 0.0;
    final widths = <double>[];
    for (final (i, s) in texts.indexed) {
      final word = measure(s, style);
      var wide = word.width, high = word.height + Space.sm;
      if (english?[i] case final en?) {
        final small = measure(en, text.bodySmall!.copyWith(height: 1.25));
        wide = math.max(wide, small.width);
        high += small.height;
      }
      height = math.max(height, high);
      widths.add(
        math
            .max(
              least,
              wide + 2 * (tight ? AnswerPill.seated : AnswerPill.padding),
            )
            .ceilToDouble(),
      );
    }
    height = math
        .max(tight ? ExerciseMetrics.touch : ExerciseMetrics.pill, height)
        .ceilToDouble();

    List<List<int>> rowsIn(double room) {
      final rows = <List<int>>[[]];
      var line = 0.0;
      for (final (i, w) in widths.indexed) {
        if (rows.last.isNotEmpty && line + gap + w > room) {
          rows.add([]);
          line = 0;
        }
        line += (rows.last.isEmpty ? 0 : gap) + w;
        rows.last.add(i);
      }
      return rows;
    }

    var rows = rowsIn(width);
    if (rows.length > 1) {
      for (var room = width - 8; room > 0; room -= 8) {
        final narrower = rowsIn(room);
        if (narrower.length > rows.length) break;
        rows = narrower;
      }
    }
    final pills = List.filled(texts.length, Rect.zero);
    var top = 0.0;
    for (final row in rows) {
      final all =
          row.fold(0.0, (sum, i) => sum + widths[i]) + gap * (row.length - 1);
      var left = (width - all) / 2;
      for (final i in row) {
        pills[i] = Rect.fromLTWH(left, top, widths[i], height);
        left += widths[i] + gap;
      }
      top += height + gap;
    }
    return PillRows._(size, List.unmodifiable(pills), top - gap);
  }

  /// How big their words are.
  final double size;
  final List<Rect> pills;
  final double height;
}
