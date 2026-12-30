import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'ambient_backdrop.dart';
import 'answer_chip.dart';
import 'tutor_character.dart';

/// Where the tutor stands on a page (2026-12-15).
enum TutorPlace {
  /// Big, a little above the middle (`TutorStage.nicoBox`): talking, the
  /// carousel, sign-in, onboarding, the placement check.
  stage,

  /// A small live portrait at the top left ([PortraitGeometry]): the menu,
  /// the settings, the notebook, which need the room for their own things.
  portrait,
}

/// Where the portrait goes, in a page's safe area: one rule for every page
/// that has one, so the tutor stays exactly where they are from one of
/// those pages to the next.
@immutable
class PortraitGeometry {
  const PortraitGeometry._(this.slot, this.barSlot);

  /// The portrait in a safe area of [safe]. [first]: there is no back button
  /// in the bar, so gone up it is the first thing there.
  factory PortraitGeometry.of(Size safe, {bool first = false}) {
    final d = safe.height >= tallFrom ? diameter : compactDiameter;
    return PortraitGeometry._(
      Rect.fromLTWH(Space.lg, barHeight + Space.sm, d, d),
      Rect.fromLTWH(
        first ? Space.lg : barLeft,
        (barHeight - barDiameter) / 2,
        barDiameter,
        barDiameter,
      ),
    );
  }

  /// The row of buttons along the top (back, the menu's button).
  static const barHeight = OrbSize.minTapTarget;

  /// The portrait's size on a phone at least [tallFrom] high (its safe
  /// area), and on a shorter one.
  static const diameter = 88.0;
  static const compactDiameter = 72.0;
  static const tallFrom = 740.0;

  /// Gone up into the bar (the settings and the notebook, scrolled): this
  /// small, just right of the back button where there is one.
  static const barDiameter = 32.0;
  static const barLeft = Space.sm + OrbSize.minTapTarget + Space.xs;

  /// The part of the artboard ([TutorCharacter.artboard] units) the
  /// portrait shows: a circle about the face, from the forehead to under the
  /// chin, the eyes a little above its middle (about 0.36 of the way down),
  /// as wide as the artboard. The tutors' figures share one eye line
  /// (`TutorFigure`), so one circle fits them all (measured on the simulator,
  /// 2026-12-15).
  static const face = Rect.fromLTWH(5, 113, 390, 390);

  /// The portrait under the bar, at the start of the page's own things.
  final Rect slot;

  /// The portrait gone up into the bar ([at] 1).
  final Rect barSlot;

  /// Where the words beside the portrait start.
  double get textLeft => slot.right + Space.md;

  /// The portrait [collapse] of the way (0–1) from [slot] up into the bar.
  Rect at(double collapse) =>
      Rect.lerp(slot, barSlot, collapse.clamp(0.0, 1.0))!;

  @override
  bool operator ==(Object other) =>
      other is PortraitGeometry &&
      other.slot == slot &&
      other.barSlot == barSlot;

  @override
  int get hashCode => Object.hash(slot, barSlot);
}

/// The tutor (their glow and face, [child]) on the way from their place on
/// the stage, [stage], to the round [portrait], as [place] runs 0 → 1.
///
/// They are laid out in their stage box all the way, so the face is the same
/// face, and only drawn smaller and elsewhere: one scale (even in its steps,
/// as a zoom is) and one move. Their glow fades early; a round frame closes
/// in around the face, from beyond everything drawn to the circle, and a
/// hairline and a glass back come in as it lands. At 0 nothing is done to
/// them at all.
///
/// Fill the page's safe area with it (its coordinates are the page's).
class TutorPlacement extends StatelessWidget {
  const TutorPlacement({
    super.key,
    required this.place,
    required this.stage,
    required this.portrait,
    required this.child,
  });

  /// 0 on the stage … 1 in the portrait.
  final double place;

  /// Their box on the stage, as `TutorStage` lays them out.
  final Rect stage;

  /// The portrait's circle (a square).
  final Rect portrait;

  final Widget child;

  /// Their glow is gone by this share of the way.
  static const glowGone = 0.25;

  /// The hairline and the glass back come in over this share, at the end.
  static const edgeFrom = 0.6;

