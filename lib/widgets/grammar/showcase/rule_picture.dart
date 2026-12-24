import 'dart:math' as math;
import 'dart:ui' show PathMetric, lerpDouble;

import 'package:flutter/widgets.dart';

import '../../../grammar/showcase.dart';
import '../../topics/svg_path.dart';
import '../stage/laid_text.dart';
import '../stage/stage_timing.dart';
import 'drawings.g.dart';

/// The line drawings of the things a rule's sentences are about, on a grid of
/// 24, each its strokes in the order they are drawn.
abstract final class ShowcaseDrawings {
  static const grid = 24.0;

  static Iterable<String> get names => showcaseDrawings.keys;

  /// The strokes of [name]; none for one it doesn't know.
  static List<Path> strokes(String name) => _strokes.putIfAbsent(
    name,
    () => [
      for (final s in showcaseDrawings[name] ?? const <String>[])
        SvgPath.parse(s),
    ],
  );

  static final _strokes = <String, List<Path>>{};
}

/// What the sentence means, as a line drawing (2026-12-23): it takes the place
/// of a translation. It goes from its value for state [from] to the one for
/// [to] as [progress] runs with the press; a new drawing draws itself, stroke
/// by stroke, while the word that names it lands.
///
/// Who or what is meant has the full line, and where it has a body a soft
/// fill; everything else is there too, a little paler. So one sees all of it
/// and still knows at once who is meant, also without colour.
class RulePicturePainter extends CustomPainter {
  RulePicturePainter({
    required this.picture,
    required this.from,
    required this.to,
    required this.progress,
    required this.accent,
    required this.paper,
    required this.style,
  }) : super(repaint: progress);

  final RulePicture picture;
  final int from, to;
  final Animation<double> progress;
  final Color accent, paper;

  /// The letters in a picture: its family.
  final TextStyle style;

  static const box = Size(280, 108);
  static const line = 1.8;

