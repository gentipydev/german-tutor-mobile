import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'ambient_backdrop.dart';
import 'sign_in_button.dart';
import 'tutor_character.dart';

/// Where things are on a stage with a rising band ([TutorStage.bandRises]),
/// in the page's safe area: for a page that lays its own things out around
/// Nico ([TutorStage.overlay], the placement check's cards).
@immutable
class StageGeometry {
  const StageGeometry({
    required this.size,
    required this.box,
    required this.figure,
    required this.bandTop,
    this.grown = 1,
  });

  /// The stage as [TutorStage] lays it out in a safe area of [size], with a
  /// band of at least [least] ([TutorStage.bandExtent]).
  factory StageGeometry.of(Size size, double least) {
    final above = math.max(0.0, size.height - least);
    final box = TutorStage.nicoBox(Size(size.width, above));
    const art = TutorCharacter.artboard;
    final scale = math.min(box.width / art.width, box.height / art.height);
    final figure = Rect.fromCenter(
      center: box.center,
      width: art.width * scale,
      height: art.height * scale,
    );
    return StageGeometry(
      grown: TutorStage.grownBy(Size(size.width, above)),
      size: size,
      box: box,
      figure: figure,
      bandTop: math.min(
        above,
        TutorStage.figureBottom(Size(size.width, above)) + TutorStage.figureGap,
      ),
    );
  }

  /// The safe area.
  final Size size;

  /// Nico's box (what [TutorStage.faceKey] measures).
  final Rect box;

  /// His artboard as drawn in it ([TutorCharacter.artboard], fitted and
  /// centred).
  final Rect figure;

  /// Where the rising band may start, [TutorStage.figureGap] under him.
  final double bandTop;

  /// How much he has grown ([TutorStage.nicoGrowth]).
  final double grown;

  /// The same stage with him as he was before he grew: what is laid out
  /// around him is chosen by this, so his size doesn't change the choice.
  StageGeometry get ungrown {
    Rect back(Rect r) => Rect.fromLTRB(
      figure.center.dx + (r.left - figure.center.dx) / grown,
      figure.bottom + (r.top - figure.bottom) / grown,
      figure.center.dx + (r.right - figure.center.dx) / grown,
      figure.bottom + (r.bottom - figure.bottom) / grown,
    );
    return StageGeometry(
      size: size,
      box: back(box),
      figure: back(figure),
      bandTop: bandTop,
    );
  }

  /// Points per artboard unit.
  double get unit => figure.width / TutorCharacter.artboard.width;

  /// A point of his artboard (in its units) on the page.
  Offset atArtboard(Offset point) => figure.topLeft + point * unit;

  @override
  bool operator ==(Object other) =>
      other is StageGeometry &&
      other.size == size &&
      other.box == box &&
      other.figure == figure &&
      other.bandTop == bandTop &&
      other.grown == grown;

  @override
  int get hashCode => Object.hash(size, box, figure, bandTop, grown);
}

/// A page with Nico on it: the wash, Nico a little above the middle, the
/// page's own words and controls in a band under him, and optionally a row
/// along the top.
///
/// Every page that shows him lays him out here, so he stands in exactly the
/// same place on each and doesn't move when one page hands him to the next
/// (`TutorPresence`, `PageSwitch`). Only the screen and the learner's text
/// size decide where that is:
/// - the band keeps at least [bandExtent], whatever the page puts in it;
/// - the [top] row floats over the space above him and takes none of his;
/// - with [bandRises], a band with more in it reaches up under his figure
///   instead of taking room from him.
class TutorStage extends StatelessWidget {
  const TutorStage({
    super.key,
    required this.nico,
    required this.band,
    this.top,
    this.faceKey,
    this.bandRises = false,
    this.overlay,
  }) : assert(overlay == null || bandRises, 'an overlay needs bandRises');

  /// Nico (his glow and face), sized and placed by the stage.
  final Widget nico;

  /// The page's words and controls, at the bottom of the band under him.
  final Widget band;

  /// A row along the top edge (a toolbar), over the space above him.
  final Widget? top;

  /// Goes on the box Nico stands in, to measure where his face is.
  final Key? faceKey;

  /// Lets [band] reach up past [bandExtent], into the space between Nico's
  /// figure and the band, instead of taking room from him: for a page with
  /// more to show than the sign-in has (the onboarding's questions). He
  /// stays exactly where every other page has him, his box laid out as for
  /// a band of [bandExtent]; the band may start [figureGap] under his
  /// figure, and sits at the bottom, so it rises only as far as it needs.
  /// It never covers him: what doesn't fit is the band's to shrink.
  final bool bandRises;

  /// The page's own things laid out around Nico, over him and the band and
  /// under [top], from where the stage puts everything ([StageGeometry]).
  /// Only with [bandRises]. Build it from positioned pieces (a `Stack`
  /// passes taps through where it has nothing), so taps on Nico still reach
  /// him.
  final Widget Function(BuildContext context, StageGeometry geometry)? overlay;

  /// Nico's box, as a share of the space above the band (both ways), before
  /// [nicoGrowth]. 0.8 until 2026-12-10; smaller, so a page has more room
  /// for its words under him.
  static const nicoShare = 0.65;

  /// Where his box sits in the space above the band, from top (-1) to
  /// bottom (1): a little above the middle, so most of the room his smaller
  /// box leaves goes to the band under him. 0 (centred) until 2026-12-10.
  static const nicoAlign = -0.5;

