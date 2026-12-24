/// The drawings of Wohin oder wo? (2026-12-23): five things and five places,
/// our own, in the style of the topic words' drawings (thin strokes with round
/// caps, as SVG path data that `SvgPath` reads).
///
/// Every place stands in one [PlaceScene.box], on one floor. For each part of
/// it that a preposition can mean ([PlaceSite.parts]) it has what the rule
/// needs: an edge that can be crossed, the room behind it ([PlaceScene.zone]),
/// and the way a thing takes into it and on ([PlaceScene.rail]).
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../../grammar/place.dart';
import '../../topics/svg_path.dart';

/// A thing that moves: its strokes from its foot, the middle of its lower
/// edge (up is negative).
class ThingDrawing {
  ThingDrawing._(List<String> still, {List<String> spin = const []})
    : still = [for (final s in still) SvgPath.parse(s)],
      spin = [for (final s in spin) SvgPath.parse(s)];

  /// What always stands upright; and what turns as it rolls.
  final List<Path> still, spin;

  /// How tall it is, and how wide.
  late final Rect bounds = [
    ...still,
    ...spin,
  ].map((p) => p.getBounds()).reduce((a, b) => a.expandToInclude(b));

  double get height => -bounds.top;

  static ThingDrawing of(PlaceThing thing) => _things[thing]!;

  /// It rolls: what [spin] holds turns with its way.
  bool get rolls => spin.isNotEmpty;

  static final _things = <PlaceThing, ThingDrawing>{
    PlaceThing.ball: ThingDrawing._(
      ['O 0 -14 14'],
      spin: [
        'M-14 -14 C-6 -21 6 -21 14 -14',
        'M-9.5 -24.3 C-4 -17 4 -17 9.5 -24.3',
      ],
    ),
    PlaceThing.cat: ThingDrawing._([
      'M-13 -15 C-8 -18.5 2 -18 6.5 -15.5 C8.5 -13 9 -10 9 -7 L9 0',
      'M9 -7 C4 -5 -6 -5 -11 -7.5 L-11 0',
      'M-11 -7.5 C-13.5 -9.5 -14 -13 -13 -15 C-18 -16 -19.5 -21 -17 -25.5',
      'O 11 -20 5.6',
      'M7.4 -24.2 L7 -29.5 L11 -25.6 M12.6 -25.4 L16 -29 L15.9 -22.9',
      'M12.6 -20.4 L12.7 -20.4',
    ]),
    PlaceThing.child: ThingDrawing._([
      'O 0 -28.4 7',
      'M-7.8 0 V-11.3 A7.8 7.8 0 0 1 7.8 -11.3 V0',
      'M0 -7 V0',
    ]),
    PlaceThing.mouse: ThingDrawing._([
      'M-11 0 C-11.5 -9 -3 -12.5 4 -10 C8.5 -8.5 11.5 -4.5 13.5 -1.5 '
          'C14 -0.6 13.4 0 12.4 0 Z',
      'O 2.6 -10.4 3.3',
      'M8 -5 L8.1 -5',
      'M-11 -1.2 C-15 -1.2 -17 -4.5 -21 -3',
    ]),
    PlaceThing.bird: ThingDrawing._([
      'M-11 -6.5 C-8 -12.5 1 -14.5 6.5 -12.5 C11 -10.8 11.6 -5.6 8 -3.4 '
          'C3 -0.6 -6 -1.6 -11 -6.5 Z',
      'M10.4 -9.6 L15.2 -8 L10.6 -6.4',
      'M-5 -11 C-7 -18 -3 -23.5 3.5 -24 C3.6 -19 2.6 -15 0.5 -12.6',
      'M-11 -6.5 L-17.5 -7.2 M-10.2 -5.2 L-16.5 -3.2',
      'M6.6 -9.6 L6.7 -9.6',
    ]),
  };
}

/// One part of a place, as a picture: the place's strokes, the room that is
/// meant, and the way a thing takes there.
class PlaceScene {
  PlaceScene._({
    required List<String> strokes,
    required String zone,
    required this.rail,
    required this.from,
    this.to,
    required this.rest,
    required this.sway,
    this.flown = false,
    this.hides = false,
  }) : strokes = [for (final s in strokes) SvgPath.parse(s)],
       zone = SvgPath.parse(zone);

