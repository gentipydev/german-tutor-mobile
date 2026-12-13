import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_follow.dart';

/// The head turned aside by [x] units, down by [y] and leaning [degrees]
/// about the neck, as the Rive file moves it.
HeadPose head({double x = 0, double y = 0, double degrees = 0}) {
  final r = degrees * math.pi / 180;
  final c = math.cos(r), s = math.sin(r);
  // Turn stands 165 units over the point the head tilts about.
  return HeadPose(c, s, -s, c, 199 + 165 * s + x, 292 + 165 * (1 - c) + y);
}

double ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Plays [pose] (of the time) for [seconds] at [fps], and what it gave.
List<({double t, double x, double y, double l, double r})> play(
  HeadPose Function(double t) pose, {
  double seconds = 3,
  double fps = 60,
  double strength = 1,
}) {
  final follow = HeadFollow(strength: strength);
  final out = <({double t, double x, double y, double l, double r})>[];
  for (var i = 0; i <= seconds * fps; i++) {
    final t = i / fps;
    follow.advance(i == 0 ? 0 : 1 / fps, pose(t));
    out.add((
      t: t,
      x: follow.hairX,
      y: follow.hairY,
      l: follow.shoulderL,
      r: follow.shoulderR,
    ));
  }
  return out;
}

HeadPose tilt(double t) => head(degrees: 4.5 * ease(t / 0.4));

