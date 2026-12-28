import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../grammar/stage/stage_change.dart';
import '../grammar/stage/stage_layout.dart';
import '../grammar/stage/stage_painter.dart';
import '../grammar/stage/stage_timing.dart';
import 'exercise_metrics.dart';

/// A word whose letters turn into another's as soon as it is there, the way
/// they do on a rule's stage ([StageChange]): what both have stays, the rest
/// rolls over. Its box goes from the old word's width to the new one's as a
/// pill does that finds its place (2026-12-23).
class TurningWord extends StatefulWidget {
  const TurningWord({
    super.key,
    required this.from,
    required this.to,
    required this.style,
    required this.ink,
    required this.onTurned,
  });

  final String from, to;
  final TextStyle style;
  final Color ink;

  /// All its letters have come to rest.
  final VoidCallback onTurned;

  /// From when on the new word can be read.
  static final reads = ExerciseTiming.mends * _reads;
  static final _reads = StageTiming.lettersCame(
    StageTiming.lettersFrom(room: false, flight: false, air: false),
  );

  @override
  State<TurningWord> createState() => _TurningWordState();
}

class _TurningWordState extends State<TurningWord>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this);
  TextScaler? _scaler;
  late StageMeasure _measure;
  late StageChange _change;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler == _scaler) return;
    final begins = _scaler == null;
    _scaler = scaler;
    _lay();
    if (!begins) return;
    _t.duration = _change.duration;
    unawaited(
      _t.forward().then((_) {
        if (mounted) widget.onTurned();
      }),
    );
  }

  @override
  void didUpdateWidget(TurningWord old) {
    super.didUpdateWidget(old);
    if (old.style != widget.style) _lay();
  }

  void _lay() {
    _measure = StageMeasure(style: widget.style, scaler: _scaler!);
    PlacedFrame alone(String word) => PlacedFrame([
      PlacedWord(
        SceneWord('word', word),
        Offset.zero & Size(_measure.width(word), _measure.height),
        0,
      ),
    ], null);
    _change = StageChange(
      alone(widget.from),
      alone(widget.to),
      _measure,
      pace: ExerciseTiming.mends,
    );
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = StageColors.of(context).withInk(widget.ink);
    final from = _measure.width(widget.from), to = _measure.width(widget.to);
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final passed = _change.duration * _t.value;
        final p = (passed.inMicroseconds / ExerciseTiming.way.inMicroseconds)
            .clamp(0.0, 1.0);
        return CustomPaint(
          size: Size(
            lerpDouble(from, to, AppMotion.settle.transform(p))!,
            _measure.height,
          ),
          painter: StagePainter(
            pose: _change.poseAt(_t.value),
            measure: _measure,
            colors: colors,
            tag: widget.style,
          ),
        );
      },
    );
  }
}
