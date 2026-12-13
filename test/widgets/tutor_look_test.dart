import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_tilt.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:sensors_plus/sensors_plus.dart';

const _frame = Duration(milliseconds: 16);

void _run(TutorLook look, Duration time) {
  for (var t = Duration.zero; t < time; t += _frame) {
    look.advance(_frame);
  }
}

void main() {
  group('TutorLook', () {
    test('rests centred with nothing aiming it', () {
      final look = TutorLook(autoGlances: false);
      _run(look, const Duration(seconds: 2));
      expect(look.x, 0);
      expect(look.y, 0);
      expect(look.activeSource, isNull);
    });

    test('eases toward a target instead of jumping', () {
      final look = TutorLook(autoGlances: false)..lookAt(const Offset(1, 0));
      look.advance(_frame);
      expect(look.x, greaterThan(0));
      expect(look.x, lessThan(0.2));
      _run(look, const Duration(milliseconds: 1400));
      expect(look.x, closeTo(1, 0.01));
    });

    test('events win over touch, touch over tilt; expired targets let go', () {
      final look = TutorLook(autoGlances: false)
        ..tilt(const Offset(1, 0))
        ..touch(const Offset(0, 50), const Size(100, 100))
        ..lookAt(const Offset(0, 1));
      expect(look.activeSource, TutorLookSource.event);
      expect(look.target, const Offset(0, 1));

      _run(look, TutorLook.hold + _frame);
      expect(look.activeSource, TutorLookSource.tilt);
      expect(look.target.dx, closeTo(TutorLook.maxTilt, 1e-9));

      look.tilt(null);
      expect(look.target, Offset.zero);
    });

    test('touch maps the face box to -1..1, up positive', () {
      final look = TutorLook(autoGlances: false)
        ..touch(const Offset(100, 50), const Size(100, 100));
      expect(look.target, const Offset(1, 0));
      look.touch(const Offset(50, 0), const Size(100, 100));
      expect(look.target, const Offset(0, 1));
    });

    test('targets are limited to a rounded square: corners still reach', () {
      final look = TutorLook(autoGlances: false)
        ..touch(const Offset(100, 0), const Size(100, 100));
      final corner = math.pow(2, -0.25).toDouble();
      expect(look.target.dx, closeTo(corner, 1e-9));
      expect(look.target.dy, closeTo(corner, 1e-9));
      look.touch(const Offset(100, 50), const Size(100, 100));
      expect(look.target, const Offset(1, 0));
      look.reset();
      look.tilt(const Offset(1, 1));
      expect(look.target.dx, closeTo(corner * TutorLook.maxTilt, 1e-9));
    });

    test('pointing at the top screen corners looks up-left / up-right', () {
      const screen = Size(400, 900);
      final face = Rect.fromCenter(
        center: const Offset(200, 400),
        width: 300,
        height: 400,
      );
      final look = TutorLook(autoGlances: false)
        ..pointAt(Offset.zero, face, screen);
      expect(look.target.dx, lessThan(-0.8));
      expect(look.target.dy, greaterThan(0.8));
      look.pointAt(const Offset(400, 0), face, screen);
      expect(look.target.dx, greaterThan(0.8));
      expect(look.target.dy, greaterThan(0.8));
      look.pointAt(const Offset(200, 900), face, screen);
      expect(look.target, const Offset(0, -1));
    });

    test('the eyes lead and the head follows', () {
      final look = TutorLook(autoGlances: false)
        ..lookAt(const Offset(1, 0), duration: const Duration(seconds: 5));
      _run(look, const Duration(milliseconds: 150));
      expect(look.eyeX, greaterThan(0.85));
      expect(look.x, lessThan(0.6));
      _run(look, const Duration(seconds: 2));
      expect(look.x, closeTo(1, 0.01));
      expect(look.eyeX, closeTo(1, 0.01));
    });

    test('the head drifts home slower than it turns away', () {
      final look = TutorLook(autoGlances: false)
        ..lookAt(const Offset(1, 0), duration: const Duration(seconds: 2));
      _run(look, const Duration(milliseconds: 300));
      final out = look.x;
      _run(look, const Duration(seconds: 3));
      look.lookAt(Offset.zero, duration: Duration.zero);
      final start = look.x;
      _run(look, const Duration(milliseconds: 300));
      final back = start - look.x;
      expect(back, lessThan(out));
    });

    test('notice: the eyes snap back first, the head follows briskly', () {
      TutorLook turnedAway() {
        final look = TutorLook(autoGlances: false)
          ..lookAt(const Offset(-0.6, 0.1), duration: const Duration(days: 1));
        _run(look, const Duration(seconds: 2));
        return look;
      }

      final noticing = turnedAway()..notice();
      final drifting = turnedAway()
        ..lookAt(Offset.zero, duration: const Duration(seconds: 2));
      _run(noticing, const Duration(milliseconds: 100));
      expect(noticing.eyeX.abs(), lessThan(0.15)); // the eyes are back...
      expect(noticing.x.abs(), greaterThan(0.2)); // ...the head is following
      _run(noticing, const Duration(milliseconds: 350));
      _run(drifting, const Duration(milliseconds: 450));
      expect(noticing.x.abs(), lessThan(0.05));
      expect(drifting.x.abs(), greaterThan(0.15)); // a glance drifts home
      expect(noticing.activeSource, TutorLookSource.event);
    });

    test('idle glances switched back on wait a moment before the first', () {
      final look = TutorLook(autoGlances: false, random: math.Random(2));
      _run(look, const Duration(seconds: 10));
      look.autoGlances = true;
      _run(look, TutorLook.firstGlance - const Duration(milliseconds: 100));
      expect(look.activeSource, isNull);
      expect(look.eyeX, 0);
      var glanced = false;
      for (var i = 0; i < 600 && !glanced; i++) {
        look.advance(_frame);
        glanced = look.activeSource == TutorLookSource.auto;
      }
      expect(glanced, isTrue);
    });

    test('eyes-only glances move the eyes but not the head, never down', () {
      final look = TutorLook(random: math.Random(3));
      var eyesAlone = false;
      for (
        var t = Duration.zero;
        t < const Duration(seconds: 60);
        t += _frame
      ) {
        look.advance(_frame);
        expect(look.eyeY, greaterThanOrEqualTo(-1e-9));
        if (look.eyeX.abs() > 0.1 && look.x.abs() < 0.01) eyesAlone = true;
      }
      expect(eyesAlone, isTrue);
    });

    test('idle glances look aside or up, never down, then come back', () {
      final look = TutorLook(random: math.Random(7));
      var minY = 0.0;
      var moved = false;
      for (
        var t = Duration.zero;
        t < const Duration(seconds: 40);
        t += _frame
      ) {
        look.advance(_frame);
        minY = math.min(minY, look.target.dy);
        moved |= look.eyeX.abs() > 0.05 || look.eyeY > 0.05;
      }
      expect(moved, isTrue);
      expect(minY, greaterThanOrEqualTo(0));
    });

    test('present: brow cue, eyes first, head nudges past, then eyes come '
        'back before the head', () async {
      final look = TutorLook(autoGlances: false);
      var cues = 0;
      final sub = look.cues.listen((_) => cues++);
      look.present(const Offset(0.6, 0.5));
      await Future<void>.delayed(Duration.zero);
      expect(cues, 1);

      // Eyes lead.
      _run(look, const Duration(milliseconds: 120));
      expect(look.eyeX, greaterThan(look.x));

      // The head pushes past the target during the nudge...
      _run(look, const Duration(milliseconds: 100));
      expect(look.headTarget.dx, greaterThan(0.6));
      // ...then settles on it and holds.
      _run(look, const Duration(milliseconds: 600));
      expect(look.headTarget, const Offset(0.6, 0.5));
      expect(look.x, closeTo(0.6, 0.05));

      // Eyes back with the learner while the head is still turned
      // (eyes return at 320 + 1100 ms; the sequence ends 320 ms later).
      _run(look, const Duration(milliseconds: 620)); // now ~1470 ms
      expect(look.target, Offset.zero);
      expect(look.headTarget, const Offset(0.6, 0.5));
      _run(look, const Duration(milliseconds: 200)); // ~1670 ms
      expect(look.eyeX.abs(), lessThan(0.1));
      expect(look.x, greaterThan(0.4));

      // Then the head drifts home.
      _run(look, const Duration(seconds: 3));
      expect(look.x.abs(), lessThan(0.01));
      expect(look.activeSource, isNull);
      await sub.cancel();
    });

    test('a new lookAt cancels a running present', () {
      final look = TutorLook(autoGlances: false)
        ..present(const Offset(1, 0))
        ..lookAt(const Offset(-1, 0));
      _run(look, const Duration(seconds: 1));
      expect(look.target, const Offset(-1, 0));
    });

    test('reset drops every target', () {
      final look = TutorLook(autoGlances: false)..lookAt(const Offset(1, 1));
      _run(look, const Duration(milliseconds: 300));
      look.reset();
      expect(look.x, 0);
      expect(look.activeSource, isNull);
    });

    test('a look down at something below: no brow lift, eyes first, the '
        'head dips after, and both come back', () async {
      final look = TutorLook(autoGlances: false);
      var cues = 0;
      final sub = look.cues.listen((_) => cues++);
      look.present(
        const Offset(0, -0.8),
        dwell: const Duration(milliseconds: 500),
        browLift: false,
      );
      await Future<void>.delayed(Duration.zero);
      expect(cues, 0);

      _run(look, const Duration(milliseconds: 120));
      expect(look.eyeY, lessThan(look.y));
      expect(look.y, lessThan(0));
      _run(look, const Duration(milliseconds: 600)); // ~720 ms: holding
      expect(look.eyeY, closeTo(-0.8, 0.02));
      expect(look.y, closeTo(-0.8, 0.1));

      _run(look, const Duration(milliseconds: 250)); // ~970 ms: eyes back
      expect(look.target, Offset.zero);
      expect(look.headTarget.dy, closeTo(-0.8, 1e-9));
      _run(look, const Duration(seconds: 3));
      expect(look.y.abs(), lessThan(0.01));
      expect(look.activeSource, isNull);
      await sub.cancel();
    });

    test('release lets go of a look: the face eases home, no snap', () {
      final look = TutorLook(autoGlances: false)
        ..present(const Offset(0, -0.8));
      _run(look, const Duration(milliseconds: 500));
      final before = look.y;
      look.release();
      expect(look.activeSource, isNull);
      expect(look.target, Offset.zero);
      look.advance(_frame);
      expect(look.y, lessThan(0));
      expect(look.y, greaterThan(before));
      _run(look, const Duration(seconds: 3));
      expect(look.y.abs(), lessThan(0.01));
    });

    test('tilt may dip the head but never lowers the eyes', () {
      final look = TutorLook(autoGlances: false)..tilt(const Offset(0.5, -1));
      expect(look.headTarget.dy, lessThan(0));
      expect(look.target.dy, 0);
      expect(look.target.dx, look.headTarget.dx);
      look.tilt(const Offset(0, 1));
      expect(look.target.dy, closeTo(TutorLook.maxTilt, 1e-9));
    });
  });

  group('TutorLook, natural motion (the Lesson screen, 2026-12-08)', () {
    test('the eyes go first; the head sets off after them, gently', () {
      final look = TutorLook(autoGlances: false, natural: true)
        ..lookAt(const Offset(1, 0), duration: const Duration(seconds: 5));
      look.advance(_frame);
      expect(look.eyeX, greaterThan(0.3), reason: 'the eyes jump');
      _run(look, TutorLook.headDelay - _frame * 2);
      expect(look.x, 0, reason: 'the head waits for the eyes');
      _run(look, _frame * 3);
      final first = look.x;
      expect(first, greaterThan(0));
      look.advance(_frame);
      expect(look.x - first, greaterThan(first), reason: 'eased in');
      _run(look, const Duration(milliseconds: 1500));
      expect(look.x, closeTo(1, 0.01));
    });

    test('arrives without overshooting', () {
      final look = TutorLook(autoGlances: false, natural: true)
        ..lookAt(const Offset(0.8, 0), duration: const Duration(seconds: 5));
      var most = 0.0;
      for (var i = 0; i < 200; i++) {
        look.advance(_frame);
        most = math.max(most, look.x);
      }
      expect(most, lessThanOrEqualTo(0.8 + 1e-6));
      expect(look.x, closeTo(0.8, 0.005));
    });

    test('a touch: the eyes follow fully, the head a quarter of the way', () {
      final look = TutorLook(autoGlances: false, natural: true)
        ..touch(const Offset(100, 50), const Size(100, 100));
      _run(look, const Duration(milliseconds: 1200));
      expect(look.eyeX, closeTo(1, 0.01));
      expect(look.x, closeTo(TutorLook.followShare, 0.01));
    });

    test('device tilt: the eyes follow (never down), the head a quarter', () {
      final look = TutorLook(autoGlances: false, natural: true)
        ..tilt(const Offset(0.6, -0.5));
      _run(look, const Duration(seconds: 2));
      expect(look.eyeX, closeTo(0.6, 0.02));
      expect(look.eyeY, 0);
      expect(look.x, closeTo(0.6 * TutorLook.followShare, 0.02));
      expect(look.y, closeTo(-0.5 * TutorLook.followShare, 0.02));
    });

    test('a look down with a share of the head: eyes down, the head less', () {
      final look = TutorLook(autoGlances: false, natural: true)
        ..present(const Offset(0, -0.85), browLift: false, headShare: 0.75);
      _run(look, const Duration(milliseconds: 1000));
      expect(look.eyeY, closeTo(-0.85, 0.01));
      expect(look.y, closeTo(-0.85 * 0.75, 0.03));
    });

    test('looking around: two or three calm moves from side to side, a small '
        'head, back to the learner', () {
      final look = TutorLook(natural: true, random: math.Random(4));
      final sides = <int>[];
      var lastSide = 0;
      var headMost = 0.0;
      var eyesMost = 0.0;
      var downMost = 0.0;
      for (var t = Duration.zero; t < const Duration(seconds: 6); t += _frame) {
        look.advance(_frame);
        final side = look.target.dx.sign.toInt();
        if (side != 0 && side != lastSide) sides.add(side);
        if (side != 0) lastSide = side;
        headMost = math.max(headMost, look.x.abs());
        eyesMost = math.max(eyesMost, look.eyeX.abs());
        downMost = math.min(downMost, look.target.dy);
      }
      expect(sides.length, inInclusiveRange(2, 6));
      for (var i = 1; i < sides.length; i++) {
        expect(sides[i], -sides[i - 1], reason: 'from one side to the other');
      }
      expect(eyesMost, inInclusiveRange(0.35, 0.6));
      expect(headMost, lessThanOrEqualTo(0.6 * TutorLook.lookAroundShare));
      expect(downMost, 0, reason: 'never down');
    });

    test('without natural motion nothing changes (the other pages)', () {
      final a = TutorLook(autoGlances: false)..lookAt(const Offset(1, 0));
      a.advance(_frame);
      expect(a.x, greaterThan(0), reason: 'the head sets off with the eyes');
    });

    test('switched on and off mid-turn (pages sharing one look): the head '
        'carries on from where it is, no jump', () {
      final look = TutorLook(autoGlances: false)
        ..lookAt(const Offset(0.8, 0), duration: const Duration(seconds: 5));
      _run(look, const Duration(milliseconds: 120));
      for (final on in [true, false, true]) {
        final before = look.x;
        look.natural = on;
        expect(look.natural, on);
        look.advance(_frame);
        expect((look.x - before).abs(), lessThan(0.05), reason: 'on: $on');
        _run(look, const Duration(milliseconds: 100));
      }
      _run(look, const Duration(milliseconds: 1500));
      expect(look.x, closeTo(0.8, 0.01));
    });

    test('lookAround: the given number of calm moves, held as asked, from '
        'side to side, a small head, never down, then back to the learner', () {
      for (final seed in [1, 2, 3]) {
        final look = TutorLook(
          autoGlances: false,
          natural: true,
          random: math.Random(seed),
        )..lookAround(moves: 2, hold: const Duration(milliseconds: 775));
        expect(look.activeSource, TutorLookSource.event);
        final first = look.target;
        expect(first.dx.abs(), inInclusiveRange(0.35, 0.55));
        expect(first.dy, inInclusiveRange(0.05, 0.25));
        _run(look, const Duration(milliseconds: 750)); // 47 frames: 752 ms
        expect(look.target.dx.sign, first.dx.sign);
        _run(look, const Duration(milliseconds: 32));
        final second = look.target;
        expect(second.dx.sign, -first.dx.sign, reason: 'the move across');
        expect(
          (second - first).distance,
          greaterThan(0.6),
          reason: 'far enough for the face\'s blink',
        );
        expect(look.x.abs(), lessThanOrEqualTo(0.55 * 0.3 + 0.01));
        _run(look, const Duration(milliseconds: 760));
        expect(look.activeSource, isNull, reason: 'done after 2 × 775 ms');
        _run(look, const Duration(seconds: 2));
        expect(look.eyeX, closeTo(0, 0.01));
        expect(look.x, closeTo(0, 0.01));
      }
    });

    test('lookAround is cut short by notice', () {
      final look = TutorLook(autoGlances: false, natural: true)
        ..lookAround(moves: 2, hold: const Duration(milliseconds: 775));
      _run(look, const Duration(milliseconds: 300));
      look.notice();
      expect(look.target, Offset.zero);
      _run(look, const Duration(milliseconds: 1400));
      expect(look.target, Offset.zero, reason: 'its second move never comes');
    });
  });

  group('TutorTilt', () {
    test('starts centred and follows tilt within maxTilt', () async {
      final events = StreamController<AccelerometerEvent>();
      final look = TutorLook(autoGlances: false);
      final tilt = TutorTilt(look, events: events.stream)..start();
      AccelerometerEvent ev(double x) =>
          AccelerometerEvent(x, 9.8, 0, DateTime.now());
      events.add(ev(0));
      await Future<void>.delayed(Duration.zero);
      expect(look.target, Offset.zero);
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        events.add(ev(9.8));
      }
      await Future<void>.delayed(Duration.zero);
      expect(look.target.dx.abs(), greaterThan(0.1));
      expect(look.target.dx.abs(), lessThanOrEqualTo(TutorLook.maxTilt));
      tilt.stop();
      expect(look.target, Offset.zero);
      await events.close();
    });
  });

  group('tap reaction', () {
    final t0 = DateTime(2026);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

    test('an ear tapped lifts his brows and leaves the turns as they are', () {
      final tap = TutorTapReaction()..down(Offset.zero, at(0));
      expect(
        tap.up(Offset.zero, at(80), talking: false, ear: true),
        TutorGesture.browFlash,
      );
      // It counts for the wait between two reactions...
      tap.down(Offset.zero, at(1000));
      expect(tap.up(Offset.zero, at(1080), talking: false, ear: true), isNull);
      // ...and the face's next one is still the first of its turns.
      tap.down(Offset.zero, at(4000));
      expect(
        tap.up(Offset.zero, at(4080), talking: false),
        TutorTapReaction.gestures.first,
      );
      tap.down(Offset.zero, at(8000));
      expect(tap.up(Offset.zero, at(8080), talking: true, ear: true), isNull);
    });

    test('a quick still tap gets a gesture; gestures take turns', () {
      final tap = TutorTapReaction()..down(Offset.zero, at(0));
      expect(
        tap.up(const Offset(3, 3), at(120), talking: false),
        TutorGesture.browFlash,
      );
      tap.down(Offset.zero, at(4000));
      expect(tap.up(Offset.zero, at(4100), talking: false), TutorGesture.wink);
    });

    test('drags, long presses and taps while talking get nothing', () {
      final tap = TutorTapReaction()..down(Offset.zero, at(0));
      expect(tap.up(const Offset(40, 0), at(100), talking: false), isNull);
      tap.down(Offset.zero, at(1000));
      expect(tap.up(Offset.zero, at(1600), talking: false), isNull);
      tap.down(Offset.zero, at(2000));
      expect(tap.up(Offset.zero, at(2100), talking: true), isNull);
    });

    test('at most one reaction every 3 s', () {
      final tap = TutorTapReaction()..down(Offset.zero, at(0));
      expect(tap.up(Offset.zero, at(100), talking: false), isNotNull);
      tap.down(Offset.zero, at(1000));
      expect(tap.up(Offset.zero, at(1100), talking: false), isNull);
      tap.down(Offset.zero, at(3200));
      expect(tap.up(Offset.zero, at(3300), talking: false), isNotNull);
    });
  });

  group('TutorLook, a tap\'s glance and what the idle shifts need', () {
    test('a glance moves the eyes only, lets go of a touch and ends by '
        'itself', () {
      final look = TutorLook(autoGlances: false)
        ..touch(const Offset(10, 90), const Size(100, 100));
      _run(look, const Duration(milliseconds: 100));
      expect(look.activeSource, TutorLookSource.touch);
      look.glanceAt(const Offset(0.5, -0.6));
      expect(look.activeSource, TutorLookSource.event);
      expect(look.headTarget, Offset.zero);
      _run(look, const Duration(milliseconds: 200));
      expect(look.eyeX, closeTo(0.5, 0.1));
      expect(look.eyeY, closeTo(-0.6, 0.1));
      // Over: the touch doesn't have him back, his eyes return.
      _run(look, const Duration(milliseconds: 150));
      expect(look.activeSource, isNull);
      _run(look, const Duration(milliseconds: 400));
      expect(look.eyeX, 0);
      expect(look.eyeY, 0);
    });

    test('tapped: his eyes stay on what was touched for a glance, not for '
        'the touch\'s whole hold; without a touch nothing happens', () {
      final look = TutorLook(autoGlances: false)..tapped();
      expect(look.activeSource, isNull);
      look.touch(const Offset(20, 100), const Size(100, 100));
      final at = look.target;
      look.tapped();
      expect(look.activeSource, TutorLookSource.event);
      expect(look.target, at);
      _run(look, TutorLook.glance + const Duration(milliseconds: 20));
      expect(look.activeSource, isNull);
    });

    test('aimed: by a glance, a touch or a moment of the page\'s, not by '
        'device tilt', () {
      final look = TutorLook(autoGlances: false);
      expect(look.aimed, isFalse);
      look.tilt(const Offset(0.5, 0));
      expect(look.aimed, isFalse);
      look.lookAt(const Offset(0.3, 0));
      expect(look.aimed, isTrue);
      look.release();
      expect(look.aimed, isFalse);
    });

    test('no interest until the page names one', () {
      final look = TutorLook(autoGlances: false);
      expect(look.interest, isNull);
      look.interestIn(GlobalKey(), faceKey: GlobalKey()); // not laid out
      expect(look.interest, isNull);
    });
  });
}
