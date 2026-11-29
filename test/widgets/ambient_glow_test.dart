import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/audio_lip_sync.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';

Widget _glow(ValueNotifier<double>? level, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: Center(
          child: SizedBox.square(
            dimension: 200,
            child: AmbientGlow(level: level, child: const SizedBox()),
          ),
        ),
      ),
    ),
  );
}

const _face = Key('face');

Widget _drifting(
  ValueListenable<Offset>? drift, {
  Animation<double>? reveal,
  bool reduceMotion = false,
}) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: Center(
          child: SizedBox.square(
            dimension: 200,
            child: AmbientGlow(
              drift: drift,
              reveal: reveal,
              child: const SizedBox.expand(key: _face),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _inGlow(Type type) =>
    find.descendant(of: find.byType(AmbientGlow), matching: find.byType(type));

double? _scale(WidgetTester tester) {
  final t = find.descendant(
    of: find.byType(AmbientGlow),
    matching: find.byType(Transform),
  );
  if (t.evaluate().isEmpty) return null;
  return tester.widget<Transform>(t.first).transform.getMaxScaleOnAxis();
}

void main() {
  group('smooth', () {
    const dt = Duration(milliseconds: 33);
    double run(double from, double to) => AudioLipSyncPlayer.smooth(
      from,
      to,
      dt,
      AudioLipSyncPlayer.glowAttack,
      AudioLipSyncPlayer.glowRelease,
    );

    test('rises faster than it falls', () {
      expect(run(0, 1), greaterThan(1 - run(1, 0)));
    });

    test('stays inside 0–1', () {
      expect(run(0.5, 7), inInclusiveRange(0, 1));
      expect(run(0.5, -3), inInclusiveRange(0, 1));
    });
  });

  testWidgets('no level: the glow is static', (tester) async {
    await tester.pumpWidget(_glow(null));
    expect(_scale(tester), isNull);
  });

  testWidgets('level swells the glow', (tester) async {
    final level = ValueNotifier(0.0);
    addTearDown(level.dispose);
    await tester.pumpWidget(_glow(level));
    expect(_scale(tester), 1);
    level.value = 1;
    await tester.pump();
    expect(_scale(tester), closeTo(1 + AmbientGlow.swell, 1e-9));
  });

  testWidgets('reduce motion ignores the level', (tester) async {
    final level = ValueNotifier(1.0);
    addTearDown(level.dispose);
    await tester.pumpWidget(_glow(level, reduceMotion: true));
    expect(_scale(tester), isNull);
  });

  testWidgets('drift moves the glow, never the face', (tester) async {
    final drift = ValueNotifier(Offset.zero);
    addTearDown(drift.dispose);
    await tester.pumpWidget(_drifting(drift));
    final face = tester.getRect(find.byKey(_face));

    drift.value = const Offset(0.06, -0.03);
    await tester.pump();
    final shift = tester.widget<FractionalTranslation>(
      _inGlow(FractionalTranslation),
    );
    expect(shift.translation, const Offset(0.06, -0.03));
    expect(tester.getRect(find.byKey(_face)), face);
  });

  testWidgets('reduce motion ignores the drift', (tester) async {
    final drift = ValueNotifier(const Offset(0.06, 0));
    addTearDown(drift.dispose);
    await tester.pumpWidget(_drifting(drift, reduceMotion: true));
    expect(_inGlow(FractionalTranslation), findsNothing);
  });

  testWidgets('reveal fades the glow in, not the face', (tester) async {
    final reveal = AnimationController(vsync: const TestVSync());
    addTearDown(reveal.dispose);
    await tester.pumpWidget(_drifting(null, reveal: reveal));
    final fade = _inGlow(FadeTransition);
    expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
    expect(
      find.descendant(of: fade, matching: find.byKey(_face)),
      findsNothing,
    );

    reveal.value = 1;
    await tester.pump();
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
  });
}
