import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'spoken_language.dart';

/// Where one step of a short run of questions stands.
enum StepMark {
  /// Still to come: a faint dot.
  waiting,

  /// Being asked now: a short pill, stretched out of the dot.
  current,

  /// Answered: a filled dot.
  done,
}

/// One step of a short run of questions ([ProgressDots]): a faint dot
/// waiting, a short pill while it's being asked, a fuller dot once answered.
/// No right or wrong in it: only where the learner is. No outline either
/// (rings until 2026-12-14): only how full it is.
class ProgressDot extends StatelessWidget {
  const ProgressDot({super.key, required this.mark});

  final StepMark mark;

  /// A dot's diameter, and the pill's length.
  static const size = 7.0;
  static const pill = 18.0;

  static const _change = Duration(milliseconds: 480);

  /// How full each is (the accent's alpha).
  static double fullness(StepMark mark) => switch (mark) {
    StepMark.waiting => 0.2,
    StepMark.current => 0.85,
    StepMark.done => 0.5,
  };

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion(_change),
    curve: AppMotion.settle,
    width: mark == StepMark.current ? pill : size,
    height: size,
    decoration: BoxDecoration(
      color: context.colors.primary.withValues(alpha: fullness(mark)),
      borderRadius: BorderRadius.circular(size / 2),
    ),
  );
}

/// Where the learner is in a short run of questions: the app's one progress
/// language (2026-12-12), shared by onboarding's questions and the placement
/// check's cards, at the same place at the top of the page.
///
/// The steps of [marks] in a row, [gap] apart. As one is answered and the
/// next is asked, its pill draws in while the next one's stretches out, at
/// the same time and on one curve, so the pill slides on and no other dot
/// moves. With reduce motion every change is instant.
///
/// **Tappable** ([onTap], a training's steps): each dot is a way to its
/// step, its tap area the dot and half the gap on each side, the row's whole
/// height, so the areas meet and fill the pill with nothing dead between
/// them. A long run of steps that wouldn't fit the room it is given (15 steps
/// beside a page's "×" on a 375 pt phone) draws its dots closer, down to
/// [leastGap] (2026-12-18). After the dots, [end]: a small flag for where the
/// run ends (a training's Fertig, once reached), its own tap area a finger
/// wide.
///
/// Where the steps are pages that follow a finger ([at], 2026-12-27), the pill
/// goes with them: half a page over, it is half way to the next dot.
class ProgressDots extends StatelessWidget {
  const ProgressDots({
    super.key,
    required this.marks,
    this.wrap,
    this.onTap,
    this.labelOf,
    this.at,
    this.left = StepMark.done,
    this.end,
    this.onEnd,
    this.endLabel = 'Fertig',
    this.enabled = true,
  });

  final List<StepMark> marks;

  /// Puts something around each dot (how it comes in, or goes); null:
  /// nothing.
  final Widget Function(int i, Widget dot)? wrap;

  /// A dot tapped (a training's steps, 2026-12-16): the whole height of the
  /// row and half the gap on each side are its; null: the dots only show.
  final ValueChanged<int>? onTap;

  /// What a tappable dot is called for a screen reader ("Schritt 3 von 9").
  final String Function(int i)? labelOf;

  /// Where the pages of the tappable dots stand, in steps (1.3: a third of the
  /// way from the second to the third); null: the pill moves by itself as
  /// [marks] change.
  final ValueListenable<double>? at;

  /// With [at]: what the current step's dot is once the pill has left it.
  final StepMark left;

  /// The end mark after the tappable dots (a training's Fertig, 2026-12-18):
  /// [StepMark.current] while the end is the page shown, else
  /// [StepMark.done]; null: none (not reached yet).
  final StepMark? end;

  /// The end mark tapped; null: it only shows.
  final VoidCallback? onEnd;

  /// What the end mark is called for a screen reader.
  final String endLabel;

