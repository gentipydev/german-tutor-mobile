import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';

void main() {
  double voice(double level, {bool muted = false}) =>
      LiveTutorSession.voiceShare(level, muted: muted);

  test('the room is not the learner: its level leaves the orb still', () {
    // The floor itself reads about 0.07 (MicVad: threshold 3.5 × the floor,
    // full at 4 × the threshold).
    for (final level in [0.0, 0.07, 0.12]) {
      expect(voice(level), 0);
    }
  });

  test('speech moves it, from the threshold up to full', () {
    expect(voice(0.25), greaterThan(0.1)); // just loud enough to be speech
    expect(voice(0.5), greaterThan(voice(0.25)));
    expect(voice(1), 1);
    expect(voice(1.5), 1);
  });

  test('muted, nothing does: it must not look as if it heard them', () {
    expect(voice(1, muted: true), 0);
  });

  test('a steady room reads as silence to the voice detector and the orb', () {
    final vad = MicVad();
    for (var i = 0; i < 400; i++) {
      vad.add(0.004, const Duration(milliseconds: 20));
    }
    expect(vad.speaking, isFalse);
    expect(voice(vad.level), 0);
    for (var i = 0; i < 20; i++) {
      vad.add(0.06, const Duration(milliseconds: 20));
    }
    expect(vad.speaking, isTrue);
    expect(voice(vad.level), greaterThan(0.5));
  });

  test('a long sentence stays speech to its end', () {
    for (final piece in [40, 100]) {
      final vad = MicVad();
      for (var ms = 0; ms < 3000; ms += piece) {
        vad.add(0.004, Duration(milliseconds: piece));
      }
      final heard = <bool>[];
      for (var ms = 0; ms < 8000; ms += piece) {
        // Words, with a short dip after each.
        vad.add(ms % 500 < 400 ? 0.05 : 0.01, Duration(milliseconds: piece));
        heard.add(vad.speaking);
      }
      expect(heard.skip(3), everyElement(isTrue), reason: '$piece ms');
    }
  });
}
