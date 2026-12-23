import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../grammar/place.dart';
import '../../../grammar/scene.dart' show LineEnd;
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../stage/stage_painter.dart';
import '../stage/stage_timing.dart';
import 'place_scene.dart';

/// What a picture of Wohin oder wo? shows at one moment.
@immutable
class PlacePose {
  const PlacePose({
    required this.x,
    this.sign = PlaceCase.none,
    this.drawn = 0,
    this.fromLeft = true,
    this.inside = 0,
    this.seen = 1,
    this.held = 0,
  });

  /// Where the thing is on its way ([PlaceScene.rail]).
  final double x;

  /// The line over it, and how much of it is drawn (0–1): into the place and
  /// ending in an arrow, or to and fro inside it and ending in a point.
  final PlaceCase sign;
  final double drawn;

  /// Which side it came in from.
  final bool fromLeft;

  /// How far the place has it (0–1): its room is fuller then.
  final double inside;

  /// How much of the thing shows (it is back where it began).
  final double seen;

  /// How far it is in the learner's hand (0–1): a little larger.
  final double held;

  /// Standing still, with what happened said by its line: over the edge, or
  /// inside. That tells the two apart where nothing moves.
  factory PlacePose.said(PlaceScene scene, PlaceWay way, {double drawn = 1}) =>
      switch (way) {
        PlaceWay.into => PlacePose(
          x: scene.rest,
          sign: PlaceCase.accusative,
          drawn: drawn,
          inside: 1,
        ),
        PlaceWay.inside => PlacePose(
          x: scene.rest + scene.sway,
          sign: PlaceCase.dative,
          drawn: drawn,
          inside: 1,
        ),
      };

  /// How far a thing at [x] is in the place: half of it as its middle is over
  /// the edge, all of it a few steps on.
  static double insideAt(PlaceScene scene, double x) {
    double step(double t) {
      final u = t.clamp(0.0, 1.0);
      return u * u * (3 - 2 * u);
    }

    final left = step((x - scene.from) / _soft + 0.5);
    return switch (scene.to) {
      final to? => math.min(left, step((to - x) / _soft + 0.5)),
      null => left,
    };
  }

  static const _soft = 10.0;
}

/// Draws a place, the part of it that is meant, the thing on its way, and the
/// line that says what happens: all of [pose].
class PlacePainter extends CustomPainter {
  PlacePainter({
    required this.scene,
    required this.thing,
    required this.pose,
    required this.color,
    this.whole = false,
  }) : super(repaint: pose);

  final PlaceScene scene;
  final PlaceThing thing;
  final ValueListenable<PlacePose> pose;

  /// The lines' colour: the accent.
  final Color color;

  /// All of the thing's way shows ([PlaceScene.wholeOf]); else the place and
  /// the last steps to it ([PlaceScene.windowOf]).
  final bool whole;

  /// What shows of the scene's room on a picture of [size].
  Rect windowOn(Size size) => whole
      ? scene.wholeOf(thing)
      : scene.windowOf(thing, size.width / size.height);

  /// The room the place fills: this much of the accent, and with the thing in
  /// it.
  static const empty = 0.06, taken = 0.13;

  /// A thing behind a place shows this much.
  static const behind = 0.36;

  /// How thick a line is on the screen, whatever the picture's size.
  static const stroke = 1.6;

  /// Where the scene's points are on a picture of [size].
  static Matrix4 placed(Rect window, Size size) {
    final scale = math.min(
      size.width / window.width,
      size.height / window.height,
    );
    return Matrix4.identity()
      ..translateByDouble(
        (size.width - window.width * scale) / 2,
        (size.height - window.height * scale) / 2,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-window.left, -window.top, 0, 1);
  }

  /// One point of the scene is this many on a picture of [size].
  static double scaleOf(Rect window, Size size) =>
      math.min(size.width / window.width, size.height / window.height);

