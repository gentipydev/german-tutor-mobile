import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../grammar/place.dart';
import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'place/place_picture.dart';
import 'place/place_scene.dart';
import 'place_view.dart';
import 'stage/stage_change.dart';
import 'stage/stage_painter.dart';
import 'stage/stage_timing.dart';

/// Wohin oder wo?, the picture to play with (2026-12-23): the learner moves the
/// thing, and the sentence under the picture says what that does to the
/// article. **The case follows the edge, not the movement.**
///
/// Outside, three dots stand where the article will be. As the thing's middle
/// comes over the edge the article is the accusative, and a line with an arrow
/// is drawn over the edge. Moved on inside, it is the dative, and the line ends
/// in a point ([PlaceWalk]). The sentence shows the same sign from its
/// preposition to its article, and under the paper stands why.
///
/// The thing follows the finger along its way; thrown, it goes on to where it
/// was thrown. A tap moves it by itself: in, to and fro, out again. Nothing is
/// judged here, and the way on is there from the start. With reduce motion each
/// state is there at once; dragging still works.
class PlacePlayView extends StatefulWidget {
  const PlacePlayView({
    super.key,
    required this.step,
    required this.help,
    required this.cues,
    this.rule,
  });

  /// The exercise whose picture and sentences it shows.
  final PlaceStep step;
  final bool help;
  final StepCues cues;

  /// The grammar rule: how the line in the sentence ends.
  final String? rule;

  static String taskOf(PlaceThing thing) =>
      'Beweg ${thing.moved}. Was passiert mit dem Artikel?';
  static String taskEnOf(PlaceThing thing) =>
      'Move ${thing.movedEn}. What happens to the article?';

  /// What the picture says to a screen reader: it is a button that moves the
  /// thing.
  static String says(PlaceThing thing) => 'Beweg ${thing.moved}';

  @override
  State<PlacePlayView> createState() => _PlacePlayViewState();
}

