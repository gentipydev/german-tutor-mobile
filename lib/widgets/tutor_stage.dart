import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'ambient_backdrop.dart';
import 'sign_in_button.dart';
import 'tutor_character.dart';

/// A page with Nico on it: the wash, Nico in the middle, the page's own words
/// and controls in a band under him, and optionally a row along the top.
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
  });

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

  /// Nico's box, as a share of the space above the band (both ways).
  static const nicoShare = 0.8;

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
    return above.height / 2 + art.height * scale / 2;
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
      child: Center(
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
