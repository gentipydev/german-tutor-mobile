import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

const _face = Key('face');
const _band = Key('band');

/// A stage whose band holds a box [band] tall (a tappable one, with
/// [onTap]), and maybe a toolbar.
Future<void> _stage(
  WidgetTester tester, {
  required double band,
  bool toolbar = false,
  double textScale = 1,
  bool bandRises = false,
  VoidCallback? onTap,
}) async {
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: TutorStage(
        nico: const SizedBox.expand(key: _face),
        band: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(key: _band, height: band, width: 100),
        ),
        top: toolbar ? const SizedBox(height: 48, width: 440) : null,
        bandRises: bandRises,
      ),
    ),
  );
}

void main() {
  _overlayTests();

  testWidgets('the band keeps its least room: a page with less in it '
      'leaves Nico where he is', (tester) async {
    await _stage(tester, band: 40);
    final small = tester.getRect(find.byKey(_face));
    await _stage(tester, band: 150, toolbar: true);
    expect(tester.getRect(find.byKey(_face)), small);
  });

  testWidgets('a page that needs more room under him takes it from him', (
    tester,
  ) async {
    await _stage(tester, band: 40);
    final rest = tester.getRect(find.byKey(_face));
    await _stage(tester, band: 400);
    final busy = tester.getRect(find.byKey(_face));
    expect(busy.height, lessThan(rest.height));
    expect(busy.bottom, lessThan(rest.bottom));
  });

  testWidgets('the least room grows with the learner\'s text size', (
    tester,
  ) async {
    await _stage(tester, band: 0);
    final normal = tester.getRect(find.byKey(_face));
    await _stage(tester, band: 0, textScale: 1.5);
    expect(tester.getRect(find.byKey(_face)).height, lessThan(normal.height));
  });

  testWidgets('Nico stands in his share of the space above the band, grown, '
      'inside the side margins', (tester) async {
    await _stage(tester, band: 0);
    final box = tester.getRect(find.byKey(_face));
    final context = tester.element(find.byKey(_face));
    final above = 956 - TutorStage.bandExtent(context);
    const share = TutorStage.nicoShare * TutorStage.nicoGrowth;
    expect(box.width, moreOrLessEquals((440 - 2 * 24) * share));
    expect(box.height, moreOrLessEquals(above * share));
    expect(box.center.dx, moreOrLessEquals(220));
    expect(box.left, greaterThanOrEqualTo(24));
  });

  test('he grows up from where his figure ends: nothing under him moves, and '
      'his hair keeps clear of the top row', () {
    for (final width in [360.0, 375.0, 390.0, 402.0, 440.0, 834.0]) {
      for (var height = 250.0; height < 900; height += 10) {
        final above = Size(width, height);
        final where = '$width×$height';
        final grown = TutorStage.grownBy(above);
        expect(grown, inInclusiveRange(1, TutorStage.nicoGrowth));
        final box = TutorStage.nicoBox(above);
        const art = Size(400, 584);
        final unit = [
          box.width / art.width,
          box.height / art.height,
        ].reduce((a, b) => a < b ? a : b);
        final figure = Rect.fromCenter(
          center: box.center,
          width: art.width * unit,
          height: art.height * unit,
        );
        expect(
          figure.bottom,
          moreOrLessEquals(TutorStage.figureBottom(above)),
          reason: where,
        );
        // Where there isn't the room for it, he stays as he was.
        if (grown > 1) {
          expect(
            figure.top + 16 * unit,
            greaterThanOrEqualTo(TutorStage.headroom - 0.01),
            reason: where,
          );
        }
      }
    }
  });

  testWidgets('what is said in a call has the same room under him whatever '
      'the band holds, and takes none from him', (tester) async {
    tester.view.physicalSize = const Size(440, 956) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const words = Key('words'), offer = Key('offer');
    final place = AnimationController(vsync: tester);
    addTearDown(place.dispose);
    Future<void> show({required double band, bool said = true}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: TutorStage(
              place: place,
              nico: const SizedBox.expand(key: _face),
              band: SizedBox(key: _band, height: band, width: 100),
              underFigure: const SizedBox.expand(key: offer),
              captions: said ? const SizedBox.expand(key: words) : null,
              captionsEnd: 201,
            ),
          ),
        );

    await show(band: 176, said: false);
    final him = tester.getRect(find.byKey(_face));
    final figure = tester.getRect(find.byKey(offer)).top;
    await show(band: 176);
    final room = tester.getRect(find.byKey(words));
    expect(tester.getRect(find.byKey(_face)), him);
    // From under his figure down to so far above the bottom.
    expect(room.top, figure);
    expect(room.bottom, 956 - 201);
    expect(room.width, 440);
    await show(band: 100);
    expect(tester.getRect(find.byKey(words)), room);
    expect(tester.getRect(find.byKey(_face)), him);
  });

  testWidgets('a rising band leaves Nico exactly where he is, and reaches up '
      'to just under his figure, never over it', (tester) async {
    await _stage(tester, band: 40);
    final rest = tester.getRect(find.byKey(_face));
    for (final band in [40.0, 250.0, 2000.0]) {
      await _stage(tester, band: band, bandRises: true);
      expect(tester.getRect(find.byKey(_face)), rest);
    }
    // Asking for far more: it gets the room from under his figure (the
    // artboard drawn to fit his box, centred) to the bottom, and no more.
    final room = tester.getRect(find.byKey(_band));
    final context = tester.element(find.byKey(_face));
    final above = 956 - TutorStage.bandExtent(context);
    final figure = TutorStage.figureBottom(Size(440, above));
    expect(room.top, moreOrLessEquals(figure + TutorStage.figureGap));
    expect(room.bottom, 956);
    // His figure ends inside his box, under its middle.
    expect(figure, lessThanOrEqualTo(rest.bottom));
    expect(figure, greaterThan(rest.center.dy));
  });

  testWidgets('what a rising band holds takes taps, even above the room a '
      'band usually has', (tester) async {
    var taps = 0;
    await _stage(tester, band: 260, bandRises: true, onTap: () => taps++);
    final band = tester.getRect(find.byKey(_band));
    final context = tester.element(find.byKey(_face));
    expect(band.top, lessThan(956 - TutorStage.bandExtent(context)));
    await tester.tapAt(band.topCenter + const Offset(0, 5));
    expect(taps, 1);
  });

  testWidgets('a rising band\'s room grows with the text size as his shrinks', (
    tester,
  ) async {
    await _stage(tester, band: 2000, bandRises: true);
    final normal = tester.getRect(find.byKey(_band)).height;
    await _stage(tester, band: 2000, bandRises: true, textScale: 1.5);
    expect(tester.getRect(find.byKey(_band)).height, greaterThan(normal));
  });
}