  /// The top of his box, in a space [above] high, for a box [boxHeight]
  /// high ([nicoAlign]), before [nicoGrowth].
  static double boxTop(double above, double boxHeight) =>
      (above - boxHeight) * (1 + nicoAlign) / 2;

  /// How much bigger he is than [nicoShare] lays him out (2026-12-14). He
  /// grows up and to the sides from where his figure ends ([figureBottom]),
  /// so nothing under him moves; less where his hair would come up to the
  /// [top] row ([headroom]), on short screens or with large text.
  static const nicoGrowth = 1.1;

  /// His hair stays this far under the top of the space above the band when
  /// he grows: clear of the [top] row.
  static const headroom = OrbSize.minTapTarget + Space.sm;

  /// The highest his hair gets in his artboard, in its units
  /// (`NicoOutline`'s first row).
  static const _hairTop = 16.0;

  /// How much he grows in the space above the band, [above]:
  /// [nicoGrowth], or what [headroom] leaves.
  static double grownBy(Size above) {
    final feet = figureBottom(above);
    final hair = (TutorCharacter.artboard.height - _hairTop) * _unit(above);
    return hair > 0 ? ((feet - headroom) / hair).clamp(1.0, nicoGrowth) : 1.0;
  }

  /// Nico's box in the space above the band, [above] (the page's whole
  /// width): the one rule for where he stands.
  static Rect nicoBox(Size above) {
    final grown = grownBy(above);
    final width = math.max(0.0, above.width - 2 * Space.lg) * nicoShare * grown;
    final height = above.height * nicoShare;
    final feet = figureBottom(above);
    return Rect.fromLTWH(
      (above.width - width) / 2,
      feet - (feet - boxTop(above.height, height)) * grown,
      width,
      height * grown,
    );
  }

  /// Points per artboard unit before he grows ([nicoGrowth]): his artboard
  /// fitted in [nicoShare] of the room.
  static double _unit(Size above) {
    const art = TutorCharacter.artboard;
    return math.min(
      math.max(0.0, above.width - 2 * Space.lg) * nicoShare / art.width,
      above.height * nicoShare / art.height,
    );
  }

  /// How far under Nico's figure a rising band ([bandRises]) stops.
  static const figureGap = Space.sm;

  /// Where Nico's figure ends, measured from the top of the space above the
  /// band, [above]: the bottom of his artboard drawn to fit his box, centred
  /// (`TutorCharacter.artboard`). The same whatever [nicoGrowth] is.
  static double figureBottom(Size above) {
    final boxHeight = above.height * nicoShare;
    return boxTop(above.height, boxHeight) +
        boxHeight / 2 +
        TutorCharacter.artboard.height * _unit(above) / 2;
  }

  /// The least room the band keeps under Nico, at the learner's text size:
  /// a big greeting, a line under it and a row of round buttons, as on the
  /// sign-in page. A page that needs more (the tutor's captions) takes it
  /// from him; one that needs less leaves the room free, so he doesn't grow.
  ///
  /// Each line counts in whole points, rounded up: laid out, a line can come
  /// out a fraction taller than its size × height (snapped to the device's
  /// pixels), and a band that grew by that fraction would move him.
  static double bandExtent(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final text = context.text;
    double line(TextStyle? style) =>
        (scaler.scale(style!.fontSize!) * style.height!).ceilToDouble();
    return math.max(OrbSize.minTapTarget, line(text.displaySmall)) +
        Space.xs +
        line(text.headlineMedium) +
        Space.xl +
        SignInButton.size +
        Space.xl;
  }

  @override
  Widget build(BuildContext context) {
    final least = bandExtent(context);
    final him = CustomSingleChildLayout(
      delegate: const _NicoPlace(),
      child: SizedBox.expand(key: faceKey, child: nico),
    );
    final toolbar = [
      if (top case final top?)
        Positioned(top: 0, left: 0, right: 0, child: top),
    ];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: AmbientWash(
          child: SafeArea(
            child: bandRises
                // His space is exactly what the column below gives him with a
                // band of [least]; the band's room starts under his figure.
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      final above = math.max(
                        0.0,
                        constraints.maxHeight - least,
                      );
                      final bandTop = math.min(
                        above,
                        figureBottom(Size(constraints.maxWidth, above)) +
                            figureGap,
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: above,
                            child: him,
                          ),
                          Positioned(
                            top: bandTop,
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: band,
                            ),
                          ),
                          if (overlay case final overlay?)
                            Positioned.fill(
                              child: overlay(
                                context,
                                StageGeometry.of(constraints.biggest, least),
                              ),
                            ),
                          ...toolbar,
                        ],
                      );
                    },
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Column(
                        children: [
                          Expanded(child: him),
                          ConstrainedBox(
                            constraints: BoxConstraints(minHeight: least),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: band,
                            ),
                          ),
                        ],
                      ),
                      ...toolbar,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Puts Nico in his box ([TutorStage.nicoBox]) in the space above the band.
class _NicoPlace extends SingleChildLayoutDelegate {
  const _NicoPlace();

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(TutorStage.nicoBox(constraints.biggest).size);

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      TutorStage.nicoBox(size).topLeft;

  @override
  bool shouldRelayout(_NicoPlace oldDelegate) => false;
}