  /// Tappable dots that take no tap for now (something open over the page,
  /// a word's plate): drawn just as they are, so nothing moves, and out of
  /// a screen reader's way.
  final bool enabled;

  /// Between two dots, whatever their marks.
  static const gap = 9.0;

  /// The closest tappable dots come, where a long run needs the room.
  static const leastGap = 4.0;

  /// The end mark's tap area, and its flag.
  static const endWidth = 44.0;
  static const flag = 13.0;

  /// Where a page's row of dots sits: its centre this far under the top of
  /// the safe area, on every page that has one: the middle of the top row
  /// (the placement check's ×).
  static const centreY = OrbSize.minTapTarget / 2;

  /// The end mark's key (tests, and the training's own use).
  static const endKey = ValueKey('progress-end');

  /// Where each of [marks] stands in a row of dots that only shows, from its top
  /// left corner.
  static List<Rect> placesOf(List<StepMark> marks) {
    final places = <Rect>[];
    var left = 0.0;
    for (final mark in marks) {
      final wide = mark == StepMark.current
          ? ProgressDot.pill
          : ProgressDot.size;
      places.add(Rect.fromLTWH(left, 0, wide, ProgressDot.size));
      left += wide + gap;
    }
    return places;
  }

  /// The gap for [count] tappable dots in [room] (the end mark's included
  /// when [withEnd]): [gap], or less where they wouldn't fit, never under
  /// [leastGap]. As wide as their widest moment (one of them the pill), so
  /// the dots keep their places as the pill moves on.
  static double gapFor(int count, double room, {bool withEnd = false}) {
    if (count == 0 || !room.isFinite) return gap;
    final dots = (count - 1) * ProgressDot.size + ProgressDot.pill;
    final free = room - dots - (withEnd ? endWidth : 0);
    return (free / count).clamp(leastGap, gap).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final wrap = this.wrap;
    final onTap = this.onTap;
    Widget dot(int i, StepMark mark, [double? share]) {
      final Widget dot = share == null
          ? ProgressDot(mark: mark)
          : _PillShare(
              share: share,
              mark: mark == StepMark.current ? left : mark,
            );
      return wrap == null ? dot : wrap(i, dot);
    }

    if (onTap == null) {
      return ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          children: [for (final (i, mark) in marks.indexed) dot(i, mark)],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final between = gapFor(
          marks.length,
          constraints.maxWidth,
          withEnd: end != null,
        );
        final tap = enabled ? onTap : null;
        Widget row([double Function(int i)? shareOf]) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, mark) in marks.indexed)
              Semantics(
                button: true,
                selected: mark == StepMark.current,
                attributedLabel: german(
                  [
                    labelOf?.call(i) ?? '${i + 1}',
                    switch (mark) {
                      StepMark.done => 'erledigt',
                      StepMark.current => 'jetzt',
                      StepMark.waiting => 'offen',
                    },
                  ].join(', '),
                ),
                onTap: tap == null ? null : () => tap(i),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: tap == null ? null : () => tap(i),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: between / 2,
                      vertical: (OrbSize.minTapTarget - ProgressDot.size) / 2,
                    ),
                    child: dot(i, mark, shareOf?.call(i)),
                  ),
                ),
              ),
            // (Nothing, and no room, until the end is reached: then it comes
            // in, the dots making way on the one settling curve.)
            AnimatedSize(
              duration: context.motion(ProgressDot._change),
              curve: AppMotion.settle,
              child: switch (end) {
                final mark? => _EndMark(
                  key: endKey,
                  mark: mark,
                  label: endLabel,
                  onTap: enabled ? onEnd : null,
                ),
                null => const SizedBox(height: OrbSize.minTapTarget),
              },
            ),
          ],
        );
        return ExcludeSemantics(
          excluding: !enabled,
          child: switch (at) {
            final at? => _PillFollows(
              at: at,
              count: marks.length,
              builder: (context, shareOf) => row(shareOf),
            ),
            null => row(),
          },
        );
      },
    );
  }
}

