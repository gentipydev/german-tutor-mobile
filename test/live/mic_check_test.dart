import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';

/// Feeds [check] [ms] of steady [rms] in 20 ms chunks; the time (ms into the
/// feed) it was heard at, or null.
int? _feed(HelloCheck check, double rms, int ms, {int from = 0}) {
  for (var t = 0; t < ms; t += 20) {
    if (check.add((rms: rms, length: const Duration(milliseconds: 20)))) {
      return from + t + 20;
    }
  }
  return null;
}

/// A quiet room, as an iPhone's mic hears one with no voice processing.
const _room = 0.003;

/// Someone speaking at arm's length.
const _voice = 0.06;

void main() {
  group('HelloCheck', () {
    test('a steady room is never heard', () {
      final check = HelloCheck();
      expect(_feed(check, _room, 10000), isNull);
      expect(check.heard, isFalse);
      expect(check.voice, 0);
    });

    test('"Hallo, Nico!" is heard soon after the learner stops', () {
      final check = HelloCheck();
      expect(_feed(check, _room, 1000), isNull);
      // "Hal-lo" (250 ms), the comma (80 ms), "Ni-co!" (450 ms).
      expect(_feed(check, _voice, 250), isNull);
      expect(check.speaking, isTrue);
      expect(check.voice, greaterThan(0.3));
      expect(_feed(check, _room, 80), isNull);
      expect(_feed(check, _voice, 450), isNull);
      // Heard once the voice detector says they've stopped (450 ms).
      final at = _feed(check, _room, 1000);
      expect(at, isNotNull);
      expect(at, inInclusiveRange(440, 520));
      expect(check.heard, isTrue);
      expect(check.voice, 0);
    });

    test('a cough or a click is not', () {
      final check = HelloCheck();
      _feed(check, _room, 1000);
      expect(_feed(check, _voice * 2, 180), isNull);
      expect(_feed(check, _room, 1500), isNull);
      expect(_feed(check, _voice * 3, 40), isNull);
      expect(_feed(check, _room, 1500), isNull);
      expect(check.heard, isFalse);
    });

    test('a long sentence is heard while it goes on', () {
      final check = HelloCheck();
      _feed(check, _room, 1000);
      final at = _feed(check, _voice, 3000);
      expect(at, inInclusiveRange(1180, 1240));
      expect(check.speaking, isTrue);
    });

    test('the mic opening is not listened to', () {
      final check = HelloCheck();
      // A pop as the mic opens, then quiet.
      expect(_feed(check, 0.3, 200), isNull);
      expect(check.voice, 0);
      expect(_feed(check, _room, 2000), isNull);
      expect(check.heard, isFalse);
    });

    test('a louder room still hears a voice over it', () {
      final check = HelloCheck();
      expect(_feed(check, 0.012, 6000), isNull);
      expect(_feed(check, 0.15, 700), isNull);
      expect(_feed(check, 0.012, 1000), isNotNull);
    });

    test('reset starts a new try', () {
      final check = HelloCheck();
      _feed(check, _room, 500);
      _feed(check, _voice, 600);
      expect(_feed(check, _room, 1000), isNotNull);
      check.reset();
      expect(check.heard, isFalse);
      expect(_feed(check, _room, 2000), isNull);
    });
  });

  group('PcmMeter', () {
    Uint8List pcm(List<int> samples) {
      final data = ByteData(samples.length * 2);
      for (var i = 0; i < samples.length; i++) {
        data.setInt16(i * 2, samples[i], Endian.little);
      }
      return data.buffer.asUint8List();
    }

    test('measures loudness and length', () {
      final meter = PcmMeter();
      final chunk = meter.add(pcm(List.filled(480, 16384)))!;
      expect(chunk.rms, closeTo(0.5, 1e-9));
      expect(chunk.length, const Duration(milliseconds: 20));
    });

    test('carries a stray byte over to the next chunk', () {
      final meter = PcmMeter();
      final bytes = pcm([16384, -16384, 16384, -16384]);
      final first = meter.add(Uint8List.sublistView(bytes, 0, 3))!;
      expect(first.rms, closeTo(0.5, 1e-9)); // one whole sample
      final rest = meter.add(Uint8List.sublistView(bytes, 3))!;
      // The carried byte and the next one make the second sample.
      expect(rest.rms, closeTo(0.5, 1e-9));
      expect(rest.length.inMicroseconds, 3 * 1000000 ~/ 24000);
      expect(meter.add(Uint8List(1)), isNull);
    });
  });
}