  /// How strong what isn't meant is drawn, the name of a day that isn't, and
  /// the fill of who or what is.
  static const pale = 0.7, paleName = 0.88, fill = 0.36;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / box.width, size.height / box.height);
    canvas
      ..save()
      ..translate(
        (size.width - box.width * scale) / 2,
        (size.height - box.height * scale) / 2,
      )
      ..scale(scale);
    final pen = _Pen(canvas, accent, paper, style);
    final p = from == to ? 1.0 : progress.value;
    switch (picture) {
      case final WhoPicture w:
        _who(pen, w, p);
      case final CastPicture c:
        _cast(pen, c, p);
      case final GiftPicture g:
        _gift(pen, g, p);
      case final DayPicture d:
        _day(pen, d, p);
      case final ClockPicture c:
        _clock(pen, c, p);
      case final SizePicture s:
        _size(pen, s, p);
      case final CountPicture c:
        _count(pen, c, p);
      case final FacePicture f:
        _face(pen, f, p);
      case final PlacePicture at:
        _place(pen, at, p);
      case final PairPicture pair:
        _pair(pen, pair, p);
      case final ThingPicture t:
        _thing(pen, t, p);
    }
    canvas.restore();
  }

  bool get _still => from == to;

  /// How far it is through its part of the press ([a] to [b]).
  double _way(double p, [double a = 0.1, double b = 0.44]) =>
      _still ? 1 : StageTiming.smooth((p - a) / (b - a));

  /// How far something is on that is or isn't in the one state and the other.
  double _on(bool Function(int state) isOn, double q) =>
      lerpDouble(isOn(from) ? 1 : 0, isOn(to) ? 1 : 0, q)!;

  // ---- People ------------------------------------------------------------------

  void _who(_Pen pen, WhoPicture who, double p) {
    const x = [42.0, 112.0, 150.0, 214.0, 250.0];
    final q = _way(p);
    for (var i = 0; i < x.length; i++) {
      pen.person(x[i], on: _on((s) => who.meant[s].contains(i), q));
    }
    // Who is speaking has the bubble, and in it stands the word.
    final widest = who.says.map((w) => pen.widthOf(w, 14)).reduce(math.max);
    final wide = math.max(34.0, widest + 20);
    pen.bubble(62, wide);
    final was = who.says[from], now = who.says[to];
    final at = Offset(62 + wide / 2 - 7.5, 25.5);
    if (was != now) {
      pen.word(was, at, 14, opacity: 1 - _way(p, 0, 0.12));
      pen.word(now, at, 14, opacity: _way(p, 0.2, 0.36));
    } else {
      pen.word(now, at, 14);
    }
    // Two together get a bow.
    for (final (a, b) in const [(0, 1), (1, 2), (3, 4)]) {
      final on = _on((s) {
        final m = who.meant[s];
        return m.length == 2 && m[0] == a && m[1] == b;
      }, q);
      if (on <= 0) continue;
      pen.stroke(
        Path()
          ..moveTo(x[a], 98)
          ..relativeQuadraticBezierTo(0, 8, 8, 8)
          ..lineTo(x[b] - 8, 106)
          ..relativeQuadraticBezierTo(8, 0, 8, -8),
        opacity: on,
      );
    }
  }

  void _cast(_Pen pen, CastPicture cast, double p) {
    final q = _way(p);
    double on(int i) => _on((s) => cast.meant[s].contains(i), q);
    pen
      ..person(50, on: on(0))
      ..person(104, on: on(1), hair: true)
      ..person(166, on: on(2))
      ..bubble(186, 34)
      ..word('ich', const Offset(195, 25.5), 14)
      ..area(
        Path()..addRect(const Rect.fromLTRB(226.3, 64.2, 253.7, 72)),
        on(3),
      )
      ..drawing(
        'table',
        const Offset(240, 71),
        1.95,
        opacity: lerpDouble(pale, 1, on(3))!,
      );
  }

  void _gift(_Pen pen, GiftPicture gift, double p) {
    const x = [70.0, 140.0, 208.0], y = [13.0, 16.0, 34.0];
    const tall = [1.08, 1.02, 0.72];
    final q = _way(p);
    for (var i = 0; i < 3; i++) {
      pen.person(
        x[i],
        scale: tall[i],
        hair: i == 1,
        on: _on((s) => gift.to[s] == i, q),
      );
    }
    final a = gift.to[from], b = gift.to[to];
    final hop = _still ? 0.0 : 7 * math.sin(math.pi * q);
    pen.drawing(
      'gift',
      Offset(lerpDouble(x[a], x[b], q)!, lerpDouble(y[a], y[b], q)! - hop),
      1.05,
    );
  }

  void _size(_Pen pen, SizePicture size, double p) {
    final q = _way(p, 0.1, 0.6);
    for (final (i, x) in const [112.0, 162.0, 212.0].indexed) {
      final tall = lerpDouble(size.heights[from][i], size.heights[to][i], q)!;
      if (tall < 0.02) continue;
      pen.person(
        x,
        scale: tall * 0.98,
        hair: i == 0,
        on: i == 0 ? 1 : 0,
        shows: tall.clamp(0.0, 1.0),
      );
    }
  }

  // ---- Time --------------------------------------------------------------------

  void _day(_Pen pen, DayPicture day, double p) {
    const x = [90.0, 190.0];
    pen.stroke(
      Path()
        ..moveTo(50, 70)
        ..lineTo(230, 70),
      opacity: pale,
    );
    final q = _way(p);
    for (final (i, name) in DayPicture.names.indexed) {
      pen.stroke(
        Path()
          ..moveTo(x[i], 64)
          ..lineTo(x[i], 76),
        opacity: pale,
      );
      final meant = day.day[q < 0.5 ? from : to] == i;
      pen.word(
        name,
        Offset(x[i], 95),
        15,
        bold: meant,
        opacity: meant ? 1 : paleName,
      );
    }
    final a = day.day[from], b = day.day[to];
    final at = lerpDouble(x[a], x[b], q)!;
    final hop = a == b ? 0.0 : 8 * math.sin(math.pi * q);
    pen.canvas
      ..save()
      ..translate(at, 36 - hop)
      ..rotate((at - x[0]) * 0.9 * math.pi / 180);
    final sun = Path()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 12));
    pen
      ..solid(sun, Color.alphaBlend(accent.withValues(alpha: 0.22), paper))
      ..stroke(sun);
    for (var i = 0; i < 8; i++) {
      pen.canvas.rotate(math.pi / 4);
      pen.stroke(
        Path()
          ..moveTo(0, -17.5)
          ..lineTo(0, -23),
      );
    }
    pen.canvas.restore();
  }

  void _clock(_Pen pen, ClockPicture clock, double p) {
    const middle = Offset(96, 54), radius = 46.0;
    // The filled part is what the words count: after eight, half way to nine,
    // still missing to nine.
    const counts = [
      (0.0, 0.0), (0.0, 90.0), (0.0, 180.0), (270.0, 360.0), (270.0, 360.0), //
    ];
    const minutes = [0.0, 90.0, 180.0, 270.0, 270.0];
    final a = clock.shows[from], b = clock.shows[to];
    final q = _way(p, 0.06, 0.46);
    final leaf = lerpDouble(a == 4 ? 1 : 0, b == 4 ? 1 : 0, q)!;
    final face = lerpDouble(1, pale, leaf)!;
    final minute = lerpDouble(minutes[a], minutes[b], q)!;
    final begins = lerpDouble(counts[a].$1, counts[b].$1, q)!;
    final ends = lerpDouble(counts[a].$2, counts[b].$2, q)!;

    Offset round(double degrees, double r) {
      final t = (degrees - 90) * math.pi / 180;
      return middle + Offset(math.cos(t), math.sin(t)) * r;
    }

    Path hand(double degrees, double long) => Path()
      ..moveTo(middle.dx, middle.dy)
      ..lineTo(round(degrees, long).dx, round(degrees, long).dy);

    if (ends - begins >= 1) {
      pen.area(
        Path()
          ..moveTo(middle.dx, middle.dy)
          ..arcTo(
            Rect.fromCircle(center: middle, radius: radius),
            (begins - 90) * math.pi / 180,
            (ends - begins) * math.pi / 180,
            false,
          )
          ..close(),
        (1 - leaf) * face,
      );
    }
    pen.stroke(
      Path()..addOval(Rect.fromCircle(center: middle, radius: radius)),
      opacity: face,
    );
    for (var i = 0; i < 12; i++) {
      final long = i % 3 == 0 ? (37.0, 43.0) : (40.0, 43.0);
      final from = round(i * 30, long.$1), to = round(i * 30, long.$2);
      pen.stroke(
        Path()
          ..moveTo(from.dx, from.dy)
          ..lineTo(to.dx, to.dy),
        opacity: pale * face,
      );
    }
    pen
      ..stroke(hand(240 + minute / 12, 22), width: 3, opacity: face)
      ..stroke(hand(minute, 35), opacity: face);

    // The leaf of the calendar.
    const at = Offset(208, 55);
    final shows = lerpDouble(pale, 1, leaf)!;
    final page = RRect.fromRectAndRadius(
      Rect.fromLTWH(at.dx - 27, at.dy - 32, 54, 62),
      const Radius.circular(8),
    );
    pen.solid(Path()..addRRect(page), paper);
    if (leaf > 0) {
      pen.area(
        Path()..addRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(at.dx - 27, at.dy - 32, 54, 16),
            topLeft: const Radius.circular(8),
            topRight: const Radius.circular(8),
          ),
        ),
        leaf * shows,
      );
    }
    pen
      ..stroke(Path()..addRRect(page), opacity: shows)
      ..stroke(
        Path()
          ..moveTo(at.dx - 27, at.dy - 16)
          ..lineTo(at.dx + 27, at.dy - 16),
        opacity: shows,
      )
      ..word('3.', at + const Offset(0, 18), 28, opacity: shows);
  }

  // ---- How many, how it sounds, where -------------------------------------------------

  static final _manyLines = [
    SvgPath.parse(
      'M-13 0V-20M13 0V-20M-13 -20C-13 -32 13 -32 13 -20M-6 0V-10M6 0V-10'
      'M0 -41m-8 0a8 8 0 1 0 16 0a8 8 0 1 0 -16 0',
    ),
    SvgPath.parse(
      'M0 0V-24M0 -24C-26 -24 -24 -54 -8 -56C-4 -70 14 -68 14 -56'
      'C28 -52 24 -24 0 -24',
    ),
    SvgPath.parse(
      'M-32 -10V-22C-32 -26 -24 -27 -20 -28L-13 -40H12L22 -28'
      'C30 -27 33 -25 33 -20V-10M-13 -10H13M-20 -10m-7 0a7 7 0 1 0 14 0'
      'a7 7 0 1 0 -14 0M20 -10m-7 0a7 7 0 1 0 14 0a7 7 0 1 0 -14 0',
    ),
  ];
  static final _manyAreas = [
    SvgPath.parse(
      'M-13 0V-20C-13 -32 13 -32 13 -20V0H6V-10H-6V0Z'
      'M-8 -41a8 8 0 1 0 16 0a8 8 0 1 0 -16 0Z',
    ),
    SvgPath.parse(
      'M0 -24C-26 -24 -24 -54 -8 -56C-4 -70 14 -68 14 -56C28 -52 24 -24 0 -24Z',
    ),
    SvgPath.parse(
      'M-32 -10V-22C-32 -26 -24 -27 -20 -28L-13 -40H12L22 -28'
      'C30 -27 33 -25 33 -20V-10Z',
    ),
  ];

  void _count(_Pen pen, CountPicture count, double p) {
    const x = [42.0, 128.0, 222.0], scales = [1.0, 0.98, 0.72];
    const apart = [17.0, 24.0, 26.0];
    final q = _way(p, 0.1, 0.5);
    for (var what = 0; what < 3; what++) {
      final on = _on((s) => count.many[s].what == what, q);
      // Where there are two, the second comes out of the first.
      final two = _on((s) => count.many[s] == (what: what, count: 2), q);
      for (final second in const [false, true]) {
        final shows = second
            ? on * StageTiming.smooth(2 * two)
            : lerpDouble(pale, 1, on)!;
        if (shows <= 0) continue;
        pen.canvas
          ..save()
          ..translate(x[what] + (second ? 1 : -1) * apart[what] * two, 88)
          ..scale(scales[what]);
        pen
          ..area(_manyAreas[what], on * shows)
          ..stroke(_manyLines[what], width: 2, opacity: shows)
          ..canvas.restore();
      }
    }
  }

  void _face(_Pen pen, FacePicture face, double p) {
    pen.drawing('coffee', const Offset(88, 58), 2.5);
    const middle = Offset(190, 54);
    // The waiter's mouth says how it sounds.
    final q = _way(p, 0.4, 0.7);
    final v = lerpDouble(face.mouth[from], face.mouth[to], q)!;
    pen
      ..stroke(Path()..addOval(Rect.fromCircle(center: middle, radius: 36)))
      ..stroke(
        Path()
          ..moveTo(middle.dx - 15, middle.dy + 12 - 3 * v)
          ..quadraticBezierTo(
            middle.dx,
            middle.dy + 12 + 15 * v,
            middle.dx + 15,
            middle.dy + 12 - 3 * v,
          ),
      );
    for (final x in const [-12.0, 12.0]) {
      pen.solid(
        Path()..addOval(
          Rect.fromCircle(center: middle + Offset(x, -8), radius: 2.6),
        ),
        accent,
      );
    }
  }

  static final _trails = [
    SvgPath.parse('M42 94H104'),
    SvgPath.parse('M44 34C74 6 134 2 153 26'),
  ];
  static final _heads = [
    SvgPath.parse('M97 87l7.5 7-7.5 7'),
    SvgPath.parse('M143.5 25l9.5 1.5 .5-10'),
  ];

  void _place(_Pen pen, PlacePicture picture, double p) {
    const at = [
      (Offset(42, 94), Offset(156, 92)),
      (Offset(44, 34), Offset(156, 39.5)),
    ];
    final a = picture.at[from], b = picture.at[to];
    final q = _way(p, 0.08, 0.3), goes = _way(p, 0.34, 0.66);
    final gone = _still ? 0.0 : 1 - _way(p, 0, 0.12);
    // The town, or the table; a new one draws itself.
    for (final (k, name, where, scale) in const [
      (0, 'building-2', Offset(156, 54), 4.0),
      (1, 'table', Offset(156, 62), 4.2),
    ]) {
      pen.drawing(
        name,
        where,
        scale,
        drawn: k == b.place && a.place != b.place ? q : 1,
        opacity: _on((s) => picture.at[s].place == k, q),
      );
    }
    // Where to? It goes there, along the arrow. Where? It lies there.
    Offset place(int k, bool goes, double t) {
      final (start, end) = at[k];
      if (!goes) return end;
      return Offset(
        lerpDouble(start.dx, end.dx, t)!,
        k == 1
            ? lerpDouble(start.dy, end.dy, t)! - 14 * math.sin(math.pi * t)
            : start.dy,
      );
    }

    if (b.goes && goes > 0.02) {
      pen.stroke(_part(_trails[b.place], goes), opacity: 0.8);
      if (goes > 0.9) pen.stroke(_heads[b.place], opacity: 0.9);
    }
    if (a.goes && gone > 0) {
      pen
        ..stroke(_trails[a.place], opacity: 0.8 * gone)
        ..stroke(_heads[a.place], opacity: 0.9 * gone);
    }
    final now = b.goes ? place(b.place, true, goes) : at[b.place].$2;
    final stays = _still || (a.place == b.place && !b.goes);
    pen.solid(
      Path()..addOval(Rect.fromCircle(center: now, radius: 7)),
      accent.withValues(alpha: stays ? 1 : q),
    );
  }

  // ---- What follows from what ----------------------------------------------------------

  void _pair(_Pen pen, PairPicture picture, double p) {
    final a = picture.pairs[from], b = picture.pairs[to];
    final q = _way(p, 0.12, 0.5);
    final gone = _still ? 0.0 : 1 - _way(p, 0, 0.12);
    for (final (was, now, x) in [(a.a, b.a, 78.0), (a.b, b.b, 202.0)]) {
      if (was != now && gone > 0) {
        pen.drawing(was, Offset(x, 54), 2.9, opacity: gone);
      }
      pen.drawing(now, Offset(x, 54), 2.9, drawn: was == now ? 1 : q);
    }
    final comes = _still ? 1.0 : _way(p, 0.5, 0.66);
    void arrow(PairArrow arrow, double shows) {
      if (shows <= 0 || arrow == PairArrow.none) return;
      final back = arrow == PairArrow.reason;
      pen
        ..stroke(
          SvgPath.parse(back ? 'M160 54H124' : 'M120 54H156'),
          opacity: 0.9 * shows,
        )
        ..stroke(
          SvgPath.parse(back ? 'M131 47l-8 7 8 7' : 'M149 47l8 7-8 7'),
          opacity: 0.9 * shows,
        );
      if (arrow == PairArrow.not) {
        pen.stroke(SvgPath.parse('M146 44L132 64'), opacity: 0.9 * shows);
      }
    }

    if (!_still) arrow(a.arrow, gone);
    arrow(b.arrow, comes);
  }

  // ---- The thing itself ------------------------------------------------------------------

  static final _strike = SvgPath.parse('M96 98L184 10');
  static final _spark = SvgPath.parse(
    'M196 14c1.2 7 3 8.8 10 10c-7 1.2 -8.8 3 -10 10c-1.2 -7 -3 -8.8 -10 -10'
    'c7 -1.2 8.8 -3 10 -10z',
  );
  static final _pointer = SvgPath.parse('M34 54H80M72 46l8.5 8-8.5 8');

  void _thing(_Pen pen, ThingPicture picture, double p) {
    const middle = Offset(140, 54), scale = 3.9, apart = 46.0;
    final a = picture.things[from], b = picture.things[to];
    final same = a.drawing == b.drawing;
    final q = _way(p, 0.14, 0.54);
    final gone = _still ? 0.0 : 1 - _way(p, 0, 0.12);

    void draw(ThingState state, double two, double drawn, double shows) {
      pen.drawing(
        state.drawing,
        middle - Offset(apart * two, 0),
        scale,
        drawn: drawn,
        opacity: shows,
      );
      if (two > 0) {
        pen.drawing(
          state.drawing,
          middle + Offset(apart * two, 0),
          scale,
          opacity: shows * StageTiming.smooth(2 * two),
        );
      }
    }

    if (!same && gone > 0) draw(a, a.two ? 1 : 0, 1, gone);
    final two = lerpDouble(
      same && a.two ? 1 : 0,
      b.two ? 1 : 0,
      _still ? 1 : _way(p, 0.3, 0.6),
    )!;
    draw(b, two, same ? 1 : q, 1);

    void mark(
      bool Function(ThingState) has,
      Path path,
      double width, {
      Offset move = Offset.zero,
      double size = 1,
    }) {
      final now = has(b), was = has(a) && same;
      final drawn = now ? (was || _still ? 1.0 : _way(p, 0.46, 0.7)) : 1.0;
      final shows = now
          ? (drawn > 0.01 ? 1.0 : 0.0)
          : !_still && has(a)
          ? gone
          : 0.0;
      if (shows <= 0) return;
      pen.canvas
        ..save()
        ..translate(move.dx, move.dy)
        ..scale(size);
      pen
        ..stroke(
          drawn < 1 ? _part(path, drawn) : path,
          width: width,
          opacity: shows,
        )
        ..canvas.restore();
    }

    // (What is new and struck out is not the thing: only its sparkle is.)
    final tiny = b.struck ? b.isNew : a.isNew;
    tiny
        ? mark(
            (s) => s.struck,
            _strike,
            5,
            // (Its middle in the middle of the sparkle.)
            move: const Offset(137.2, 1.3),
            size: 0.42,
          )
        : mark((s) => s.struck, _strike, 2.4);
    mark((s) => s.isNew, _spark, line);
    mark((s) => s.meant, _pointer, 2.2);
  }

  /// The first [share] of [path], stroke after stroke.
  static Path _part(Path path, double share) {
    if (share >= 1) return path;
    final metrics = path.computeMetrics().toList();
    var left = share * metrics.fold(0.0, (sum, m) => sum + m.length);
    final out = Path();
    for (final PathMetric m in metrics) {
      if (left <= 0) break;
      out.addPath(m.extractPath(0, math.min(left, m.length)), Offset.zero);
      left -= m.length;
    }
    return out;
  }

  @override
  bool shouldRepaint(RulePicturePainter old) =>
      old.picture != picture ||
      old.from != from ||
      old.to != to ||
      old.progress != progress ||
      old.accent != accent ||
      old.paper != paper ||
      old.style != style;
}