/// A dot with its [share] of the pill (1: all of it), and without it as [mark].
class _PillShare extends StatelessWidget {
  const _PillShare({required this.share, required this.mark});

  final double share;
  final StepMark mark;

  @override
  Widget build(BuildContext context) => Container(
    width: lerpDouble(ProgressDot.size, ProgressDot.pill, share),
    height: ProgressDot.size,
    decoration: BoxDecoration(
      color: context.colors.primary.withValues(
        alpha: lerpDouble(
          ProgressDot.fullness(mark),
          ProgressDot.fullness(StepMark.current),
          share,
        ),
      ),
      borderRadius: BorderRadius.circular(ProgressDot.size / 2),
    ),
  );
}

/// Says how much of the pill each dot has while the pages stand [at] somewhere
/// between two of them. Where they jump far (a dot that is tapped), it slides
/// over by itself.
class _PillFollows extends StatefulWidget {
  const _PillFollows({
    required this.at,
    required this.count,
    required this.builder,
  });

  final ValueListenable<double> at;
  final int count;
  final Widget Function(BuildContext context, double Function(int i) shareOf)
  builder;

  @override
  State<_PillFollows> createState() => _PillFollowsState();
}

class _PillFollowsState extends State<_PillFollows>
    with SingleTickerProviderStateMixin {
  late final _slides = AnimationController(
    vsync: this,
    duration: ProgressDot._change,
    value: 1,
  )..addListener(() => setState(() {}));
  late double _at = widget.at.value;

  /// The shares it slides from.
  List<double> _from = const [];

  @override
  void initState() {
    super.initState();
    widget.at.addListener(_moved);
  }

  @override
  void didUpdateWidget(_PillFollows old) {
    super.didUpdateWidget(old);
    if (old.at == widget.at) return;
    old.at.removeListener(_moved);
    widget.at.addListener(_moved);
    _at = widget.at.value;
  }

  @override
  void dispose() {
    widget.at.removeListener(_moved);
    _slides.dispose();
    super.dispose();
  }

  void _moved() {
    final to = widget.at.value;
    if ((to - _at).abs() > 1 && !context.reduceMotion) {
      _from = [for (var i = 0; i < widget.count; i++) _shareOf(i)];
      _at = to;
      unawaited(_slides.forward(from: 0));
    } else {
      setState(() => _at = to);
    }
  }

  double _near(int i) => (1 - (i - _at).abs()).clamp(0.0, 1.0);

  double _shareOf(int i) {
    final t = AppMotion.settle.transform(_slides.value);
    return t >= 1 || i >= _from.length
        ? _near(i)
        : _from[i] + (_near(i) - _from[i]) * t;
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shareOf);
}

/// Where a training's run of steps ends (Fertig): a small flag after the
/// dots, as full as a dot of its mark; it fades in as it comes.
class _EndMark extends StatelessWidget {
  const _EndMark({
    super.key,
    required this.mark,
    required this.label,
    this.onTap,
  });

  final StepMark mark;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final current = mark == StepMark.current;
    return Semantics(
      button: true,
      selected: current,
      enabled: onTap != null,
      attributedLabel: german(current ? '$label, jetzt' : label),
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: SizedBox(
          width: ProgressDots.endWidth,
          height: OrbSize.minTapTarget,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: context.motion(ProgressDot._change),
              curve: AppMotion.settle,
              builder: (context, shown, child) =>
                  Opacity(opacity: shown, child: child),
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(
                  end: context.colors.primary.withValues(
                    alpha: ProgressDot.fullness(mark),
                  ),
                ),
                duration: context.motion(ProgressDot._change),
                curve: AppMotion.settle,
                builder: (context, ink, _) => Icon(
                  Icons.flag_rounded,
                  size: ProgressDots.flag,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
