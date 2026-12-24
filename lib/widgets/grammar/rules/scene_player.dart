import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../grammar/scene.dart';
import '../../../theme/theme_context.dart';
import '../../spoken_language.dart';
import '../stage/stage_change.dart';
import '../stage/stage_layout.dart';
import '../stage/stage_painter.dart';
import '../stage/stage_pose.dart';
import '../stage/word_flight.dart';

/// A rule's scene, played by itself (2026-12-24): its first states one after
/// the other, at most [most], once; then it rests on the last. A tap on
/// whatever holds it plays it again ([ScenePlayerController.again]).
///
/// It is the stage's own drawing in small: the words travel, the letters roll,
/// the sign of each state draws itself ([StageChange]). Its room is that of
/// its largest state from the start. With reduce motion the last state stands
/// at once.
class ScenePlayer extends StatefulWidget {
  const ScenePlayer({
    super.key,
    required this.scene,
    this.rule,
    this.controller,
    this.most = 4,
  });

  final RuleScene scene;

  /// The rule's key, by which a line knows how it ends.
  final String? rule;
  final ScenePlayerController? controller;
  final int most;

  /// How long a state stands before the next one comes.
  static const holds = Duration(milliseconds: 1100);

  /// The sizes it tries, the largest first: the first at which every state
  /// has room on two lines.
  static const sizes = [24.0, 22.0, 20.0, 18.0, 16.0, 14.0];

  @override
  State<ScenePlayer> createState() => _ScenePlayerState();
}

/// Lets what holds a [ScenePlayer] play it again.
class ScenePlayerController {
  _ScenePlayerState? _player;

  void again() => _player?._again();
}

class _ScenePlayerState extends State<ScenePlayer>
    with SingleTickerProviderStateMixin {
  /// The whole run, in its own time: every change, and the rests between.
  late final _run = AnimationController(vsync: this);
  bool _begun = false;

  late List<SceneFrame> _frames;
  StageMeasure? _measure;
  StageLayout? _layout;
  Object? _laidFor;

  /// Each stretch of the run: what changes, from when, and for how long (ms).
  var _parts = <({StageChange change, int from, int takes})>[];

  @override
  void initState() {
    super.initState();
    widget.controller?._player = this;
    _read();
  }

  void _read() => _frames = [
    for (final frame in widget.scene.frames.take(math.max(1, widget.most)))
      frame.under(widget.rule),
  ];

  @override
  void didUpdateWidget(ScenePlayer old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._player == this) old.controller?._player = null;
      widget.controller?._player = this;
    }
    if (!identical(old.scene, widget.scene) || old.rule != widget.rule) {
      _read();
      _layout = null;
      _begun = false;
      _run.value = 0;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._player == this) widget.controller?._player = null;
    _run.dispose();
    super.dispose();
  }

  void _again() {
    if (context.reduceMotion || _parts.isEmpty) return;
    unawaited(_run.forward(from: 0));
  }

  void _lay(BuildContext context, double width) {
    final text = context.text, scaler = MediaQuery.textScalerOf(context);
    final key = (width, text, scaler);
    if (_layout != null && _laidFor == key) return;
    _laidFor = key;
    late StageMeasure measure;
    late StageLayout layout;
    for (final size in ScenePlayer.sizes) {
      measure = StageMeasure(
        style: text.titleMedium!.copyWith(fontSize: size, height: 1.35),
        scaler: scaler,
      );
      layout = FlightPlan.layOut(
        _frames,
        measure: measure,
        maxWidth: width,
        head: 0,
        pin: widget.scene.pin,
      );
      final lines = layout.frames
          .map((f) => f.words.last.line + 1)
          .reduce(math.max);
      if (lines <= 2 && layout.size.width <= width + 0.5) break;
    }
    _measure = measure;
    _layout = layout;

    // The run: the first state's sign, then each change, a rest after each.
    final hold = ScenePlayer.holds.inMilliseconds;
    final parts = <({StageChange change, int from, int takes})>[];
    var at = 0;
    for (final (i, frame) in layout.frames.indexed) {
      final change = StageChange(
        i == 0 ? null : layout.frames[i - 1],
        frame,
        measure,
      );
      final takes = change.duration.inMilliseconds;
      parts.add((change: change, from: at, takes: takes));
      at += takes + (i + 1 < layout.frames.length ? hold : 0);
    }
    _parts = parts;
    final was = _run.value;
    _run.duration = Duration(milliseconds: math.max(1, at));
    // (Laid out anew while it rests: it rests on.)
    if (was >= 1) _run.value = 1;
  }

  void _begin(BuildContext context) {
    if (_begun) return;
    _begun = true;
    if (context.reduceMotion) {
      _run.value = 1;
    } else {
      unawaited(_run.forward(from: 0));
    }
  }

  /// What is drawn at [t] of the run.
  StagePose _poseAt(double t) {
    final now = t * _run.duration!.inMilliseconds;
    var part = _parts.first;
    for (final p in _parts) {
      if (p.from <= now) part = p;
    }
    return part.change.poseAt(((now - part.from) / part.takes).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _lay(context, constraints.maxWidth);
      _begin(context);
      final layout = _layout!, measure = _measure!;
      final colors = StageColors.of(context);
      final tag = context.text.titleMedium!.copyWith(
        fontSize: math.min(15, 0.75 * measure.style.fontSize!),
        height: 1.2,
      );
      return Semantics(
        container: true,
        attributedLabel: german(_frames.last.text),
        excludeSemantics: true,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _run,
            builder: (context, _) => CustomPaint(
              size: Size(constraints.maxWidth, layout.size.height),
              painter: StagePainter(
                pose: _poseAt(_run.value),
                measure: measure,
                colors: colors,
                tag: tag,
              ),
            ),
          ),
        ),
      );
    },
  );
}
