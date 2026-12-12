import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

/// The face's blink clock across the switches to the notebook and back, with
/// the flags the pages set (NOTEBOOK_HANDOFF.md, Part 5): no blink from the
/// tap that starts a switch until 0.8 s after it. (Widget tests can't see
/// blinks: the face's Rive file doesn't load there.)
const _frame = Duration(milliseconds: 16);

/// [ms] of frames; the time of each blink, from the start of the run.
List<int> _run(TutorBlinks blinks, int ms, {bool hold = false}) => [
  for (var t = _frame.inMilliseconds; t <= ms; t += _frame.inMilliseconds)
    if (blinks.advance(_frame, hold: hold) != null) t,
];

void main() {
  test('into the notebook: none while the tutor page leaves, none until a '
      'while after the switch, then he blinks again', () {
    for (var seed = 0; seed < 400; seed++) {
      final random = math.Random(seed);
      final blinks = TutorBlinks(random: math.Random(seed + 1000));
      _run(blinks, 300 + random.nextInt(9000)); // the tutor page's own
      // The exit: his face turns calm and holds its blinks (the words fade,
      // their room closes, the controls leave).
      blinks.calm = true;
      expect(_run(blinks, 350 + random.nextInt(600), hold: true), isEmpty);
      // The notebook holds them while the mood he came with lasts.
      expect(_run(blinks, 1000, hold: true), isEmpty);
      final next = _run(blinks, 9000);
      expect(next, isNotEmpty, reason: 'seed $seed');
      expect(1000 + next.first, greaterThanOrEqualTo(800));
    }
  });

  test('back to the tutor page: none while the notebook leaves, and the first '
      'one at least 0.8 s after the switch', () {
    for (var seed = 0; seed < 400; seed++) {
      final random = math.Random(seed);
      final blinks = TutorBlinks(random: math.Random(seed + 2000))..calm = true;
      _run(blinks, 300 + random.nextInt(9000)); // the notebook's calm ones
      expect(_run(blinks, 350, hold: true), isEmpty);
      blinks.calm = false; // the tutor page's manner
      final next = _run(blinks, 9000);
      expect(next, isNotEmpty, reason: 'seed $seed');
      expect(next.first, greaterThanOrEqualTo(800), reason: 'seed $seed');
    }
  });
}
