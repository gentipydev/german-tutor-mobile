import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../grammar/word_parts.dart';
import '../../theme/app_tokens.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_parts.dart' show EmptyPlace;
import '../exercise/in_hand.dart';
import '../exercise/verdict.dart';
import '../placement/answer_card.dart' show CardLook;
import 'stage/laid_text.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';
import 'stage/stage_timing.dart';
import 'word_site.dart';

/// Where the finished word goes, seen from the site: onto the [pill] in its
/// sentence, where its letters begin [at] and are [scale] of what they are here.
typedef SiteGoal = ({Rect pill, Offset at, double scale});

/// The word on its site: its letters, its open places, and the parts as they
/// become letters of it. Once it is finished its parts light, and it shrinks and
/// flies to its [goal]: on a tile of its own, which is the pill there in the end.
class SitePainter extends CustomPainter {
  SitePainter({
    required this.site,
    required this.on,
    required this.row,
    required this.bodies,
    required this.origin,
    required this.small,
    required this.falls,
    required this.lights,
    required this.flies,
    required this.goal,
    required this.colors,
    required this.tile,
    required this.look,
    this.gaps = 0,
  }) : super(
         repaint: Listenable.merge([
           row,
           falls,
           lights,
           flies,
           for (final body in bodies.values) body.moves,
         ]),
       );

  final WordSite site;

  /// The parts that are on it, and how all of it runs to where it belongs
  /// ([WordSite.goals]).
  final Map<PartPlace, String> on;
  final SprungRow row;

  /// The tiles they came on, which still move, in a room where the site begins
  /// at [origin]; and how small their letters were there.
  final Map<PartPlace, TileBody> bodies;
  final Offset origin;
  final double small;

  /// The dots fall onto their letter; the parts light; the word flies.
  final Animation<double> falls, lights, flies;
  final SiteGoal Function() goal;
  final StageColors colors;

  /// The ink a part has on its tile, and how the word looks on its pill.
  final Color tile;
  final ExerciseLook look;

  /// How far the edge it has there is a broken line ([LookEdge]).
  final double gaps;

  /// So far a letter gives way as its dots land.
  static const _dips = 2.5;

