import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/system_bars.dart';
import '../theme/theme_context.dart';
import 'ambient_backdrop.dart';
import 'sign_in_button.dart';
import 'tutor_character.dart';
import 'tutor_placement.dart';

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
    this.place,
    this.collapse,
    this.firstInBar = false,
    this.portraitContent,
    this.underFigure,
    this.captions,
    this.captionsEnd = 0,
  }) : assert(overlay == null || bandRises, 'an overlay needs bandRises'),
       assert(
         place == null || (!bandRises && overlay == null),
         'a page with a portrait lays its own things out (portraitContent)',
       ),
       assert(collapse == null || place != null, 'collapse needs a place'),
       assert(
         (underFigure == null && captions == null) || place != null,
         'underFigure and captions are laid out with a place',
       );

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

  /// Where the tutor is, from their place on the stage (0) to the round
  /// portrait at the top left (1, [PortraitGeometry]): the pages that need
  /// the room (the menu, the settings, the notebook) move them there and
  /// back in one continuous motion, the same face all the way
  /// ([TutorPlacement]). Null: always on the stage, laid out as before.
  ///
  /// With a place, the tutor is drawn over the [band] and the
  /// [portraitContent], and their stage box is the one the plain stage
  /// gives them, so at 0 they are exactly where every other page has them.
  final Animation<double>? place;

  /// How far the portrait has gone up into the bar (0–1,
  /// [PortraitGeometry.at]): the settings, scrolled.
  final ValueListenable<double>? collapse;

  /// Gone up, the portrait is the first thing in the bar: the page has no back
  /// button there (the notebook: its × is on the right).
  final bool firstInBar;

  /// With a [place]: the page's own things around the portrait, over the
  /// whole safe area, under the tutor and the [top] row.
  final Widget Function(BuildContext context, PortraitGeometry geometry)?
  portraitContent;

  /// With a [place]: words in the free space under the tutor's figure, down
  /// to the band ([figureGap] under the figure, as a rising band starts),
  /// in a box exactly that size. It takes no room: the band and the tutor
  /// are laid out as without it, so neither moves for it (the tutor page's
  /// minutes, 2026-12-18). Drawn last, so its one button takes taps, but it
  /// never covers the figure.
  final Widget? underFigure;

  /// With a [place]: what is said in a call, in the same free space as
  /// [underFigure] but down to [captionsEnd] above the safe area's bottom,
  /// whatever the band is: in a box that is the same from the call's start to
  /// its end. It takes no room either, so the tutor stands still while the
  /// words come and go. Painted over all the rest but the [top] row.
  final Widget? captions;
  final double captionsEnd;

  /// Where [key]'s widget is on the screen, as drawn: also when the tutor
  /// it is part of is drawn smaller ([TutorPlacement]). Null if it isn't
  /// laid out.
  static Rect? drawnRect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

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
    if (place case final place?) return _withPlace(context, place, least);
    final him = CustomSingleChildLayout(
      delegate: const _NicoPlace(),
      child: SizedBox.expand(key: faceKey, child: nico),
    );
    final toolbar = [
      if (top case final top?)
        Positioned(top: 0, left: 0, right: 0, child: top),
    ];
    return ClearBars(
      paper: context.tutorColors.ambientWashBottom,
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

extension on TutorStage {
  /// The stage with a [place]: the band at the bottom as the plain stage has
  /// it, the page's own things over the safe area, and the tutor over both,
  /// on their way between the stage and the portrait.
  Widget _withPlace(
    BuildContext context,
    Animation<double> place,
    double least,
  ) {
    final collapse = this.collapse;
    return ClearBars(
      paper: context.tutorColors.ambientWashBottom,
      child: Scaffold(
        body: AmbientWash(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final geometry = PortraitGeometry.of(
                  constraints.biggest,
                  first: firstInBar,
                );
                final face = SizedBox.expand(key: faceKey, child: nico);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomMultiChildLayout(
                      delegate: _PlacedLayout(least, captionsEnd),
                      children: [
                        LayoutId(
                          id: _Slot.band,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: least),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              heightFactor: 1,
                              child: band,
                            ),
                          ),
                        ),
                        if (portraitContent case final content?)
                          LayoutId(
                            id: _Slot.content,
                            child: content(context, geometry),
                          ),
                        // Laid out in the space above the band, as the plain
                        // stage lays him out: his box follows the band.
                        LayoutId(
                          id: _Slot.him,
                          child: LayoutBuilder(
                            builder: (context, above) {
                              final box = TutorStage.nicoBox(above.biggest);
                              return AnimatedBuilder(
                                animation: Listenable.merge([place, collapse]),
                                builder: (context, face) => TutorPlacement(
                                  place: place.value,
                                  stage: box,
                                  portrait: geometry.at(collapse?.value ?? 0),
                                  child: face!,
                                ),
                                child: face,
                              );
                            },
                          ),
                        ),
                        // Over him for taps (its one button), though it
                        // never covers him: it starts under his figure.
                        if (underFigure case final under?)
                          LayoutId(id: _Slot.under, child: under),
                        if (captions case final captions?)
                          LayoutId(id: _Slot.captions, child: captions),
                      ],
                    ),
                    if (top case final top?)
                      Positioned(top: 0, left: 0, right: 0, child: top),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

enum _Slot { band, under, captions, content, him }

/// The stage with a place: the band at the bottom, at least [least] high
/// (as the plain stage's column has it); the page's own things over all of
/// it; the tutor's space above the band.
class _PlacedLayout extends MultiChildLayoutDelegate {
  _PlacedLayout(this.least, this.captionsEnd);

  final double least, captionsEnd;

  @override
  void performLayout(Size size) {
    final band = layoutChild(
      _Slot.band,
      BoxConstraints(maxWidth: size.width, maxHeight: size.height),
    );
    positionChild(_Slot.band, Offset(0, size.height - band.height));
    if (hasChild(_Slot.content)) {
      layoutChild(_Slot.content, BoxConstraints.tight(size));
      positionChild(_Slot.content, Offset.zero);
    }
    final above = math.max(0.0, size.height - band.height);
    // From under the figure (as it stands at its place on the stage) to
    // the band's top, or as far down as the captions go.
    final top = math.min(
      above,
      TutorStage.figureBottom(Size(size.width, above)) + TutorStage.figureGap,
    );
    for (final (slot, end) in [
      (_Slot.under, above),
      (_Slot.captions, size.height - captionsEnd),
    ]) {
      if (!hasChild(slot)) continue;
      layoutChild(
        slot,
        BoxConstraints.tight(Size(size.width, math.max(0.0, end - top))),
      );
      positionChild(slot, Offset(0, top));
    }
    layoutChild(_Slot.him, BoxConstraints.tight(Size(size.width, above)));
    positionChild(_Slot.him, Offset.zero);
  }

  @override
  bool shouldRelayout(_PlacedLayout oldDelegate) =>
      oldDelegate.least != least || oldDelegate.captionsEnd != captionsEnd;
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
