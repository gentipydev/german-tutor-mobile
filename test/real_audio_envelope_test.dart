import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/audio_lip_sync.dart';

void main() {
  for (final clip in AudioLipSyncPlayer.defaultClips) {
    test('bundled $clip parses into a speech-like envelope', () {
      final env = LoudnessEnvelope.fromWav(
        File('assets/$clip').readAsBytesSync(),
      );
      final loud = env.values.where((v) => v > 0.3).length / env.values.length;
      expect(env.length.inMilliseconds, greaterThan(1000));
      expect(loud, inInclusiveRange(0.2, 0.9));
    });
  }
}
