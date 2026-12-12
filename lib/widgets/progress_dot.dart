import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// Where one step of a short run of questions stands.
enum StepMark {
  /// Still to come: a hairline ring.
  waiting,

  /// Being asked now: a short filled pill, stretched out of the dot.
  current,

  /// Answered: a filled dot.
  done,
}

/// One step of a short run of questions, in the app's one progress language
/// (2026-12-12), shared by onboarding's questions and the placement check's
/// cards, at the same place at the top of the page: a hairline ring waiting,
/// a short pill for the one being asked (it stretches out of the dot with a
/// little give), a filled dot once answered. No right or wrong in it: only
/// where the learner is.
///
/// It takes [width] (room for the pill) by [size], whatever its mark, so a
/// row of them never moves; the pill is centred in it. As a step is
/// answered its pill snaps back into a dot with a little pop ([_popScale]);
/// with reduce motion every change is instant.
class ProgressDot extends StatefulWidget {
  const ProgressDot({super.key, required this.mark});

  final StepMark mark;

  /// A dot's diameter, and the pill's length.
  static const size = 7.0;
  static const pill = 18.0;

  /// Its room: the pill's length.
  static const width = pill;

  /// Centre to centre, in a row.
  static const step = 16.0;

  static const _change = Duration(milliseconds: 320);
  static const _popTime = Duration(milliseconds: 380);
  static const _popScale = 1.45;

  @override
  State<ProgressDot> createState() => _ProgressDotState();
}

class _ProgressDotState extends State<ProgressDot>
    with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: ProgressDot._popTime,
  );
  late final _popScale = _pop.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: ProgressDot._popScale,
        ).chain(CurveTween(curve: AppMotion.curveEnter)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: ProgressDot._popScale,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 65,
      ),
    ]),
  );

  @override
  void didUpdateWidget(ProgressDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mark == StepMark.done &&
        oldWidget.mark != StepMark.done &&
        !context.reduceMotion) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = ProgressDot.size;
    final mark = widget.mark;
    final accent = context.colors.primary;
    final (fill, edge) = switch (mark) {
      StepMark.waiting => (
        accent.withValues(alpha: 0),
        accent.withValues(alpha: 0.32),
      ),
      StepMark.current => (
        accent.withValues(alpha: 0.85),
        accent.withValues(alpha: 0),
      ),
      StepMark.done => (
        accent.withValues(alpha: 0.5),
        accent.withValues(alpha: 0),
      ),
    };
    final long = mark == StepMark.current ? ProgressDot.pill : size;
    return SizedBox(
      width: ProgressDot.width,
      height: size,
      child: Center(
        child: ScaleTransition(
          scale: _popScale,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: long),
            duration: context.motion(ProgressDot._change),
            // A little give as it stretches, none as it shrinks back.
            curve: mark == StepMark.current
                ? Curves.easeOutBack
                : AppMotion.curve,
            builder: (context, length, child) => SizedBox(
              width: length.clamp(size, ProgressDot.pill + 2),
              height: size,
              child: child,
            ),
            child: AnimatedContainer(
              duration: context.motion(ProgressDot._change),
              curve: AppMotion.curve,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(size / 2),
                border: Border.all(color: edge, width: 1.1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of [ProgressDot]s, one per step of [marks], centred, [ProgressDot.step]
/// apart.
class ProgressDots extends StatelessWidget {
  const ProgressDots({super.key, required this.marks});

  final List<StepMark> marks;

  /// Where a page's row of dots sits: its centre this far under the top of
  /// the safe area, on every page that has one.
  static const centreY = 22.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: ProgressDot.width + (marks.length - 1) * ProgressDot.step,
        height: ProgressDot.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, mark) in marks.indexed)
              Positioned(
                left: i * ProgressDot.step,
                top: 0,
                child: ProgressDot(mark: mark),
              ),
          ],
        ),
      ),
    );
  }
}