  /// The room every scene is drawn in, and its floor.
  static const box = Size(342, 160);
  static const floor = 140.0;

  /// Where a thing waits outside, along its way.
  static const start = 52.0;

  /// In a small picture it waits nearer to the place: this far before it is
  /// inside.
  static const _steps = 54.0;
  double get near => from - _steps;

  /// The place and the room that is meant, together.
  late final Rect bounds = [
    ...strokes,
    zone,
  ].map((p) => p.getBounds()).reduce((a, b) => a.expandToInclude(b));

  /// How high the picture of [thing] here reaches: the place, the thing where
  /// it waits, and the lines that say what happens, which are over it.
  double _topOf(PlaceThing thing, double waits) => [
    bounds.top,
    footOf(thing, waits).dy - ThingDrawing.of(thing).height,
    for (final sign in const [PlaceCase.accusative, PlaceCase.dative])
      signOf(sign, thing).getBounds().top,
  ].reduce(math.min);

  /// What a small picture shows, [aspect] times as wide as it is tall: the
  /// place, the last steps of [thing]'s way to it, and no more paper than that
  /// needs, in the picture's middle.
  Rect windowOf(PlaceThing thing, double aspect) {
    final left = near + ThingDrawing.of(thing).bounds.left - 12;
    final right = bounds.right + 12;
    const bottom = floor + 8;
    final top = _topOf(thing, near) - 10;
    var width = right - left, height = bottom - top;
    if (width / height > aspect) {
      height = width / aspect;
    } else {
      width = height * aspect;
    }
    return Rect.fromCenter(
      center: Offset((left + right) / 2, (top + bottom) / 2),
      width: width,
      height: height,
    );
  }

  /// What the picture to play with shows: all of the way, and as much over the
  /// floor as [thing] needs here.
  Rect wholeOf(PlaceThing thing) => Rect.fromLTRB(
    0,
    math.max(0, _topOf(thing, start) - 12),
    box.width,
    floor + 10,
  );

  /// A thing that flies stays this far over the ground, where its way is on it.
  static const _wing = 22.0;

  final List<Path> strokes;

  /// The part of the place that is meant.
  final Path zone;

  /// Where a thing's foot is along its way, from left to right; [flown]: its
  /// middle, on a line through the air.
  final List<Offset> rail;
  final bool flown;

  /// It is inside from here on, and up to [to] where it can leave on the far
  /// side.
  final double from;
  final double? to;

  /// Its place inside, and how far it moves to and fro about it.
  final double rest, sway;

  /// The place stands in front of the thing: behind it the thing shows pale.
  final bool hides;

  /// The ends of the way.
  double get least => rail.first.dx;
  double get most => rail.last.dx;

  /// A walk along it, from where a thing waits.
  PlaceWalk walk() => PlaceWalk(from: from, to: to, at: start);

  /// Where [thing]'s foot is at [x] of its way.
  Offset footOf(PlaceThing thing, double x) {
    final at = _on(x);
    final drawing = ThingDrawing.of(thing);
    if (flown) return at.translate(0, drawing.height / 2);
    final lifted = thing == PlaceThing.bird && !_stands;
    return lifted ? at.translate(0, -_wing) : at;
  }

  /// Whether a thing stands on something there (a table's top): a bird sits
  /// down on it.
  bool get _stands => rail.any((p) => p.dy < floor - 1);

  Offset _on(double x) {
    if (x <= least) return rail.first;
    for (var i = 1; i < rail.length; i++) {
      final a = rail[i - 1], b = rail[i];
      if (x <= b.dx) {
        return b.dx - a.dx < 0.01
            ? b
            : Offset.lerp(a, b, (x - a.dx) / (b.dx - a.dx))!;
      }
    }
    return rail.last;
  }

  /// How far [thing] has turned at [x], where it rolls.
  static double turnAt(double x) => x / 14;

