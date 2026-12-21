import 'package:flutter/material.dart';

import '../../../grammar/scene.dart';
import '../../notebook/notebook_parts.dart';
import '../../spoken_language.dart';
import 'stage_layout.dart';
import 'stage_painter.dart';
import 'stage_pose.dart';

/// A finished sentence in which its rule shows itself as [sign] runs from 0 to
/// 1: a line from one word to another, an ending that lights, "2" under the
/// verb. Without a [show] the sentence simply stands.
class SignedSentence extends StatelessWidget {
  const SignedSentence({
    super.key,
    required this.text,
    required this.show,
    required this.sign,
    required this.style,
  });

  final String text;
  final RuleShow? show;
  final Animation<double> sign;
  final TextStyle style;

  /// Under each line, for what hangs there (it grows with the text).
  static const _below = 15.0;

  @override
  Widget build(BuildContext context) {
    final show = this.show;
    if (show == null) return GermanText(text, style: style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final measure = StageMeasure(
          style: style,
          scaler: MediaQuery.textScalerOf(context),
        );
        final layout = StageLayout.of(
          [SceneFrame.of(text, show: show)],
          measure: measure,
          maxWidth: constraints.maxWidth,
          below: switch (show.sign) {
            RuleSign.light || RuleSign.article => 2,
            _ => _below,
          },
        );
        final colors = StageColors.of(context);
        return Semantics(
          attributedLabel: german(text),
          child: ExcludeSemantics(
            child: AnimatedBuilder(
              animation: sign,
              builder: (context, _) => CustomPaint(
                size: layout.size,
                painter: StagePainter(
                  pose: StagePose.between(
                    null,
                    layout.frames.single,
                    sign.value,
                    measure,
                  ),
                  measure: measure,
                  colors: colors,
                  tag: Theme.of(context).textTheme.labelMedium!
                      .copyWith(height: 1.2),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
