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
  });

  /// The stage as [TutorStage] lays it out in a safe area of [size], with a
  /// band of at least [least] ([TutorStage.bandExtent]).
  factory StageGeometry.of(Size size, double least) {
    final above = math.max(0.0, size.height - least);
    final room = Size(math.max(0.0, size.width - 2 * Space.lg), above);
    final boxSize = room * TutorStage.nicoShare;
    final box = Rect.fromLTWH(
      Space.lg + (room.width - boxSize.width) / 2,
      TutorStage.boxTop(above, boxSize.height),
      boxSize.width,
      boxSize.height,
    );
    const art = TutorCharacter.artboard;
    final scale = math.min(box.width / art.width, box.height / art.height);
    final figure = Rect.fromCenter(
      center: box.center,
      width: art.width * scale,
      height: art.height * scale,
    );
    return StageGeometry(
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
      other.bandTop == bandTop;

  @override
  int get hashCode => Object.hash(size, box, figure, bandTop);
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

  /// Nico's box, as a share of the space above the band (both ways).
  /// 0.8 until 2026-12-10; smaller, so a page has more room for its words
  /// under him.
  static const nicoShare = 0.65;

  /// Where his box sits in the space above the band, from top (-1) to
  /// bottom (1): a little above the middle, so most of the room his smaller
  /// box leaves goes to the band under him. 0 (centred) until 2026-12-10.
  static const nicoAlign = -0.5;

  /// The top of his box, in a space [above] high, for a box [boxHeight]
  /// high ([nicoAlign]).
  static double boxTop(double above, double boxHeight) =>
      (above - boxHeight) * (1 + nicoAlign) / 2;

  /// How far under Nico's figure a rising band ([bandRises]) stops.
  static const figureGap = Space.sm;

  /// Where Nico's figure ends, measured from the top of the space above the
  /// band, [above]: the bottom of his artboard drawn to fit his box, centred
  /// (`TutorCharacter.artboard`).
  static double figureBottom(Size above) {
    final boxWidth = math.max(0.0, above.width - 2 * Space.lg) * nicoShare;
    final boxHeight = above.height * nicoShare;
    const art = TutorCharacter.artboard;
    final scale = math.min(boxWidth / art.width, boxHeight / art.height);
    return boxTop(above.height, boxHeight) +
        boxHeight / 2 +
        art.height * scale / 2;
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
    final him = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Align(
        alignment: const Alignment(0, nicoAlign),
        child: FractionallySizedBox(
          key: faceKey,
          widthFactor: nicoShare,
          heightFactor: nicoShare,
          child: nico,
        ),
      ),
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