/// Draws in the accent, thin and round.
class _Pen {
  const _Pen(this.canvas, this.accent, this.paper, this.style);

  final Canvas canvas;
  final Color accent, paper;
  final TextStyle style;

  void stroke(
    Path path, {
    double opacity = 1,
    double width = RulePicturePainter.line,
  }) {
    if (opacity <= 0) return;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = accent.withValues(alpha: opacity),
    );
  }

  /// The soft fill of who or what is meant, [on] of it.
  void area(Path path, double on) {
    if (on <= 0) return;
    solid(path, accent.withValues(alpha: RulePicturePainter.fill * on));
  }

  void solid(Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);

  static final _body = Path()
    ..moveTo(-15, 0)
    ..cubicTo(-15, -19, -8, -25, 0, -25)
    ..cubicTo(8, -25, 15, -19, 15, 0);
  static final _figure = Path.from(_body)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(0, -37), radius: 9.5));
  static final _outline = Path.from(_body)
    ..addOval(Rect.fromCircle(center: const Offset(0, -37), radius: 9.5));
  static final _hair = Path()
    ..moveTo(-9, -40)
    ..cubicTo(-13, -34, -12, -28, -13.5, -25)
    ..moveTo(9, -40)
    ..cubicTo(13, -34, 12, -28, 13.5, -25);

  /// Someone standing at [x]; who is meant ([on]) comes forward and fills.
  void person(
    double x, {
    double scale = 1,
    bool hair = false,
    double on = 0,
    double shows = 1,
  }) {
    final opacity = shows * lerpDouble(RulePicturePainter.pale, 1, on)!;
    canvas
      ..save()
      ..translate(x, 92 - 3 * on)
      ..scale(scale * (1 + 0.06 * on));
    area(_figure, on * opacity);
    stroke(_outline, opacity: opacity);
    if (hair) stroke(_hair, opacity: opacity);
    canvas.restore();
  }

  /// A speech bubble [wide] at [x], its tail to the lower left.
  void bubble(double x, double wide) => stroke(
    Path()
      ..moveTo(x, 10)
      ..relativeLineTo(wide - 14, 0)
      ..relativeArcToPoint(const Offset(7, 7), radius: const Radius.circular(7))
      ..relativeLineTo(0, 7)
      ..relativeArcToPoint(
        const Offset(-7, 7),
        radius: const Radius.circular(7),
      )
      ..relativeLineTo(-(wide - 23), 0)
      ..relativeLineTo(-8, 6)
      ..relativeLineTo(1, -6.6)
      ..relativeArcToPoint(
        const Offset(-9, -6.4),
        radius: const Radius.circular(7),
      )
      ..relativeLineTo(0, -7)
      ..relativeArcToPoint(
        const Offset(9, -7),
        radius: const Radius.circular(7),
      )
      ..close(),
    opacity: RulePicturePainter.pale,
  );

  TextPainter _laid(String text, double size, bool bold, double opacity) =>
      LaidText.shared.of(
        text,
        style.copyWith(
          fontSize: size,
          height: 1,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: accent.withValues(alpha: LaidText.step(opacity)),
        ),
        TextScaler.noScaling,
      );

  double widthOf(String text, double size) => _laid(text, size, true, 1).width;

  /// [text] with its middle over [at], which is on its line.
  void word(
    String text,
    Offset at,
    double size, {
    bool bold = true,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    final laid = _laid(text, size, bold, opacity);
    laid.paint(
      canvas,
      at -
          Offset(
            laid.width / 2,
            laid.computeDistanceToActualBaseline(TextBaseline.alphabetic),
          ),
    );
  }

  /// A drawing of the grid with its middle at [at], [scale] times as large and
  /// drawn [drawn] of its way: stroke by stroke, each a little after the one
  /// before.
  void drawing(
    String name,
    Offset at,
    double scale, {
    double drawn = 1,
    double opacity = 1,
  }) {
    if (opacity <= 0 || drawn <= 0) return;
    final strokes = ShowcaseDrawings.strokes(name);
    canvas
      ..save()
      ..translate(
        at.dx - ShowcaseDrawings.grid / 2 * scale,
        at.dy - ShowcaseDrawings.grid / 2 * scale,
      )
      ..scale(scale);
    for (final (i, path) in strokes.indexed) {
      final share = (1.5 * drawn - 0.5 * i / strokes.length).clamp(0.0, 1.0);
      if (share <= 0.01) continue;
      stroke(
        RulePicturePainter._part(path, share),
        width: RulePicturePainter.line / scale,
        opacity: opacity,
      );
    }
    canvas.restore();
  }
}