  @override
  void paint(Canvas canvas, Size size) {
    final now = pose.value;
    if (size.isEmpty) return;
    final window = windowOn(size);
    final scale = scaleOf(window, size);
    final place = placed(window, size);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas
      ..save()
      // (The floor goes on past what the picture shows.)
      ..clipRect(Offset.zero & size)
      ..transform(place.storage)
      ..drawLine(
        const Offset(14, PlaceScene.floor),
        const Offset(328, PlaceScene.floor),
        Paint()
          ..strokeWidth = line.strokeWidth
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.35),
      )
      ..drawPath(
        scene.zone,
        Paint()
          ..color = color.withValues(
            alpha: empty + (taken - empty) * now.inside,
          ),
      );
    if (scene.hides) {
      // (Behind the place it is still there, pale; beside it as clear as ever.)
      canvas
        ..save()
        ..clipPath(
          Path.combine(
            PathOperation.difference,
            Path()..addRect(window.inflate(40)),
            scene.zone,
          ),
        );
      _thing(canvas, now, line, 1);
      canvas
        ..restore()
        ..save()
        ..clipPath(scene.zone);
      _thing(canvas, now, line, behind);
      canvas.restore();
    }
    for (final part in scene.strokes) {
      canvas.drawPath(part, line);
    }
    if (!scene.hides) _thing(canvas, now, line, 1);
    canvas.restore();
    if (now.sign == PlaceCase.none || now.drawn <= 0) return;
    // (On the screen's own points: its arrow is as large in a small picture.)
    StagePainter.paintLine(canvas, (
      path: scene
          .signOf(now.sign, thing, fromLeft: now.fromLeft)
          .transform(place.storage),
      drawn: now.drawn,
      opacity: 1,
      end: now.sign == PlaceCase.accusative ? LineEnd.arrow : LineEnd.point,
      back: false,
    ), color);
  }

  void _thing(Canvas canvas, PlacePose now, Paint line, double shown) {
    final seen = now.seen * shown;
    if (seen <= 0) return;
    final drawing = ThingDrawing.of(thing);
    final foot = scene.footOf(thing, now.x);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: color.a * seen);
    final grown = 1 + 0.04 * now.held;
    canvas
      ..save()
      ..translate(foot.dx, foot.dy)
      ..scale(grown);
    for (final part in drawing.still) {
      canvas.drawPath(part, paint);
    }
    if (drawing.rolls) {
      final middle = drawing.height / 2;
      canvas
        ..translate(0, -middle)
        ..rotate(PlaceScene.turnAt(now.x))
        ..translate(0, middle);
      for (final part in drawing.spin) {
        canvas.drawPath(part, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlacePainter old) =>
      !identical(old.scene, scene) ||
      old.thing != thing ||
      old.color != color ||
      old.whole != whole ||
      !identical(old.pose, pose);
}

/// A picture of Wohin oder wo?, as large as its box lets it be. [whole]: all
/// of the scene's room, with the way a thing can be carried along; else what a
/// small picture needs of it.
class PlacePictureView extends StatelessWidget {
  const PlacePictureView({
    super.key,
    required this.scene,
    required this.thing,
    required this.pose,
    this.whole = false,
  });

  final PlaceScene scene;
  final PlaceThing thing;
  final ValueListenable<PlacePose> pose;
  final bool whole;

  /// How tall a whole picture of [thing] in [scene] is that is [width] wide.
  static double heightOf(double width, PlaceScene scene, PlaceThing thing) {
    final whole = scene.wholeOf(thing);
    return width * whole.height / whole.width;
  }

  /// A small picture is about this much wider than tall.
  static const small = 1.7, wide = 2.3;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: PlacePainter(
        scene: scene,
        thing: thing,
        pose: pose,
        color: context.colors.primary,
        whole: whole,
      ),
      size: Size.infinite,
    ),
  );
}

/// Plays what happens in the small pictures: over the edge in one, to and fro
/// inside in the other. **They take turns, never both at once.** One alone
/// plays again and again.
///
/// Once it is [told], or where nothing shall move ([still]), each stands with
/// its line: the arrow over the edge, the point inside.
class PlaceTurns {
  PlaceTurns({
    required TickerProvider vsync,
    required this.scene,
    required List<PlaceWay> ways,
  }) : _ways = ways,
       _loop = AnimationController(vsync: vsync),
       _tell = AnimationController(vsync: vsync, duration: StageTiming.sign) {
    for (final way in ways) {
      _poses[way] = ValueNotifier(_restOf(way));
    }
    _loop
      ..duration = _all
      ..addListener(_played);
    _tell.addListener(_said);
  }