  /// [PortraitGeometry.face] in a box of [size], drawn to fit it as the face
  /// is (`Fit.contain`, centred), in the box's coordinates.
  static Rect faceIn(Size size) {
    const art = TutorCharacter.artboard;
    final unit = math.min(size.width / art.width, size.height / art.height);
    final corner = size.center(Offset.zero) - art.center(Offset.zero) * unit;
    const f = PortraitGeometry.face;
    return Rect.fromLTWH(
      corner.dx + f.left * unit,
      corner.dy + f.top * unit,
      f.width * unit,
      f.height * unit,
    );
  }

  /// How much smaller they are drawn at [place], on the way from [stage] to
  /// [portrait].
  static double scaleAt(double place, Rect stage, Rect portrait) {
    final face = faceIn(stage.size);
    if (face.width <= 0) return 1;
    return math
        .pow(portrait.width / face.width, place.clamp(0.0, 1.0))
        .toDouble();
  }

  /// Where the circle about their face is on the page at [place].
  static Rect faceAt(double place, Rect stage, Rect portrait) {
    final t = place.clamp(0.0, 1.0);
    final face = faceIn(stage.size);
    final scale = scaleAt(t, stage, portrait);
    final centre = Offset.lerp(
      stage.topLeft + face.center,
      portrait.center,
      t,
    )!;
    return Rect.fromCenter(
      center: centre,
      width: face.width * scale,
      height: face.height * scale,
    );
  }

  /// A glow that fades as they go to the portrait (`AmbientGlow.reveal`).
  static Animation<double> glowFor(Animation<double> place) => ReverseAnimation(
    CurvedAnimation(
      parent: place,
      curve: const Interval(0, glowGone, curve: Curves.easeOut),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = place.clamp(0.0, 1.0);
    final size = stage.size;
    final face = faceIn(size);
    final scale = scaleAt(t, stage, portrait);
    // The face's centre goes straight from where it is on the stage to the
    // portrait's centre, and everything is drawn [scale] times smaller about
    // it; at 0 exactly as laid out (no rounding: other pages measure him).
    final travel = (portrait.center - (stage.topLeft + face.center)) * t;
    final shift = face.center * (1 - scale) + travel;
    final matrix = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(shift.dx, shift.dy, 0);
    // The frame closes from the glow's reach (nothing drawn is cut) to the
    // circle about the face, sooner than they move, so it reads as a frame
    // closing in on them, not a cut at the end.
    final k = 1 - (1 - t) * (1 - t);
    final reach = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * AmbientGlow.reach.width,
      height: size.height * AmbientGlow.reach.height,
    );
    final frame = Rect.lerp(reach, face, k)!;
    final radius = math.min(face.width / 2 * k, frame.shortestSide / 2);
    final rrect = RRect.fromRectAndRadius(frame, Radius.circular(radius));
    final edge = Curves.easeOut.transform(
      ((t - edgeFrom) / (1 - edgeFrom)).clamp(0.0, 1.0),
    );
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: stage,
          child: Transform(
            transform: matrix,
            child: ClipRRect(
              clipper: _Frame(rrect),
              clipBehavior: t > 0 ? Clip.antiAlias : Clip.none,
              child: CustomPaint(
                painter: edge > 0
                    ? _Back(
                        rrect,
                        glass.fill.withValues(alpha: glass.fill.a * edge),
                      )
                    : null,
                foregroundPainter: edge > 0
                    ? _Edge(
                        rrect,
                        glass.edge.withValues(alpha: glass.edge.a * edge),
                        glass.edgeWidth / scale,
                      )
                    : null,
                child: child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Frame extends CustomClipper<RRect> {
  const _Frame(this.rrect);

  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(_Frame oldClipper) => oldClipper.rrect != rrect;
}

/// The portrait's glass back, under the face.
class _Back extends CustomPainter {
  const _Back(this.rrect, this.color);

  final RRect rrect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRRect(rrect, Paint()..color = color);

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Back old) => old.rrect != rrect || old.color != color;
}

/// The portrait's hairline, over the face's edge.
class _Edge extends CustomPainter {
  const _Edge(this.rrect, this.color, this.width);

  final RRect rrect;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    rrect.deflate(width / 2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color,
  );

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Edge old) =>
      old.rrect != rrect || old.color != color || old.width != width;
}