  StageMeasure get _measure => site.measure;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = site.frame(row.at, on);
    final fly = StageTiming.smooth(flies.value);
    canvas.save();
    if (fly > 0) {
      final from = Offset(frame.first.box.left, 0);
      final (:pill, :at, :scale) = goal();
      _air(canvas, site.around(frame), pill, fly);
      final now = Offset.lerp(from, at, fly)!;
      canvas
        ..translate(now.dx, now.dy)
        ..scale(lerpDouble(1, scale, fly)!)
        ..translate(-from.dx, -from.dy);
    }
    for (final one in frame) {
      _slot(canvas, one);
    }
    final light = lights.value * (1 - fly);
    for (final one in frame) {
      if (light <= 0 || !on.containsKey(one.piece.place)) continue;
      StagePainter.paintMark(
        canvas,
        (
          rect: site.lightOf(one),
          strength: light,
          article: null,
          before: null,
          turn: 1,
        ),
        colors,
        reach: 0.05 * site.size,
        radius: 0.2 * site.size,
      );
    }
    final inks = fly <= 0
        ? colors
        : colors.withInk(Color.lerp(colors.ink, look.ink, _step(fly))!);
    for (final one in frame) {
      switch (on[one.piece.place]) {
        case null:
          _write(canvas, one.text, Offset(one.letters, 0), inks);
        case PartTile.dots:
          _dotted(canvas, one, inks, light);
        case final part:
          _grown(canvas, one, part, inks, light);
      }
    }
    canvas.restore();
  }

  /// (A few inks are enough on the way from one to the next: for each of them the
  /// letters are laid out again.)
  static double _step(double t) => (t * 6).round() / 6;

  /// The tile it flies on, [t] of the way: it comes as the word is lifted, and has
  /// the pill's look as it lands.
  void _air(Canvas canvas, Rect from, Rect to, double t) {
    final rect = Rect.lerp(from, to, t)!;
    final radius = lerpDouble(0.3 * from.height, to.height / 2, t)!;
    final solid = StageTiming.smooth(4 * t);
    final looks = StageTiming.smooth(2 * t - 1);
    StagePainter.paintShadow(
      canvas,
      rect,
      colors,
      strength: solid * (1 - looks),
      radius: radius,
    );
    final box = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    Color shown(Color color) => color.withValues(alpha: color.a * solid);
    canvas.drawRRect(
      box,
      Paint()..color = shown(Color.lerp(colors.paper, look.fill, looks)!),
    );
    paintEdge(
      canvas,
      box,
      color: shown(
        Color.lerp(colors.line.withValues(alpha: 0.45), look.edge, looks)!,
      ),
      width: lerpDouble(
        Hairline.state,
        gaps > 0 ? LookEdge.widthOf(CardLook.reveal) : Hairline.state,
        looks,
      )!,
      gaps: gaps * looks,
    );
  }

  void _write(
    Canvas canvas,
    String text,
    Offset at,
    StageColors colors, {
    double seen = 1,
    double lit = 0,
  }) {
    if (text.isEmpty) return;
    StagePainter.paintLetters(
      canvas,
      (word: '', text: text, at: at, opacity: seen, lit: lit, article: null),
      _measure,
      colors,
    );
  }

  void _slot(Canvas canvas, PlacedPiece one) {
    if (one.shown <= 0) return;
    final (:fill, :line) = EmptyPlace.look(
      colors.line,
      one.near,
      shown: one.shown,
    );
    final slot = site.slotOf(one);
    canvas
      ..drawRRect(slot, Paint()..color = fill)
      ..drawRRect(
        slot.deflate(Hairline.state / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Hairline.state
          ..color = line,
      );
  }

  /// A part from where its tile docked into the word: its letters grow to the
  /// size of the others. The letter whose place it takes leaves.
  void _grown(
    Canvas canvas,
    PlacedPiece one,
    String part,
    StageColors colors,
    double light,
  ) {
    final SitePiece(:from, :to) = one.piece;
    final grown = one.grown;
    if (grown >= 1) {
      return _write(
        canvas,
        one.text,
        Offset(one.letters, 0),
        colors,
        lit: light,
      );
    }
    final was = site.ask.stem.substring(from, to);
    _write(
      canvas,
      was,
      Offset(one.box.center.dx - _measure.width(was) / 2, 0),
      colors,
      seen: 1 - StageTiming.smooth(grown * 4),
    );
    final middle = Offset.lerp(
      bodies[one.piece.place]!.at - origin,
      Offset(one.letters + _measure.width(one.text) / 2, _measure.height / 2),
      grown,
    )!;
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(lerpDouble(small, 1, grown)!);
    final inks = colors.withInk(Color.lerp(tile, colors.ink, _step(grown))!);
    void write(String text, double seen) => _write(
      canvas,
      text,
      Offset(-_measure.width(text) / 2, -_measure.height / 2),
      inks,
      seen: seen,
      lit: light,
    );
    // (On its tile it has small letters, also where the word has a capital one.)
    if (part == one.text) {
      write(part, 1);
    } else {
      write(part, 1 - grown);
      write(one.text, grown);
    }
    canvas.restore();
  }

  /// The letter that gets two dots: they fall onto it, and it gives way a little.
  void _dotted(
    Canvas canvas,
    PlacedPiece one,
    StageColors colors,
    double light,
  ) {
    final t = falls.value;
    if (t >= 1) {
      return _write(
        canvas,
        one.text,
        Offset(one.letters, 0),
        colors,
        lit: light,
      );
    }
    final letter = site.ask.stem.substring(one.piece.from, one.piece.to);
    final dip = _dips * math.sin(math.pi * StageTiming.smooth(t));
    _write(canvas, letter, Offset(one.letters, dip), colors, lit: light);
    paintDots(
      canvas,
      one.text,
      Offset.lerp(
        bodies[one.piece.place]!.at - origin,
        Offset(
          one.letters + _measure.width(one.text) / 2,
          site.baseline - Dots.overOf(one.text) * site.size,
        ),
        AppMotion.settle.transform(t),
      )!,
      site,
      Color.lerp(tile, colors.ink, _step(t))!,
    );
  }

  /// The two dots of [letter] ("ü") as they are in the word on [site], alone,
  /// with their middle at [at].
  static void paintDots(
    Canvas canvas,
    String letter,
    Offset at,
    WordSite site,
    Color ink,
  ) {
    final WordSite(:measure, :size, :baseline) = site;
    final wide = measure.width(letter);
    final from = at - Offset(wide / 2, baseline - Dots.overOf(letter) * size);
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          from.dx,
          from.dy - size,
          from.dx + wide,
          from.dy + baseline - Dots.cutOf(letter) * size,
        ),
      );
    LaidText.shared
        .of(letter, measure.style.copyWith(color: ink), measure.scaler)
        .paint(canvas, from);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SitePainter old) =>
      !identical(old.site, site) ||
      !identical(old.on, on) ||
      old.origin != origin ||
      old.small != small ||
      old.colors != colors ||
      old.tile != tile ||
      old.look != look ||
      old.gaps != gaps;
}

/// The two dots on their tile, as large as they are in the word.
class DotsPainter extends CustomPainter {
  const DotsPainter(this.site, this.letter, this.ink);

  final WordSite site;

  /// The letter they make: "ü".
  final String letter;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) => SitePainter.paintDots(
    canvas,
    letter,
    size.center(Offset.zero),
    site,
    ink,
  );

  @override
  bool shouldRepaint(DotsPainter old) =>
      !identical(old.site, site) || old.letter != letter || old.ink != ink;
}
