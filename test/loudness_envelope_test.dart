import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/audio_lip_sync.dart';

/// 0.5 s silence, 0.5 s 220 Hz tone, 0.5 s silence, mono PCM16 at 16 kHz.
Uint8List _wav() {
  const rate = 16000;
  final samples = Int16List(rate * 3 ~/ 2);
  for (var i = rate ~/ 2; i < rate; i++) {
    samples[i] = (12000 * math.sin(2 * math.pi * 220 * i / rate)).round();
  }
  final data = samples.buffer.asUint8List();
  final b = ByteData(44 + data.length);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + data.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, data.length, Endian.little);
  final out = b.buffer.asUint8List();
  out.setRange(44, out.length, data);
  return out;
}

void main() {
  test('envelope is quiet in silence and loud in the tone', () {
    final env = LoudnessEnvelope.fromWav(_wav());
    expect(env.length, const Duration(milliseconds: 1500));
    expect(env.at(const Duration(milliseconds: 200)), 0);
    expect(env.at(const Duration(milliseconds: 750)), greaterThan(0.9));
    expect(env.at(const Duration(milliseconds: 1300)), 0);
    expect(env.at(const Duration(seconds: 5)), 0);
  });
}