  /// The line that says what happens: over the edge and into the place, ending
  /// in an arrow ([PlaceCase.accusative]); or to and fro inside it, ending in a
  /// point ([PlaceCase.dative]). Over the thing, [fromLeft] or from the far
  /// side.
  Path signOf(PlaceCase now, PlaceThing thing, {bool fromLeft = true}) {
    final tall = ThingDrawing.of(thing).height;
    Offset over(double x, double more) {
      final foot = footOf(thing, x.clamp(least, most));
      return Offset(x, math.max(7, foot.dy - tall - more));
    }

    if (now == PlaceCase.dative) {
      final a = over(rest - sway, 12), b = over(rest + sway, 12);
      return Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(
          a.dx + sway * 0.45,
          a.dy + 8,
          b.dx - sway * 0.45,
          b.dy + 8,
          b.dx,
          b.dy,
        );
    }
    final edge = fromLeft ? from - 10 : to! + 10;
    final way = fromLeft ? 1.0 : -1.0;
    final a = over(edge - 40 * way, 4), b = over(edge + 48 * way, 4);
    // (It comes down a little as it arrives: an arrow that lies flat points
    // nowhere.)
    final end = Offset(b.dx, b.dy + 6);
    final top = math.min(a.dy, end.dy) - 16;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(
        a.dx + 28 * way,
        math.max(4, top),
        end.dx - 24 * way,
        math.max(4, top),
        end.dx,
        end.dy,
      );
  }

  /// The picture of [place]'s part [relation]; null: it has none
  /// ([PlaceSite.parts]).
  static PlaceScene? of(PlaceSite place, PlaceRelation relation) =>
      _scenes[(place, relation)];

  static List<Offset> _ground([double to = 318]) => [
    const Offset(24, floor),
    Offset(to, floor),
  ];

  static List<Offset> _air(double y) => [Offset(24, y), Offset(318, y)];

  /// From the floor at [from] in a bow over ([overX], [overY]) down onto [top]
  /// at [lands], and on along it to [end].
  static List<Offset> _onto({
    required double from,
    required double overX,
    required double overY,
    required double lands,
    required double top,
    required double end,
  }) => [
    const Offset(24, floor),
    for (var i = 0; i <= 14; i++)
      () {
        final t = i / 14, u = 1 - t;
        return Offset(
          from * u * u + 2 * overX * t * u + lands * t * t,
          floor * u * u + 2 * overY * t * u + top * t * t,
        );
      }(),
    Offset(end, top),
  ];

  static const _table = [
    'M140 60 H292 V54 H140 Z',
    'M154 60 V140 M278 60 V140',
  ];
  static const _cupboard = ['R 170 54 100 86 3', 'M166 54 H274'];
  static const _cupboardShut = [
    ..._cupboard,
    'M220 54 V140',
    'M214 94 V102 M226 94 V102',
  ];
  static const _cupboardOpen = [
    ..._cupboard,
    'M170 58 L156 65 V134 L170 140',
    'M270 58 L284 65 V134 L270 140',
    'M170 78 H270',
  ];
  static const _roof = 'M140 92 L220 50 L300 92';
  static const _houseShut = [
    _roof,
    'M152 86 V140 M288 86 V140',
    'M208 140 V112 H232 V140',
    'R 166 102 22 18 2',
    'R 252 102 22 18 2',
  ];
  static const _houseOpen = [
    _roof,
    'M152 86 V102 M288 86 V140',
    'M152 102 H158',
    'R 250 100 22 18 2',
    'M261 100 V118 M250 109 H272',
  ];
  static const _garden = [
    'M150 140 V106 M147 106 H153',
    'M150 112 L134 106 V128 L150 134',
    'M256 120 H298 M256 132 H298',
    'M262 140 V112 L265 107 L268 112 V140 M276 140 V112 L279 107 L282 112 '
        'V140 M290 140 V112 L293 107 L296 112 V140',
    'M246 140 V107',
    'O 246 90 17',
    'M168 140 V129',
    'O 168 125 3.6',
  ];
  static const _kitchen = [
    'M150 88 V40 H296 V140',
    'M150 88 H157',
    'R 240 104 44 36 3',
    'R 246 116 32 18 2',
    'M248 110 H252 M258 110 H262',
    'M250 104 V94 H274 V104 M247 94 H277 M262 94 V91 M250 97 H246 M274 97 H278',
    'M256 85 C254 82 258 80 256 77 M268 85 C266 82 270 80 268 77',
    'M196 40 V54 M186 63 C186 51 206 51 206 63 Z',
  ];

