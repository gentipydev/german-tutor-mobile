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
class ProgressDots extends StatelessWidget {
  const ProgressDots({
    super.key,
    required this.marks,
    this.wrap,
    this.onTap,
    this.labelOf,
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

  /// Between two dots, whatever their marks.
  static const gap = 9.0;

  /// Where a page's row of dots sits: its centre this far under the top of
  /// the safe area, on every page that has one: the middle of the top row
  /// (the placement check's ×).
  static const centreY = OrbSize.minTapTarget / 2;

  @override
  Widget build(BuildContext context) {
    final wrap = this.wrap;
    final onTap = this.onTap;
    Widget dot(int i, StepMark mark) => wrap == null
        ? ProgressDot(mark: mark)
        : wrap(i, ProgressDot(mark: mark));
    if (onTap == null) {
      return ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          children: [for (final (i, mark) in marks.indexed) dot(i, mark)],
        ),
      );
    }
    return Row(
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
            onTap: () => onTap(i),
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => onTap(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: gap / 2,
                  vertical: (OrbSize.minTapTarget - ProgressDot.size) / 2,
                ),
                child: dot(i, mark),
              ),
            ),
          ),
      ],
    );
  }
}
