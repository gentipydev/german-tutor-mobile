import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

const _face = Key('face');

/// A stage whose band holds a box [band] tall, and maybe a toolbar.
Future<void> _stage(
  WidgetTester tester, {
  required double band,
  bool toolbar = false,
  double textScale = 1,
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
        band: SizedBox(height: band, width: 100),
        top: toolbar ? const SizedBox(height: 48, width: 440) : null,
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
}