void _overlayTests() {
  for (final (size, padding) in [
    (const Size(440, 956), const EdgeInsets.only(top: 59, bottom: 34)),
    (const Size(375, 667), const EdgeInsets.only(top: 20)),
    (const Size(834, 1194), const EdgeInsets.only(top: 24, bottom: 20)),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('the overlay is told where Nico and the band are '
          '(${size.width.toInt()}×${size.height.toInt()}, text ×$textScale)', (
        tester,
      ) async {
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(
          top: padding.top * 3,
          bottom: padding.bottom * 3,
        );
        addTearDown(tester.view.reset);
        StageGeometry? told;
        const faceKey = Key('box');
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: TutorStage(
              faceKey: faceKey,
              bandRises: true,
              nico: const SizedBox.expand(),
              band: const SizedBox(key: _band, height: 900, width: 10),
              overlay: (context, geometry) {
                told = geometry;
                return const Stack();
              },
            ),
          ),
        );
        final geometry = told!;
        final safeTop = padding.top;
        final box = tester.getRect(find.byKey(faceKey));
        expect(
          geometry.box.shift(Offset(0, safeTop)),
          rectMoreOrLessEquals(box),
        );
        expect(
          geometry.size,
          Size(size.width, size.height - padding.top - padding.bottom),
        );
        // The figure is the artboard fitted in the box, centred.
        expect(
          geometry.figure.center,
          offsetMoreOrLessEquals(geometry.box.center),
        );
        expect(
          geometry.figure.width / geometry.figure.height,
          moreOrLessEquals(400 / 584),
        );
        expect(
          geometry.figure.width <= geometry.box.width + 0.01 &&
              geometry.figure.height <= geometry.box.height + 0.01,
          isTrue,
        );
        // A band taller than the room starts where the stage says it may.
        final band = tester.getRect(find.byKey(_band));
        expect(
          band.top,
          greaterThanOrEqualTo(geometry.bandTop + safeTop - 0.01),
        );
        expect(
          geometry.bandTop,
          moreOrLessEquals(geometry.figure.bottom + TutorStage.figureGap),
        );
      });
    }
  }
}
