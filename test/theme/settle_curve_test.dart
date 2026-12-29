// The app's one curve, a spring without a bounce; and as it goes on from something that
// is on its way already (2026-12-29).
import 'package:flutter/physics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';

void main() {
  const time = Duration(milliseconds: 610);

  /// How fast [curve] goes at [t], if it has [way] to go in [time].
  double speed(SettleCurve curve, double t, double way) =>
      (curve.transform(t + 1e-4) - curve.transform(t)) /
      1e-4 *
      way /
      (time.inMilliseconds / 1000);

  test('from rest it is that of a critically damped spring', () {
    final spring = SpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: 170, ratio: 1),
      0,
      1,
      0,
    );
    for (var t = 0.0; t <= 1; t += 0.05) {
      expect(
        AppMotion.settle.transform(t),
        closeTo(spring.x(t * time.inMilliseconds / 1000), 0.01),
      );
    }
  });

  test('what goes already begins as fast as it goes, and settles the same '
      'way: on the spot, and never past it', () {
    for (final way in [-300.0, -12.0, 40.0, 180.0]) {
      for (final share in [0.0, 0.2, 0.5, 0.9]) {
        // (So fast at the most that it wouldn't go too far: eight times its way in
        // [time].)
        final goes = share * 8 * way / (time.inMilliseconds / 1000);
        final curve = SettleCurve.going(goes, way: way, time: time);
        expect(speed(curve, 0, way), closeTo(goes, goes.abs() * 0.02 + 2));
        expect(curve.transform(1), 1);
        var before = 0.0;
        for (var t = 0.0; t < 1; t += 0.01) {
          final now = curve.transform(t);
          expect(now, inInclusiveRange(before, 1));
          before = now;
        }
      }
    }
  });

  test('much too fast it only doesn\'t go too far; the other way, or with no '
      'way left, it begins from rest', () {
    final fast = SettleCurve.going(9000, way: 20, time: time);
    for (var t = 0.0; t <= 1; t += 0.01) {
      expect(fast.transform(t), inInclusiveRange(0, 1));
    }
    for (final curve in [
      SettleCurve.going(-200, way: 50, time: time),
      SettleCurve.going(200, way: 0, time: time),
    ]) {
      for (var t = 0.0; t <= 1; t += 0.1) {
        expect(curve.transform(t), AppMotion.settle.transform(t));
      }
    }
  });
}
