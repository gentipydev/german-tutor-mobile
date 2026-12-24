import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../grammar/case_board.dart';
import '../../../theme/theme_context.dart';
import '../../speech_bubble.dart';
import '../../spoken_language.dart';
import '../stage/stage_change.dart';
import '../stage/stage_layout.dart';
import '../stage/stage_painter.dart';
import '../stage/word_flight.dart';
import 'case_board_layout.dart';

/// Where everything of [WhoSeesWhomView] stands.
@immutable
class WhoLayout {
  const WhoLayout._({
    required this.size,
    required this.measure,
    required this.stage,
    required this.title,
    required this.sentence,
    required this.english,
    required this.styles,
  });

  factory WhoLayout.of({
    required double width,
    required TextTheme text,
    required TextScaler scaler,
    required bool help,
  }) {
    const pad = CaseBoardLayout.pad;
    final inner = width - 2 * pad, styles = CaseBoardStyles.of(text);
    double tall(String words, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: words, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: inner);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final frames = [
      for (final turned in const [false, true])
        WhoSeesWhom.frame(turned: turned),
    ];
    final (measure, stage) = CaseBoardLayout.sentenceOf(
      CaseBoardLayout.sizes.skip(1),
      text: text,
      scaler: scaler,
      lay: (measure) =>
          FlightPlan.layOut(frames, measure: measure, maxWidth: inner, head: 4),
    );
    final title = Rect.fromLTWH(
      pad,
      pad,
      inner,
      tall(WhoSeesWhom.title, styles.reason),
    );
    final sentence = Rect.fromLTWH(
      pad,
      title.bottom + 6,
      inner,
      stage.size.height,
    );
    final english = Rect.fromLTWH(
      pad,
      sentence.bottom + (help ? 2 : 0),
      inner,
      help
          ? [for (final f in frames) tall(f.en, styles.english)]
                .reduce(math.max)
          : 0,
    );
    return WhoLayout._(
      size: Size(width, (english.bottom + pad - 4).ceilToDouble()),
      measure: measure,
      stage: stage,
      title: title,
      sentence: sentence,
      english: english,
      styles: styles,
    );
  }

  final Size size;
  final StageMeasure measure;

  /// The sentence, and the same with its two letters changed.
  final StageLayout stage;
  final Rect title, sentence, english;
  final CaseBoardStyles styles;
}

/// What the endings are for (2026-12-24, at A2): "Der Hund sieht den Mann." A
/// tap, and only two letters change their places: "Den Hund sieht der Mann."
/// Every word stays where it was, the arrow turns round, and now the man looks.
class WhoSeesWhomView extends StatefulWidget {
  const WhoSeesWhomView({super.key, required this.layout, required this.help});

  final WhoLayout layout;
  final bool help;

  /// From the tap to the sentence with its line.
  static const takes = Duration(milliseconds: 1400);

  @override
  State<WhoSeesWhomView> createState() => _WhoSeesWhomViewState();
}

class _WhoSeesWhomViewState extends State<WhoSeesWhomView>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: WhoSeesWhomView.takes,
    value: 1,
  );
  bool _turned = false;
  late StageChange _change = _still();

  PlacedFrame get _frame => widget.layout.stage.frames[_turned ? 1 : 0];
  StageChange _still() => StageChange(null, _frame, widget.layout.measure);

  @override
  void didUpdateWidget(WhoSeesWhomView old) {
    super.didUpdateWidget(old);
    if (!identical(old.layout, widget.layout)) {
      _change = _still();
      _run.value = 1;
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  void _turn() {
    HapticFeedback.selectionClick();
    final from = _change.caughtAt(_run.value);
    setState(() {
      _turned = !_turned;
      _change = StageChange(from, _frame, widget.layout.measure);
    });
    if (context.reduceMotion) {
      _run.value = 1;
    } else {
      unawaited(_run.forward(from: 0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout, scheme = context.colors;
    final frame = WhoSeesWhom.frame(turned: _turned);
    final de = german('${WhoSeesWhom.title} ${frame.text}');
    return Semantics(
      container: true,
      button: true,
      liveRegion: true,
      attributedLabel: widget.help ? de + english(' ${frame.en}') : de,
      onTap: _turn,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _turn,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.05),
              SpeechBubble.fillFor(scheme),
            ),
            borderRadius: BorderRadius.circular(CaseBoardLayout.radius),
          ),
          child: SizedBox.fromSize(
            size: layout.size,
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: layout.title,
                  child: Text(
                    WhoSeesWhom.title,
                    style: layout.styles.reason.copyWith(color: scheme.primary),
                  ),
                ),
                Positioned.fromRect(
                  rect: layout.sentence,
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _run,
                      builder: (context, _) => CustomPaint(
                        painter: StagePainter(
                          pose: _change.poseAt(_run.value),
                          measure: layout.measure,
                          colors: StageColors.of(context),
                          tag: layout.styles.noun,
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.help)
                  Positioned.fromRect(
                    rect: layout.english,
                    child: Text(
                      frame.en,
                      style: layout.styles.english.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