  final PlaceScene scene;
  final List<PlaceWay> _ways;
  final AnimationController _loop, _tell;
  final _poses = <PlaceWay, ValueNotifier<PlacePose>>{};

  /// Over the edge; a breath; to and fro; a breath.
  static const goes = Duration(milliseconds: 1300);
  static const sways = Duration(milliseconds: 1500);
  static const breath = Duration(milliseconds: 300);

  /// One alone waits longer before it comes again; and how long it takes a
  /// thing to be gone, and to be back where it began.
  static const waits = Duration(milliseconds: 800);
  static const _blink = Duration(milliseconds: 180);

  /// Where a thing has got to by the time its page is answered, it goes to its
  /// last place from there.
  final _from = <PlaceWay, PlacePose>{};

  bool get _both => _ways.length > 1;

  Duration get _all => _both
      ? goes + breath + sways + breath
      : _ways.single == PlaceWay.into
      ? goes + waits
      : sways + breath;

  ValueListenable<PlacePose> poseOf(PlaceWay way) => _poses[way]!;

  /// Whether it has said what happens in each.
  bool get told => _tell.value > 0 || _tell.isAnimating;

  /// They play, from the start.
  void play() {
    if (told) return;
    unawaited(_loop.repeat());
  }

  /// They stop where they are, and each says what happened in it; at once
  /// where nothing shall move ([now]).
  void tell({bool now = false}) {
    if (told) return;
    for (final way in _ways) {
      _from[way] = _poses[way]!.value;
    }
    _loop.stop();
    if (now) {
      _tell.value = 1;
    } else {
      unawaited(_tell.forward());
    }
  }

  /// Nothing moves: each stands with its line from the start.
  void still() => tell(now: true);

  PlacePose _restOf(PlaceWay way) => switch (way) {
    PlaceWay.into => PlacePose(x: scene.near),
    PlaceWay.inside => PlacePose(x: scene.rest - scene.sway, inside: 1),
  };

  static double _smooth(double t) => t * t * (3 - 2 * t);

  void _played() {
    final at = _all * _loop.value;
    for (final way in _ways) {
      _poses[way]!.value = switch (way) {
        PlaceWay.into => _into(at),
        PlaceWay.inside => _inside(_both ? at - goes - breath : at),
      };
    }
  }

  /// It rolls in, rests there while the other one has its turn, and is back at
  /// its start as its own comes again.
  PlacePose _into(Duration at) {
    final t = at.inMicroseconds / goes.inMicroseconds;
    final x = scene.near + (scene.rest - scene.near) * _smooth(math.min(1, t));
    final left = (_all - at).inMicroseconds / _blink.inMicroseconds;
    // (The first time it is there already.)
    final again = (_loop.lastElapsedDuration ?? Duration.zero) >= _all;
    final back = again ? at.inMicroseconds / _blink.inMicroseconds : 1.0;
    return PlacePose(
      x: x,
      inside: PlacePose.insideAt(scene, x),
      seen: math.min(left, back).clamp(0.0, 1.0),
    );
  }

  /// To and fro about its place, once.
  PlacePose _inside(Duration at) {
    final t = (at.inMicroseconds / sways.inMicroseconds).clamp(0.0, 1.0);
    return PlacePose(
      x: scene.rest - scene.sway * math.cos(2 * math.pi * t),
      inside: 1,
    );
  }

  void _said() {
    final t = _tell.value;
    for (final way in _ways) {
      final to = PlacePose.said(scene, way), from = _from[way] ?? to;
      final moved = AppMotion.settle.transform(math.min(1, t / 0.6));
      _poses[way]!.value = PlacePose(
        x: from.x + (to.x - from.x) * moved,
        sign: to.sign,
        drawn: t,
        inside: from.inside + (1 - from.inside) * moved,
        seen: from.seen + (1 - from.seen) * moved,
      );
    }
  }

  void dispose() {
    _loop.dispose();
    _tell.dispose();
    for (final pose in _poses.values) {
      pose.dispose();
    }
  }
}
