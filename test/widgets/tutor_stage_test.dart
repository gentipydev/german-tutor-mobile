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

  testWidgets('Nico stands in 80 % of the space above the band, inside the '
      'side margins', (tester) async {
    await _stage(tester, band: 0);
    final box = tester.getRect(find.byKey(_face));
    final context = tester.element(find.byKey(_face));
    final band = TutorStage.bandExtent(context);
    expect(box.width, moreOrLessEquals((440 - 2 * 24) * TutorStage.nicoShare));
    expect(box.height, moreOrLessEquals((956 - band) * TutorStage.nicoShare));
    expect(box.center.dx, moreOrLessEquals(220));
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