void main() {
  group('HeadPose', () {
    test('a point goes into the drawing and back', () {
      final pose = head(x: 7, y: -3, degrees: 4);
      final back = pose.from(pose.at(const Offset(30, -80)));
      expect(back.dx, closeTo(30, 1e-6));
      expect(back.dy, closeTo(-80, 1e-6));
      expect(pose.lean, closeTo(4, 1e-6));
    });

    test('at rest the crown and the eyes are where the file draws them', () {
      expect(HeadPose.rest.at(HeadPose.crown), const Offset(190, 40));
      expect(HeadPose.rest.at(HeadPose.eyes), const Offset(199, 256));
    });
  });

  group('HeadFollow', () {
    test('a still head moves nothing', () {
      for (final f in play((_) => HeadPose.rest)) {
        expect([f.x, f.y, f.l, f.r], everyElement(0));
      }
    });

    test('the hair trails a tilt, swings past once, less far, and rests', () {
      final run = play(tilt);
      final least = run.map((f) => f.x).reduce(math.min);
      final most = run.map((f) => f.x).reduce(math.max);
      // The head goes right: the tips stay behind on the left first.
      expect(least, lessThan(-0.6));
      expect(
        run.firstWhere((f) => f.x == least).t,
        lessThan(run.firstWhere((f) => f.x == most).t),
      );
      expect(most, greaterThan(0.1));
      expect(most, lessThan(-least * 0.8));
      var turns = 0;
      var side = 0;
      for (final f in run) {
        if (f.x.abs() < 0.08) continue;
        final now = f.x.sign.toInt();
        if (side != 0 && now != side) turns++;
        side = now;
      }
      expect(turns, 1);
      for (final f in run.where((f) => f.t > 0.4 + 0.6)) {
        expect(f.x.abs(), lessThan(0.08), reason: 'at ${f.t} s');
      }
    });

    test('however hard he is moved, the tips stay within their reach', () {
      final wild = math.Random(4);
      var x = 0.0, y = 0.0;
      for (final f in play((_) {
        x = (x + wild.nextDouble() * 40 - 20).clamp(-60.0, 60.0);
        y = (y + wild.nextDouble() * 20 - 10).clamp(-30.0, 30.0);
        return head(x: x, y: y, degrees: wild.nextDouble() * 10 - 5);
      }, seconds: 10)) {
        expect([f.x, f.y, f.l, f.r], everyElement(inInclusiveRange(-1, 1)));
      }
    });

    test('a nod lifts the tips a little as the head goes down', () {
      final run = play((t) => head(y: 6 * ease(t / 0.6)));
      final most = run.map((f) => f.y).reduce(math.max);
      expect(most, inInclusiveRange(0.15, 0.6));
      expect(run.first.x, 0);
    });

    test('the same motion looks the same at 60 and at 120 frames a second', () {
      final slow = play(tilt, fps: 60), fast = play(tilt, fps: 120);
      for (var i = 0; i < slow.length; i++) {
        expect(slow[i].x, closeTo(fast[i * 2].x, 0.06));
        expect(slow[i].r, closeTo(fast[i * 2].r, 0.02));
      }
    });

    test('the shoulder he leans to comes up, the other gives, and they hold '
        'as long as he does', () {
      final right = play(tilt).last;
      expect(right.r * 4, closeTo(4.5 * HeadFollow.shoulderUp, 0.1));
      expect(right.l * 4, closeTo(-4.5 * HeadFollow.shoulderDown, 0.1));
      final left = play((t) => head(degrees: -4.5 * ease(t / 0.4))).last;
      expect(left.l, closeTo(right.r, 0.01));
      expect(left.r, closeTo(right.l, 0.01));
    });

    test('the shoulders come after the head and never past their place', () {
      final run = play(tilt);
      final end = run.last.r;
      expect(run.firstWhere((f) => f.t >= 0.3).r, lessThan(end * 0.7));
      for (final f in run) {
        expect(f.r, lessThanOrEqualTo(end * 1.02));
      }
    });

    test('a pause of the app is no motion', () {
      final follow = HeadFollow()
        ..advance(0, HeadPose.rest)
        ..advance(1 / 60, HeadPose.rest)
        ..advance(2, head(x: 12));
      expect(follow.hairX, 0);
      follow.advance(1 / 60, head(x: 12));
      expect(follow.hairX, 0);
    });

    test('strength 0 turns it off; reset puts everything at rest', () {
      for (final f in play(tilt, strength: 0)) {
        expect([f.x, f.y, f.l, f.r], everyElement(0));
      }
      final follow = HeadFollow()..advance(0, HeadPose.rest);
      for (var i = 1; i < 20; i++) {
        follow.advance(1 / 60, tilt(i / 60));
      }
      expect(follow.hairX, isNot(0));
      follow.reset();
      expect([
        follow.hairX,
        follow.hairY,
        follow.shoulderL,
        follow.shoulderR,
      ], everyElement(0));
    });
  });

  group('EarWiggle', () {
    test('knows an ear from the face, also with the head turned', () {
      expect(EarWiggle.at(const Offset(25, 290), HeadPose.rest), TutorEar.left);
      expect(
        EarWiggle.at(const Offset(355, 290), HeadPose.rest),
        TutorEar.right,
      );
      for (final face in const [
        Offset(199, 290),
        Offset(90, 290),
        Offset(300, 290),
        Offset(40, 120),
        Offset(355, 450),
      ]) {
        expect(EarWiggle.at(face, HeadPose.rest), isNull, reason: '$face');
      }
      // Turned right, the left ear has moved along.
      expect(EarWiggle.at(const Offset(68, 290), HeadPose.rest), isNull);
      expect(EarWiggle.at(const Offset(68, 290), head(x: 12)), TutorEar.left);
    });

    test('swings three times, fading, and rests', () {
      final ears = EarWiggle()..start(TutorEar.left);
      final seen = <double>[];
      while (ears.playing) {
        ears.advance(1 / 240);
        seen.add(ears.left);
        expect(ears.right, 0);
      }
      expect(seen.length, closeTo(0.6 * 240, 2));
      expect(seen.last, 0);
      expect(seen.reduce(math.max), inInclusiveRange(0.7, 1));
      var crossings = 0;
      for (var i = 1; i < seen.length; i++) {
        if (seen[i - 1] * seen[i] < 0) crossings++;
      }
      expect(crossings, inInclusiveRange(4, 6));
      final early = seen.take(48).map((v) => v.abs()).reduce(math.max);
      final late = seen.skip(96).map((v) => v.abs()).reduce(math.max);
      expect(late, lessThan(early * 0.4));
    });

    test('the right ear swings in the mirror', () {
      final left = EarWiggle()..start(TutorEar.left);
      final right = EarWiggle()..start(TutorEar.right);
      for (var i = 0; i < 20; i++) {
        left.advance(1 / 60);
        right.advance(1 / 60);
        expect(right.right, -left.left);
      }
    });
  });
}
