import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/light.dart';

/// How red, green and blue the page is at each of [at], with [child] on it.
Future<List<(int, int, int)>> _pixels(
  WidgetTester tester,
  GlobalKey boundary,
  List<Offset> at,
) async {
  final image = (await tester.runAsync(
    () => tester
        .renderObject<RenderRepaintBoundary>(find.byKey(boundary))
        .toImage(),
  ))!;
  final data = (await tester.runAsync(image.toByteData))!;
  final out = [
    for (final p in at)
      () {
        final i = (p.dy.round() * image.width + p.dx.round()) * 4;
        return (data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
      }(),
  ];
  image.dispose();
  return out;
}

void main() {
  group('the settling curve', () {
    test('never overshoots, starts softly and is home at the end', () {
      var last = 0.0;
      for (var t = 0.0; t <= 1; t += 0.01) {
        final v = AppMotion.settle.transform(t);
        expect(v, inInclusiveRange(last, 1.0));
        last = v;
      }
      expect(AppMotion.settle.transform(1), 1);
      // Soft off the mark: less in its first steps than easeOutCubic.
      expect(
        AppMotion.settle.transform(0.05),
        lessThan(Curves.easeOutCubic.transform(0.05)),
      );
    });
  });

  group('the wave', () {
    test('comes from behind him, only goes outward and fades; nothing of it '
        'is left at either end', () {
      expect(LightWave.fronts(0, 464), isEmpty);
      expect(LightWave.fronts(1, 464), isEmpty);
      var rim = 0.0;
      for (var t = 0.01; t < 0.8; t += 0.01) {
        final first = LightWave.fronts(t, 464).first;
        expect(first.rim, greaterThan(rim));
        expect(first.strength, inInclusiveRange(0, 1));
        rim = first.rim;
      }
      // Hardly there while it is still behind his head.
      final early = LightWave.fronts(0.03, 464).first;
      expect(early.rim, lessThan(140));
      expect(early.strength, lessThan(0.08));
      // As good as gone before it ends.
      for (final f in LightWave.fronts(0.99, 464)) {
        expect(f.strength, lessThan(0.05));
      }
    });

    test('has no edge: its light never changes much from one point to the '
        'next', () {
      for (var t = 0.05; t < 1; t += 0.05) {
        final fronts = LightWave.fronts(t, 464);
        var last = LightWave.at(Offset.zero, fronts);
        for (var y = 1.0; y < 700; y++) {
          final now = LightWave.at(Offset(0, y), fronts);
          expect((now - last).abs(), lessThan(0.03), reason: 't $t, y $y');
          last = now;
        }
      }
    });

    testWidgets('is drawn on the page round him, never over him or with '
        'reduce motion', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final wave = AnimationController(vsync: tester, value: 0.4);
      addTearDown(wave.dispose);
      final boundary = GlobalKey();
      Widget page(Animation<double>? wave, {bool reduceMotion = false}) =>
          MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduceMotion),
                child: RepaintBoundary(
                  key: boundary,
                  child: ColoredBox(
                    color: const Color(0xFFFFFFFF),
                    child: Align(
                      alignment: const Alignment(0, -0.4),
                      child: SizedBox(
                        width: 240,
                        height: 360,
                        child: AmbientGlow(
                          wave: wave,
                          child: const Center(
                            child: SizedBox(
                              width: 100,
                              height: 100,
                              child: ColoredBox(color: Color(0xFF000000)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
      // Out on the page, where his glow alone doesn't reach; and on him.
      const out = Offset(200, 560), him = Offset(200, 312);
      await tester.pumpWidget(page(null));
      final [(_, _, plain), (onHim, _, _)] = await _pixels(tester, boundary, [
        out,
        him,
      ]);
      await tester.pumpWidget(page(wave));
      await tester.pump();
      final [(_, _, lit), (stillHim, _, _)] = await _pixels(tester, boundary, [
        out,
        him,
      ]);
      expect(lit, lessThan(plain - 8), reason: 'warm light on the page');
      expect(stillHim, onHim, reason: 'behind him');
      await tester.pumpWidget(page(wave, reduceMotion: true));
      await tester.pump();
      final [(_, _, calm)] = await _pixels(tester, boundary, [out]);
      expect(calm, closeTo(plain, 1));
    });
  });

  testWidgets('words catch the wave where it is, and are themselves again '
      'after it', (tester) async {
    final wave = AnimationController(vsync: tester);
    addTearDown(wave.dispose);
    final him = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Column(
          children: [
            SizedBox(key: him, width: 200, height: 300),
            CatchesLight(
              wave: wave,
              source: him,
              ink: const Color(0xFF3B4CCA),
              light: const Color(0xFFFFFFFF),
              child: const Text('Herzlich willkommen!'),
            ),
          ],
        ),
      ),
    );
    final size = tester.getSize(find.byType(CatchesLight));
    expect(find.byType(ShaderMask), findsNothing);
    wave.value = 0.4;
    await tester.pump();
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(tester.getSize(find.byType(CatchesLight)), size);
    expect(tester.takeException(), isNull);
    wave.value = 1;
    await tester.pump();
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('a ring of light takes no room and no taps, and is only there '
      'on its way', (tester) async {
    final ring = AnimationController(vsync: tester);
    addTearDown(ring.dispose);
    final boundary = GlobalKey();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: boundary,
          child: ColoredBox(
            color: const Color(0xFFFFFFFF),
            child: Center(
              child: LightRing(
                progress: ring,
                color: const Color(0xFF2E7D5B),
                radius: 20,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.square(dimension: 80),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final box = tester.getRect(find.byType(LightRing));
    expect(box.size, const Size.square(80));
    final outside = box.centerRight + const Offset(7, 0);
    Future<int> red() async =>
        (await _pixels(tester, boundary, [outside])).single.$1;
    expect(await red(), 255);
    ring.value = 0.35;
    await tester.pump();
    expect(await red(), lessThan(245));
    expect(tester.getRect(find.byType(LightRing)), box);
    await tester.tapAt(box.center);
    await tester.tapAt(outside);
    expect(taps, 1);
    ring.value = 1;
    await tester.pump();
    expect(await red(), 255);
  });
}
