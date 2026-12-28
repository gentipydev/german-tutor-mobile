import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/edge_fade.dart';

/// Something that scrolls fades out where it goes on, and only there.
void main() {
  const window = Size(100, 200);
  final all = GlobalKey();
  late ScrollController scroll;

  Future<void> open(WidgetTester tester, double tall) async {
    scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: all,
            child: SizedBox.fromSize(
              size: window,
              child: EdgeFade(
                child: SingleChildScrollView(
                  controller: scroll,
                  child: ColoredBox(
                    color: const Color(0xFF000000),
                    child: SizedBox(height: tall, width: window.width),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// How much of it is there down its middle, from 0 to 1.
  Future<List<double>> there(WidgetTester tester) async {
    await tester.pump();
    final page =
        all.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await page.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!;
    });
    return [
      for (var y = 0; y < window.height; y++)
        bytes!.getUint8((y * window.width.toInt() + 50) * 4 + 3) / 255,
    ];
  }

  /// It comes in over [EdgeFade.reach] from an edge it goes on behind.
  void fades(Iterable<double> fromTheEdge) {
    final edge = fromTheEdge.take(EdgeFade.reach.toInt()).toList();
    expect(edge.first, lessThan(0.06));
    for (var i = 1; i < edge.length; i++) {
      expect(edge[i], greaterThanOrEqualTo(edge[i - 1]));
    }
    expect(edge.last, greaterThan(0.9));
  }

  void isWhole(Iterable<double> there) => expect(there, everyElement(1));

  testWidgets('what fits is all there', (tester) async {
    await open(tester, window.height);
    isWhole(await there(tester));
  });

  testWidgets('longer than its window it fades where it goes on: below at '
      'first, on both sides on the way, above in the end', (tester) async {
    await open(tester, 500);
    var now = await there(tester);
    isWhole(now.take(150));
    fades(now.reversed);
    scroll.jumpTo(150);
    now = await there(tester);
    fades(now);
    isWhole(now.skip(30).take(140));
    fades(now.reversed);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    now = await there(tester);
    fades(now);
    isWhole(now.skip(50));
  });

  testWidgets('a little more than its window it fades a little', (
    tester,
  ) async {
    await open(tester, window.height + EdgeFade.reach / 2);
    final now = await there(tester);
    isWhole(now.take(150));
    expect(now.last, inExclusiveRange(0.4, 0.65));
  });
}
