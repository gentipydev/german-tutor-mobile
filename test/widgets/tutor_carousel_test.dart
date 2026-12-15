import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_carousel.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';

/// The box `TutorStage` gives its tutor on an iPhone 17 Pro Max, about.
const _box = Size(280, 460);
const _page = 440.0;

Widget _app({
  required Animation<double> at,
  int middle = 0,
  int count = 2,
  Map<int, Animation<double>> arrivals = const {},
  Animation<double> leaving = kAlwaysDismissedAnimation,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: SizedBox.fromSize(
      size: _box,
      child: TutorCarousel(
        at: at,
        middle: middle,
        page: _page,
        arrivals: arrivals,
        leaving: leaving,
        faces: {
          for (var i = 0; i < count; i++)
            i: SizedBox.expand(key: ValueKey('face $i')),
        },
      ),
    ),
  ),
);

void main() {
  final geometry = CarouselGeometry.of(_box, _page);
  // The figure as drawn in the box, and a neighbour's head in it.
  const art = TutorCharacter.artboard;
  final unit = _box.width / art.width;

  test('the one in the middle is as every page has its tutor', () {
    expect(geometry.unit, unit);
    expect(geometry.xOf(0), 0);
    expect(geometry.scaleOf(0), 1);
    expect(geometry.inkOf(0), 1);
  });

  test('a neighbour peeks in by about 15 % of their head, smaller and '
      'fainter, on either side alike', () {
    final head = 340 * unit * CarouselGeometry.aside;
    final edge = _page / 2; // from the middle to the page's side
    final shows = edge - (geometry.xOf(1) - head / 2);
    expect(shows / head, closeTo(0.15, 1e-9));
    expect(geometry.xOf(-1), -geometry.xOf(1));
    for (final away in [-1.0, 1.0, 1.7]) {
      expect(geometry.scaleOf(away), CarouselGeometry.aside);
      expect(geometry.inkOf(away), closeTo(CarouselGeometry.faint, 1e-9));
    }
  });

  test('the next but one is off the page', () {
    final head = 340 * unit * CarouselGeometry.aside;
    expect(geometry.xOf(2) - head / 2, greaterThan(_page / 2));
  });

  testWidgets('everyone\'s eyes are at the same height, wherever they stand', (
    tester,
  ) async {
    const at = AlwaysStoppedAnimation(0.3);
    await tester.pumpWidget(_app(at: at));
    double eyes(int i) {
      final face = tester.renderObject<RenderBox>(
        find.byKey(ValueKey('face $i')),
      );
      return face
          .localToGlobal(
            _box.center(Offset.zero) + Offset(0, (256 - art.height / 2) * unit),
          )
          .dy;
    }

    expect(eyes(0), closeTo(eyes(1), 1e-6));
  });

  testWidgets('the one in the middle is drawn over the others', (tester) async {
    for (final middle in [0, 1, 2]) {
      await tester.pumpWidget(
        _app(
          at: AlwaysStoppedAnimation(middle.toDouble()),
          middle: middle,
          count: 3,
        ),
      );
      final stack = tester.widget<Stack>(find.byType(Stack));
      expect(stack.children.last.key, ValueKey(middle));
      expect(tester.getRect(find.byKey(ValueKey('face $middle'))).size, _box);
    }
  });

  testWidgets('a neighbour comes in from further out, and goes out again; the '
      'one in the middle stays', (tester) async {
    final arrival = AnimationController(vsync: tester);
    final leaving = AnimationController(vsync: tester);
    addTearDown(arrival.dispose);
    addTearDown(leaving.dispose);
    double x(int i) => tester.getCenter(find.byKey(ValueKey('face $i'))).dx;
    double ink(int i) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.byKey(ValueKey('face $i')),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    await tester.pumpWidget(
      _app(
        at: const AlwaysStoppedAnimation(0),
        arrivals: {1: arrival},
        leaving: leaving,
      ),
    );
    final middle = x(0);
    // Not here yet, but drawn: a face is only ready once it has been.
    expect(ink(1), closeTo(1 / 255, 1e-9));
    final before = x(1);
    arrival.value = 1;
    await tester.pump();
    expect(ink(1), closeTo(CarouselGeometry.faint, 1e-9));
    expect(x(1), lessThan(before));
    expect(x(1) - middle, closeTo(geometry.step, 1e-6));
    leaving.value = 1;
    await tester.pump();
    expect(x(1), closeTo(before, 1e-6));
    expect(ink(1), closeTo(1 / 255, 1e-9));
    expect(x(0), middle);
    expect(ink(0), 1);
  });
}
