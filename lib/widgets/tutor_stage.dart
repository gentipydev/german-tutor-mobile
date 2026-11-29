import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'ambient_backdrop.dart';
import 'sign_in_button.dart';

/// A page with Nico on it: the wash, Nico in the middle, the page's own words
/// and controls in a band under him, and optionally a row along the top.
///
/// Every page that shows him lays him out here, so he stands in exactly the
/// same place on each and doesn't move when one page hands him to the next
/// (`TutorPresence`, `PageSwitch`). Only the screen and the learner's text
/// size decide where that is:
/// - the band keeps at least [bandExtent], whatever the page puts in it;
/// - the [top] row floats over the space above him and takes none of his.
class TutorStage extends StatelessWidget {
  const TutorStage({
    super.key,
    required this.nico,
    required this.band,
    this.top,
    this.faceKey,
  });

  /// Nico (his glow and face), sized and placed by the stage.
  final Widget nico;

  /// The page's words and controls, at the bottom of the band under him.
  final Widget band;

  /// A row along the top edge (a toolbar), over the space above him.
  final Widget? top;

  /// Goes on the box Nico stands in, to measure where his face is.
  final Key? faceKey;

  /// Nico's box, as a share of the space above the band (both ways).
  static const nicoShare = 0.8;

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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: AmbientWash(
          child: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: Center(
                          child: FractionallySizedBox(
                            key: faceKey,
                            widthFactor: nicoShare,
                            heightFactor: nicoShare,
                            child: nico,
                          ),
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: bandExtent(context),
                      ),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: band,
                      ),
                    ),
                  ],
                ),
                if (top case final top?)
                  Positioned(top: 0, left: 0, right: 0, child: top),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
