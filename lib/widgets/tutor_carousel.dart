import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'tutor_character.dart';

/// Where the tutors of a carousel stand: one in the middle, exactly where and
/// as big as every page has its tutor (`TutorStage`); the next one on each
/// side at the page's edge, a little smaller and fainter, as someone standing
/// a step back, their eyes at the same height.
///
/// "Away" is how far a tutor is from the middle, in tutors: 0 in the middle,
/// −1 the neighbour on the left, 1 the one on the right, anything between
/// while the learner swipes.
@immutable
class CarouselGeometry {
  const CarouselGeometry({required this.page, required this.unit});

  /// The carousel in a box of [box] (the tutor's, from `TutorStage`) on a page
  /// [page] wide.
  factory CarouselGeometry.of(Size box, double page) {
    const art = TutorCharacter.artboard;
    return CarouselGeometry(
      page: page,
      unit: math.min(box.width / art.width, box.height / art.height),
    );
  }

  /// The page's width.
  final double page;

  /// Points per artboard unit, as the tutor in the middle is drawn.
  final double unit;

  /// A neighbour's size, against the one in the middle.
  static const aside = 0.86;

  /// How much of a neighbour's ink is left.
  static const faint = 0.55;

  /// How much of a neighbour's head shows at the page's edge.
  static const peek = 0.15;

  /// How wide a tutor's head is with its hair, and how high their eyes are, in
  /// artboard units: the same for every tutor (`TutorFigure`).
  static const _head = 340.0, _eyes = 256.0;

  /// How much further out the neighbours are before they come in, and once
  /// they've left, in [step]s.
  static const _out = 0.3;

  /// From one tutor to the next.
  double get step => page / 2 + _head * unit * aside * (0.5 - peek);

  /// How far right of the middle a tutor [away] is.
  double xOf(double away) => away * step;

  double scaleOf(double away) => 1 - (1 - aside) * math.min(1, away.abs());

  double inkOf(double away) => 1 - (1 - faint) * math.min(1, away.abs());

  /// What a tutor is scaled about: their eyes, measured from the middle of
  /// their box.
  Offset get eyes =>
      Offset(0, (_eyes - TutorCharacter.artboard.height / 2) * unit);

  @override
  bool operator ==(Object other) =>
      other is CarouselGeometry && other.page == page && other.unit == unit;

  @override
  int get hashCode => Object.hash(page, unit);
}

/// The tutors side by side ([CarouselGeometry]), in the box `TutorStage` gives
/// its one tutor; the neighbours are drawn past its sides. Only lays them out:
/// the page moves [at] and says who is here.
class TutorCarousel extends StatelessWidget {
  const TutorCarousel({
    super.key,
    required this.at,
    required this.middle,
    required this.page,
    required this.faces,
    this.arrivals = const {},
    this.leaving = kAlwaysDismissedAnimation,
  });

  /// Which tutor is in the middle, also between two.
  final Animation<double> at;

  /// The one nearest to it: drawn over the others.
  final int middle;

  /// The page's width.
  final double page;

  /// The tutors that are here, by their place.
  final Map<int, Widget> faces;

  /// How far each has come in (0–1) from a little further out; one that isn't
  /// in it is in place.
  final Map<int, Animation<double>> arrivals;

  /// How far all but the one in the middle have gone out again (0–1).
  final Animation<double> leaving;

  /// Nobody here is ever quite invisible: a face is only drawn, and so only
  /// ready to be shown, while it has some ink (`TutorCharacter.onShown`).
  static const _unseen = 1 / 255;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final geometry = CarouselGeometry.of(box.biggest, page);
      final order = faces.keys.toList()
        ..sort((a, b) {
          final far = (b - middle).abs().compareTo((a - middle).abs());
          return far != 0 ? far : a.compareTo(b);
        });
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          for (final i in order)
            _Standing(
              key: ValueKey(i),
              place: i,
              at: at,
              arrival: arrivals[i] ?? kAlwaysCompleteAnimation,
              leaving: leaving,
              geometry: geometry,
              child: faces[i]!,
            ),
        ],
      );
    },
  );
}

/// One tutor in their place.
class _Standing extends StatelessWidget {
  const _Standing({
    super.key,
    required this.place,
    required this.at,
    required this.arrival,
    required this.leaving,
    required this.geometry,
    required this.child,
  });

  final int place;
  final Animation<double> at, arrival, leaving;
  final CarouselGeometry geometry;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([at, arrival, leaving]),
    child: child,
    builder: (context, child) {
      final away = place - at.value;
      // The one in the middle neither comes in nor goes out from the side.
      final aside = math.min(1.0, away.abs());
      final out = math.max(1 - arrival.value, leaving.value * aside);
      final scale = geometry.scaleOf(away);
      return Opacity(
        opacity: (geometry.inkOf(away) * (1 - out)).clamp(
          TutorCarousel._unseen,
          1.0,
        ),
        child: Transform.translate(
          offset: Offset(
            geometry.xOf(away * (1 + CarouselGeometry._out * out)),
            0,
          ),
          child: Transform.scale(
            scale: scale,
            origin: geometry.eyes,
            child: child,
          ),
        ),
      );
    },
  );
}
