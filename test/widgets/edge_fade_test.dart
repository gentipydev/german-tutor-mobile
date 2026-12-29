import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/edge_fade.dart';

/// Something that scrolls fades out where it goes on, and only there.
void main() {
  const window = Size(100, 200);
  // (Room under it, to see what stands there.)
  const under = 60.0;
  final all = GlobalKey();
  late ScrollController scroll;

  // Its window was so tall before ([from]), with so much [behind] its edge, and [opens]
  // now.
  Future<void> open(
    WidgetTester tester,
    double tall, {
    double opens = 1,
    double from = 0,
    double behind = 0,
    bool below = true,
  }) async {
    scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: all,
            child: Padding(
              padding: const EdgeInsets.only(bottom: under),
              child: SizedBox.fromSize(
                size: window,
                child: EdgeFade(
                  below: below,
                  opens: AlwaysStoppedAnimation(opens),
                  from: from,
                  behind: behind,
                  child: SingleChildScrollView(
                    controller: scroll,
                    clipBehavior: !below || opens < 1 && from > window.height
                        ? Clip.none
                        : Clip.hardEdge,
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
      ),
    );
    await tester.pump();
  }

  /// How much of it is there down its middle, from 0 to 1, and so far down.
  Future<List<double>> there(WidgetTester tester, {double? to}) async {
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
      for (var y = 0; y < (to ?? window.height); y++)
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

  group('where the window has another lower edge than before', () {
    /// Down to where something is to be seen, with what shows of it further down.
    Future<double> end(WidgetTester tester, List<double> now) async {
      final last = now.lastIndexWhere((it) => it > 0.02);
      expect(now.skip(last + 1), everyElement(lessThan(0.02)));
      return last + 1.0;
    }

    testWidgets('taller, it opens: first it looks as it did, then that edge '
        'begins to fade, then what is further down comes in', (tester) async {
      Future<List<double>> at(double opens) async {
        await open(tester, 500, from: 120, behind: 6, opens: opens);
        return there(tester, to: window.height + under);
      }

      var now = await at(0);
      expect(await end(tester, now), 120);
      // (A quarter of what it takes to fade out was behind it.)
      expect(now[119], moreOrLessEquals(0.75, epsilon: 0.05));
      now = await at(1 / 6);
      expect(await end(tester, now), closeTo(120, 1));
      expect(now[119], lessThan(0.1));
      now = await at(1 / 3);
      expect(await end(tester, now), closeTo(120, 1));
      fades(now.take(120).toList().reversed);
      var before = 120.0;
      for (final t in [0.4, 0.5, 0.7]) {
        now = await at(t);
        final its = await end(tester, now);
        expect(its, inExclusiveRange(before, window.height));
        fades(now.take(its.toInt()).toList().reversed);
        before = its;
      }
      now = await at(1);
      expect(await end(tester, now), closeTo(window.height, 1));
      fades(now.take(200).toList().reversed);
    });

    testWidgets(
      'where nothing can be behind its lower edge it opens past that: the '
      'light around a sheet comes with it, and not all at once in the end',
      (tester) async {
        // (20 of it stand under the window.)
        final all = window.height + 20;
        var before = 120.0;
        for (final t in [0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]) {
          await open(tester, all, from: 120, behind: 6, opens: t, below: false);
          final now = await there(tester, to: window.height + under);
          final its = await end(tester, now);
          expect(its, inInclusiveRange(before, all));
          before = its;
          if (t >= 0.9) isWhole(now.take(all.toInt() - 1));
        }
        expect(before, all);
      },
    );

    testWidgets('less tall, it closes in the first third: what stood under it '
        'has gone when something else comes there', (tester) async {
      var before = 240.0;
      for (final t in [0.0, 0.1, 0.2, 1 / 3, 0.7]) {
        await open(tester, 500, from: 240, opens: t);
        final now = await there(tester, to: window.height + under);
        final its = await end(tester, now);
        if (t == 0) {
          expect(its, 240);
          isWhole(now.take(240));
        } else if (t < 1 / 3) {
          expect(its, inExclusiveRange(window.height, before));
        } else {
          expect(its, closeTo(window.height, 1));
          fades(now.take(200).toList().reversed);
        }
        before = its;
      }
    });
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