class _PlacePlayViewState extends State<PlacePlayView>
    with TickerProviderStateMixin {
  late final _scene = PlaceScene.of(widget.step.place, widget.step.relation)!;
  late final PlaceWalk _walk = _scene.walk();
  late final _pose = ValueNotifier(const PlacePose(x: PlaceScene.start));

  /// Where the thing is while it moves by itself, or was thrown.
  late final AnimationController _x = AnimationController.unbounded(
    vsync: this,
    value: PlaceScene.start,
  )..addListener(() => _moveTo(_x.value));

  /// The picture's line draws itself; the thing is in the hand; the place has
  /// it; the sentence changes; the page comes in.
  late final _line = AnimationController(
    vsync: this,
    duration: StageTiming.draw,
  )..addListener(_shows);
  late final _hold = AnimationController(vsync: this, duration: AppMotion.quick)
    ..addListener(_shows);
  late final _has = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
  )..addListener(_shows);
  late final _t = AnimationController(vsync: this, value: 1);
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(1));
  final _scroll = ScrollController();
  bool _begun = false;

  /// What the picture's line says; the last one, while it leaves.
  PlaceCase _sign = PlaceCase.none;

  /// Where the thing was as the finger came down; and whether the place has it.
  double _taken = PlaceScene.start;
  bool _within = false;

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late PlaceLines _lines;
  late StageChange _change;
  late PageZones _zones;
  late double _picture, _scale;

  /// The sentence that stands, or is on its way: with the thing outside, over
  /// the edge, inside.
  int get _frame => _walk.now.index;

  PlaceSentence? get _said => switch (_walk.now.way) {
    final way? => widget.step.sentenceOf(way),
    null => null,
  };

  RuleShow? _showOf(PlaceWay way) =>
      widget.step.sentenceOf(way).show?.under(widget.rule);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(PlacePlayView old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.stands) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    for (final c in [_x, _line, _hold, _has, _t, _in]) {
      c.dispose();
    }
    _pose.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- The thing ---------------------------------------------------------------

  void _shows() => _pose.value = PlacePose(
    x: _walk.at,
    sign: _sign,
    drawn: _line.value,
    fromLeft: _walk.cameFromLeft,
    inside: _has.value,
    held: _hold.value,
  );

  /// The thing is at [x] of its way.
  void _moveTo(double x) {
    final changed = _walk.move(x.clamp(_scene.least, _scene.most));
    final reduce = context.reduceMotion;
    if (_walk.inside != _within) {
      _within = _walk.inside;
      if (reduce) {
        _has.value = _within ? 1 : 0;
      } else {
        unawaited(_within ? _has.forward() : _has.reverse());
      }
    }
    if (changed) _turned(reduce);
    _shows();
  }

  /// The article has changed: the picture's line says why, and the sentence
  /// follows.
  void _turned(bool reduce) {
    InHand.felt();
    final now = _walk.now;
    if (now == PlaceCase.none) {
      reduce
          ? _line.value = 0
          : unawaited(_line.animateBack(0, duration: AppMotion.quick));
    } else {
      _sign = now;
      reduce ? _line.value = 1 : unawaited(_line.forward(from: 0));
    }
    final frames = _lines.layout.frames;
    setState(() {
      _change = StageChange(
        reduce ? null : _change.caughtAt(_t.value),
        frames[_frame],
        _lines.measure,
      );
    });
    if (reduce) {
      _t.value = 1;
    } else {
      _t.duration = _change.duration;
      unawaited(_t.forward(from: 0));
    }
  }

  /// It goes to [to] by itself: on the app's spring with [speed] where it was
  /// thrown, else in its own time.
  void _roll(double to, {double? speed}) {
    if (context.reduceMotion) {
      _x.stop();
      _moveTo(to);
      return _walk.rest();
    }
    _x.value = _walk.at;
    final way = (to - _walk.at).abs();
    final run = speed == null
        ? _x.animateTo(
            to,
            duration: Duration(
              milliseconds: (way * 6).clamp(500, 1300).round(),
            ),
            curve: Curves.easeInOut,
          )
        : _x.animateWith(
            SpringSimulation(
              TileBody.spring,
              _walk.at,
              to,
              speed,
              tolerance: const Tolerance(distance: 0.05, velocity: 2),
              snapToEnd: true,
            ),
          );
    unawaited(
      run.then((_) {
        if (mounted) _walk.rest();
      }),
    );
  }

  /// A tap: in, then to and fro, then out again.
  void _tap() {
    unawaited(_hold.reverse());
    final rest = _scene.rest, sway = _scene.sway;
    _roll(switch (_walk.now) {
      _ when !_walk.inside => rest,
      PlaceCase.dative => PlaceScene.start,
      _ => _walk.at > rest ? rest - sway : rest + sway,
    });
  }

  late final _hand = InFinger(
    onTake: () {
      _x.stop();
      _taken = _walk.at;
      InHand.felt();
      if (!context.reduceMotion) unawaited(_hold.forward());
    },
    onMove: (way) => _moveTo(_taken + way.dx / _scale),
    onLet: (speed) {
      unawaited(_hold.reverse());
      final thrown = (speed?.dx ?? 0) / _scale;
      if (thrown.abs() * _scale < InHand.flick) return _walk.rest();
      // Thrown: on to the next place in that direction.
      final stops = [
        PlaceScene.start,
        _scene.rest,
        if (_scene.to case final to?) math.min(_scene.most, to + 44),
      ];
      final at = _walk.at;
      final next = thrown > 0
          ? stops.where((s) => s > at + 4).firstOrNull
          : stops.where((s) => s < at - 4).lastOrNull;
      next == null ? _walk.rest() : _roll(next, speed: thrown);
    },
  );

  // ---- The page ----------------------------------------------------------------

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler)) return _zones;
    final first = _laidFor == null;
    _laidFor = (room, scaler);
    final text = context.text;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    final step = widget.step;
    _lines = PlaceLines.of(
      [
        PlaceLines.frameOf(step, null),
        for (final way in PlaceWay.values)
          PlaceLines.frameOf(step, way, rule: widget.rule),
      ],
      text: text,
      scaler: scaler,
      width: inner,
    );
    // (Where it stands now: a phone that is turned changes nothing of that.)
    _change = StageChange(null, _lines.layout.frames[_frame], _lines.measure);
    if (!first) _t.value = 1;
    // The picture has the paper's width; where the room is low, less of it.
    _picture = math
        .min(
          PlacePictureView.heightOf(width, _scene, step.thing),
          math.max(96.0, room.free * 0.4),
        )
        .ceilToDouble();
    _scale = PlacePainter.scaleOf(
      _scene.wholeOf(step.thing),
      Size(width, _picture),
    );
    double meaning(PlaceWay way) => Meaning.heightOf(
      widget.help ? step.sentenceOf(way).en : '',
      text: text,
      scaler: scaler,
      width: inner,
    );
    final paper =
        (_over +
                _picture +
                _lines.layout.size.height +
                PlaceWay.values.map(meaning).reduce(math.max) +
                SentencePaper.bottom)
            .ceilToDouble();
    return _zones = PageZones.of(
      room,
      paper: paper,
      middle: PageZones.inReach,
      reason: PlaceWay.values
          .map(
            (way) => PageReason.heightOf(
              show: _showOf(way),
              help: widget.help,
              text: text,
              scaler: scaler,
              width: inner,
            ),
          )
          .reduce(math.max),
    );
  }

  /// Between the paper's upper edge and its picture.
  static const _over = 6.0;

  /// The way whose words stand under the paper: the one that is, or was last.
  PlaceWay get _told => _sign.way ?? PlaceWay.into;

  @override
  Widget build(BuildContext context) => ExercisePage(
    task: PlacePlayView.taskOf(widget.step.thing),
    taskEn: PlacePlayView.taskEnOf(widget.step.thing),
    help: widget.help,
    // (Nothing is asked: what stands under the paper may stand from the start.)
    answered: true,
    verdicts: const [],
    zones: _lay,
    scroll: _scroll,
    paper: _paper,
    reason: PageReason.says(_showOf(_told), null)
        ? PageReason(
            shown: _walk.now != PlaceCase.none,
            help: widget.help,
            show: _showOf(_told),
          )
        : null,
    foot: PageFoot(step: FootStep.next, onNext: widget.cues.onNext),
  );

  Widget _paper(BuildContext context, PageZones zones) {
    final step = widget.step;
    final colors = StageColors.of(context);
    final tag = context.text.labelMedium!.copyWith(height: 1.2);
    final said = _said;
    final text = _lines.layout.frames[_frame].words
        .map((w) => w.text)
        .join(' ');
    return RiseIn(
      progress: _in,
      index: 0,
      count: 1,
      child: PagePaper(
        child: Padding(
          padding: const EdgeInsets.only(
            top: _over,
            bottom: SentencePaper.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                button: true,
                attributedLabel: german(PlacePlayView.says(step.thing)),
                onTap: _tap,
                excludeSemantics: true,
                child: Grip(
                  key: const ValueKey('place-play'),
                  hand: _hand,
                  onTap: _tap,
                  child: SizedBox(
                    height: _picture,
                    child: PlacePictureView(
                      scene: _scene,
                      thing: step.thing,
                      pose: _pose,
                      whole: true,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ExerciseMetrics.inset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      container: true,
                      liveRegion: true,
                      attributedLabel: german(text),
                      excludeSemantics: true,
                      child: AnimatedBuilder(
                        animation: _t,
                        builder: (context, _) => CustomPaint(
                          size: Size.fromHeight(_lines.layout.size.height),
                          painter: StagePainter(
                            pose: _change.poseAt(_t.value),
                            measure: _lines.measure,
                            colors: colors,
                            tag: tag,
                          ),
                        ),
                      ),
                    ),
                    if (widget.help)
                      ExcludeSemantics(
                        excluding: said == null,
                        child: AnimatedOpacity(
                          opacity: said == null ? 0 : 1,
                          duration: context.motion(ExerciseTiming.words),
                          child: Meaning(step.sentenceOf(_told).en),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
