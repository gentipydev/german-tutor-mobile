import 'dart:math' as math;
import 'dart:typed_data';

/// A clip's loudness, 0–1, in [frame] steps, worked out from 16-bit PCM WAV
/// bytes. It stands in for the level a live voice stream would report.
///
/// The lip-sync demo's clips ship it ready-made, worked out from their WAV
/// masters when the clips are built (`FramesFile`, clip_frames.dart).
class LoudnessEnvelope {
  LoudnessEnvelope(this.values);

  static const frame = Duration(milliseconds: 10);

  /// Levels below this, after normalising, count as silence.
  static const gate = 0.08;

  final List<double> values;

  Duration get length => frame * values.length;

  /// The level at [t] into the clip; 0 outside it.
  double at(Duration t) {
    final i = t.inMicroseconds ~/ frame.inMicroseconds;
    return i < 0 || i >= values.length ? 0 : values[i];
  }

  /// Parses a PCM16 WAV (any channel count; channels are averaged).
  static LoudnessEnvelope fromWav(Uint8List bytes) {
    final b = ByteData.sublistView(bytes);
    String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
    if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
      throw const FormatException('Not a WAV file');
    }
    int? rate, channels, bits, dataStart, dataLength;
    var at = 12;
    while (at + 8 <= bytes.length) {
      final id = tag(at);
      final size = b.getUint32(at + 4, Endian.little);
      final body = at + 8;
      if (id == 'fmt ') {
        if (b.getUint16(body, Endian.little) != 1) {
          throw const FormatException('WAV is not PCM');
        }
        channels = b.getUint16(body + 2, Endian.little);
        rate = b.getUint32(body + 4, Endian.little);
        bits = b.getUint16(body + 14, Endian.little);
      } else if (id == 'data') {
        dataStart = body;
        dataLength = math.min(size, bytes.length - body);
      }
      at = body + size + (size.isOdd ? 1 : 0);
    }
    if (rate == null || dataStart == null || bits != 16) {
      throw const FormatException('Need a 16-bit PCM WAV with data');
    }
    final ch = channels!;
    final sampleCount = dataLength! ~/ (2 * ch);
    final perFrame = rate * frame.inMicroseconds ~/ 1000000;
    final rms = <double>[];
    for (var start = 0; start < sampleCount; start += perFrame) {
      final end = math.min(start + perFrame, sampleCount);
      var sum = 0.0;
      for (var s = start; s < end; s++) {
        var v = 0.0;
        for (var c = 0; c < ch; c++) {
          v += b.getInt16(dataStart + 2 * (s * ch + c), Endian.little);
        }
        v /= ch * 32768;
        sum += v * v;
      }
      rms.add(math.sqrt(sum / (end - start)));
    }
    // Normalise to the loud end of the clip (95th percentile), so one peak
    // doesn't leave the rest of the clip barely moving the jaw.
    final sorted = [...rms]..sort();
    final ref = sorted.isEmpty
        ? 0.0
        : sorted[(sorted.length * 0.95).floor().clamp(0, sorted.length - 1)];
    final values = [
      for (final r in rms)
        if (ref <= 0)
          0.0
        else
          () {
            final x = (r / ref).clamp(0.0, 1.0);
            return x < gate ? 0.0 : math.pow(x, 0.7).toDouble();
          }(),
    ];
    return LoudnessEnvelope(values);
  }
}
