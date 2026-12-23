// The thread of "Warum?" (2026-12-23): how it hangs, how it follows a finger,
// and that it comes to rest.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';
import 'package:german_tutor_mobile/widgets/grammar/thread.dart';

/// The letters it hangs from.
const letters = Rect.fromLTWH(180, 60, 26, 32);
final under = letters.bottomCenter + const Offset(0, RuleLines.gap);

/// [there], but for a rounding hair.
Matcher isAt(Offset there) => offsetMoreOrLessEquals(there, epsilon: 0.1);

double apart(Bow a, Bow b) => [
  (a.from - b.from).distance,
  (a.c1 - b.c1).distance,
  (a.c2 - b.c2).distance,
  (a.to - b.to).distance,
].reduce((a, b) => a > b ? a : b);

void main() {
  group('a line as a curve', () {
    const a = Rect.fromLTWH(10, 0, 30, 28), b = Rect.fromLTWH(90, 0, 24, 28);

    test('is the rule\'s own line', () {
      for (final to in [b, b.translate(-60, 60), b.translate(-60, -60)]) {
        final sameLine = to.top == a.top;
        final bow = RuleLines.bow(a, to, sameLine: sameLine);
        final line = RuleLines.link(a, to, sameLine: sameLine);
        expect(bow.path.getBounds(), line.getBounds());
        final way = line.computeMetrics().single;
        expect(
          (way.getTangentForOffset(0)!.position - bow.from).distance,
          lessThan(0.01),
        );
        expect(
          (way.getTangentForOffset(way.length)!.position - bow.to).distance,
          lessThan(0.01),
        );
      }
    });

    test('has a middle, another end to begin from, and all between two', () {
      final bow = RuleLines.bow(a, b, sameLine: true);
      final way = bow.path.computeMetrics().single;
      expect(
        (way.getTangentForOffset(way.length / 2)!.position - bow.middle)
            .distance,
        lessThan(0.5),
      );
      expect(bow.back.from, bow.to);
      expect(bow.back.to, bow.from);
      expect(bow.back.path.getBounds(), bow.path.getBounds());
      final other = RuleLines.bow(a, b.translate(0, 60), sameLine: false);
      expect(apart(Bow.lerp(bow, other, 0), bow), 0);
      expect(apart(Bow.lerp(bow, other, 1), other), 0);
      expect(Bow.lerp(bow, other, 0.5).to, Offset.lerp(bow.to, other.to, 0.5));
    });
  });

  group('how it hangs', () {
    test('from under its letters, lower than its two ends', () {
      final bow = Thread.hanging(letters, under + const Offset(-120, 0));
      expect(bow.from, under);
      expect(bow.to, under + const Offset(-120, 0));
      expect(bow.path.getBounds().bottom, greaterThan(under.dy + 8));
      // Straight down there is nothing to hang.
      final down = Thread.hanging(letters, under + const Offset(0, 80));
      expect(down.path.getBounds().width, lessThan(1));
    });

    test('to a word over them it leaves upwards, not through them', () {
      final end = letters.topCenter + const Offset(-90, -50);
      final bow = Thread.hanging(letters, end);
      expect(bow.from.dy, lessThanOrEqualTo(letters.top));
      expect(bow.path.getBounds().bottom, lessThanOrEqualTo(letters.top));
    });

    test('nowhere does a small step of the finger make it jump', () {
      for (final x in [-160.0, -60.0, 0.0, 60.0, 160.0]) {
        Bow at(double y) =>
            Thread.hanging(letters, Offset(letters.center.dx + x, y));
        for (var y = letters.top - 90; y < letters.bottom + 120; y++) {
          expect(apart(at(y), at(y + 1)), lessThan(9), reason: '$x, $y');
        }
      }
    });
  });

  group('in the hand', () {
    Thread hung({bool calm = false}) {
      final thread = Thread(const TestVSync())
        ..calm = calm
        ..stand(letters);
      addTearDown(thread.dispose);
      return thread;
    }

    testWidgets('its end comes to the finger and stays under it, however '
        'often that moves; its middle comes after', (tester) async {
      final thread = hung();
      expect(thread.end, Thread.restOf(letters));
      thread.take(letters, letters.center);
      expect(thread.held, isTrue);
      // (It isn't there at once: no jump under the finger.)
      expect(thread.end, Thread.restOf(letters));
      var finger = letters.center, most = 0.0;
      for (var i = 0; i < 120; i++) {
        finger += const Offset(-1, 0.4);
        // Two events a frame, as from a fast screen.
        thread
          ..follow(finger - const Offset(-0.5, 0.2))
          ..follow(finger);
        await tester.pump(const Duration(milliseconds: 8));
        final late = Thread.hanging(letters, thread.end).middle;
        most = [
          most,
          (thread.bow.middle - late).distance,
        ].reduce((a, b) => a > b ? a : b);
      }
      expect((thread.end - finger).distance, lessThan(0.5));
      expect(most, inInclusiveRange(2, 28));
      // It stands still: what is between comes up to it.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 16));
      expect(thread.end, isAt(finger));
      expect(apart(thread.bow, Thread.hanging(letters, finger)), lessThan(0.1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a word draws it: its end leaves the finger for it, and comes '
        'back', (tester) async {
      final thread = hung();
      const finger = Offset(100, 140), word = Offset(80, 100);
      Future<void> settle() async {
        for (var t = 0; t < 700; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }

      thread
        ..take(letters, letters.center)
        ..follow(finger);
      await settle();
      expect(thread.end, isAt(finger));
      thread.follow(finger, to: word);
      expect(thread.end, isAt(finger));
      await settle();
      expect((thread.end - word).distance, lessThan(12));
      expect((thread.end - word).distance, greaterThan(4));
      thread.follow(finger);
      await settle();
      expect(thread.end, isAt(finger));
      thread.stand(letters);
    });

    testWidgets('let go, it goes back in a good half second, with the speed '
        'it had', (tester) async {
      final thread = hung()
        ..take(letters, letters.center)
        ..follow(const Offset(60, 200));
      for (var t = 0; t < 700; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      thread.let(const Offset(-900, 0));
      expect(thread.held, isFalse);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(thread.end.dx, lessThan(60)); // still on its way out
      for (var t = 0; t < 640; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect((thread.end - Thread.restOf(letters)).distance, lessThan(1));
      for (var t = 0; t < 560; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(thread.end, isAt(Thread.restOf(letters)));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('taken from the other lit word it hangs from there', (
      tester,
    ) async {
      final thread = hung(), other = letters.translate(-120, 40);
      thread.take(other, other.center);
      expect(thread.end, Thread.restOf(other));
      expect(
        thread.bow.from,
        other.bottomCenter + (under - letters.bottomCenter),
      );
      thread.stand(other);
    });

    testWidgets('with less motion it is where it belongs, at once', (
      tester,
    ) async {
      final thread = hung(calm: true)..take(letters, letters.center);
      expect(thread.end, letters.center);
      thread.follow(const Offset(60, 200));
      expect(thread.end, const Offset(60, 200));
      expect(
        apart(thread.bow, Thread.hanging(letters, const Offset(60, 200))),
        0,
      );
      thread.let(const Offset(-900, 0));
      expect(thread.end, Thread.restOf(letters));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