  static final _scenes = <(PlaceSite, PlaceRelation), PlaceScene>{
    (PlaceSite.table, PlaceRelation.under): PlaceScene._(
      strokes: _table,
      zone: 'R 152 62 128 78 6',
      rail: _ground(),
      from: 162,
      to: 270,
      rest: 216,
      sway: 30,
    ),
    (PlaceSite.table, PlaceRelation.on): PlaceScene._(
      strokes: _table,
      zone: 'R 144 8 144 46 6',
      rail: _onto(
        from: 104,
        overX: 128,
        overY: 20,
        lands: 158,
        top: 54,
        end: 276,
      ),
      from: 152,
      rest: 216,
      sway: 30,
    ),
    (PlaceSite.table, PlaceRelation.over): PlaceScene._(
      strokes: _table,
      zone: 'R 144 4 144 40 8',
      rail: _air(26),
      flown: true,
      from: 154,
      to: 278,
      rest: 216,
      sway: 30,
    ),
    (PlaceSite.cupboard, PlaceRelation.inside): PlaceScene._(
      strokes: _cupboardOpen,
      zone: 'R 173 81 94 56 3',
      rail: _ground(254),
      from: 181,
      rest: 220,
      sway: 20,
    ),
    (PlaceSite.cupboard, PlaceRelation.on): PlaceScene._(
      strokes: _cupboardShut,
      zone: 'R 170 6 100 48 6',
      rail: _onto(
        from: 130,
        overX: 152,
        overY: 8,
        lands: 184,
        top: 54,
        end: 258,
      ),
      from: 178,
      rest: 222,
      sway: 22,
    ),
    (PlaceSite.cupboard, PlaceRelation.behind): PlaceScene._(
      strokes: _cupboardShut,
      zone: 'R 170 54 100 86 3',
      rail: _ground(),
      hides: true,
      from: 180,
      to: 260,
      rest: 220,
      sway: 22,
    ),
    (PlaceSite.house, PlaceRelation.inside): PlaceScene._(
      strokes: _houseOpen,
      zone: 'R 155 89 130 51 3',
      rail: _ground(268),
      from: 164,
      rest: 212,
      sway: 28,
    ),
    (PlaceSite.house, PlaceRelation.over): PlaceScene._(
      strokes: _houseShut,
      zone: 'R 146 4 148 36 8',
      rail: _air(22),
      flown: true,
      from: 156,
      to: 284,
      rest: 220,
      sway: 34,
    ),
    (PlaceSite.house, PlaceRelation.behind): PlaceScene._(
      strokes: _houseShut,
      zone: 'M152 140 V86 L220 50 L288 86 V140 Z',
      rail: _ground(),
      hides: true,
      from: 162,
      to: 278,
      rest: 220,
      sway: 30,
    ),
    (PlaceSite.garden, PlaceRelation.inside): PlaceScene._(
      strokes: _garden,
      zone: 'R 153 66 144 74 8',
      rail: _ground(226),
      from: 162,
      rest: 196,
      sway: 18,
    ),
    (PlaceSite.garden, PlaceRelation.over): PlaceScene._(
      strokes: _garden,
      zone: 'R 148 6 150 44 8',
      rail: _air(28),
      flown: true,
      from: 158,
      to: 288,
      rest: 222,
      sway: 34,
    ),
    (PlaceSite.kitchen, PlaceRelation.inside): PlaceScene._(
      strokes: _kitchen,
      zone: 'R 153 43 140 97 4',
      rail: _ground(222),
      from: 162,
      rest: 194,
      sway: 18,
    ),
  };
}
