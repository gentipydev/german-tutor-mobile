import 'dart:io' show zlib;
import 'dart:math' as math;
import 'dart:typed_data';

import 'loudness_envelope.dart';
import 'voice_analyzer.dart';

/// A recorded clip's analysis, worked out from its WAV master when the clips
/// are built (tools/audio/build_clips.py) and shipped next to the clip, so
/// the app reads it instead of decoding audio.
///
/// The app plays each clip as AAC (`.m4a`); its mouth follows the
/// loudness of the master the AAC was made from, frame for frame as
/// [VoiceAnalyzer] or [LoudnessEnvelope] read it from the WAV before
/// (test/audio/clip_files_test.dart holds every shipped file equal to its
/// master's analysis).
///
/// The file, `<clip>.frames`: a 20-byte header, then the frames
/// zlib-deflated, column by column, as little-endian float64.
///
/// | at | what                                                       |
/// |----|------------------------------------------------------------|
/// |  0 | `CLFR`                                                     |
/// |  4 | version, 1                                                 |
/// |  5 | kind: 1 [VoiceFrame]s, 2 [LoudnessEnvelope] values         |
/// |  6 | 0, 0                                                       |
/// |  8 | the master's sample rate (uint32)                          |
/// | 12 | the master's length in samples (uint32)                    |
/// | 16 | how many frames (uint32)                                   |
///
/// Kind 1 has nine columns: rms, level, the five bands, zcr, pitch (NaN
/// for none); kind 2 one, the envelope's values.
class FramesFile {
  FramesFile.voice({
    required this.sampleRate,
    required this.sampleCount,
    required List<VoiceFrame> this.voice,
  }) : envelope = null;

  FramesFile.envelope({
    required this.sampleRate,
    required this.sampleCount,
    required List<double> this.envelope,
  }) : voice = null;

  /// [VoiceClip]'s frames, from a mono PCM16 WAV master.
  factory FramesFile.voiceOf(Uint8List wav) {
    final (rate, pcm) = pcm16MonoFromWav(wav);
    return FramesFile.voice(
      sampleRate: rate,
      sampleCount: pcm.lengthInBytes ~/ 2,
      voice: voiceFramesOf(rate, pcm),
    );
  }

  /// The lip-sync demo's envelope, from a PCM16 WAV master.
  factory FramesFile.envelopeOf(Uint8List wav) {
    final (rate, channels, samples) = _pcm16Shape(wav);
    return FramesFile.envelope(
      sampleRate: rate,
      sampleCount: samples ~/ channels,
      envelope: LoudnessEnvelope.fromWav(wav).values,
    );
  }

  static const _magic = 'CLFR';
  static const _version = 1;
  static const _voiceKind = 1, _envelopeKind = 2;
  static const _header = 20;
  static const _voiceColumns = 9;

  /// The master's sample rate.
  final int sampleRate;

  /// The master's length, in samples.
  final int sampleCount;

  /// The frames [VoiceClip] reads; null in an envelope's file.
  final List<VoiceFrame>? voice;

  /// The values the lip-sync demo reads; null in a clip's voice file.
  final List<double>? envelope;

  /// How long the master is.
  Duration get length =>
      Duration(microseconds: sampleCount * 1000000 ~/ sampleRate);

  /// The frames file shipped next to [clip], a path under `assets/` (or
  /// any path): the same name, `.frames` for its extension.
  static String pathOf(String clip) {
    final dot = clip.lastIndexOf('.');
    final slash = clip.lastIndexOf('/');
    return '${dot > slash ? clip.substring(0, dot) : clip}.frames';
  }

  Uint8List encode() {
    final voice = this.voice;
    final count = voice?.length ?? envelope!.length;
    final columns = voice != null ? _voiceColumns : 1;
    final values = Float64List(count * columns);
    if (voice != null) {
      for (var i = 0; i < count; i++) {
        final f = voice[i];
        values[i] = f.rms;
        values[count + i] = f.level;
        for (var b = 0; b < 5; b++) {
          values[(2 + b) * count + i] = f.bands[b];
        }
        values[7 * count + i] = f.zcr;
        values[8 * count + i] = f.pitchHz ?? double.nan;
      }
    } else {
      values.setAll(0, envelope!);
    }
    final body = ByteData(values.length * 8);
    for (var i = 0; i < values.length; i++) {
      body.setFloat64(i * 8, values[i], Endian.little);
    }
    final packed = zlib.encode(body.buffer.asUint8List());
    final head = ByteData(_header)
      ..setUint8(4, _version)
      ..setUint8(5, voice != null ? _voiceKind : _envelopeKind)
      ..setUint32(8, sampleRate, Endian.little)
      ..setUint32(12, sampleCount, Endian.little)
      ..setUint32(16, count, Endian.little);
    for (var i = 0; i < 4; i++) {
      head.setUint8(i, _magic.codeUnitAt(i));
    }
    return (BytesBuilder(copy: false)
          ..add(head.buffer.asUint8List())
          ..add(packed))
        .toBytes();
  }

  static FramesFile decode(Uint8List bytes) {
    if (bytes.length < _header ||
        String.fromCharCodes(bytes.sublist(0, 4)) != _magic) {
      throw const FormatException('Not a frames file');
    }
    final head = ByteData.sublistView(bytes, 0, _header);
    if (head.getUint8(4) != _version) {
      throw FormatException('Frames file version ${head.getUint8(4)}');
    }
    final kind = head.getUint8(5);
    final rate = head.getUint32(8, Endian.little);
    final samples = head.getUint32(12, Endian.little);
    final count = head.getUint32(16, Endian.little);
    final columns = switch (kind) {
      _voiceKind => _voiceColumns,
      _envelopeKind => 1,
      _ => throw FormatException('Frames file kind $kind'),
    };
    final body = Uint8List.fromList(
      zlib.decode(Uint8List.sublistView(bytes, _header)),
    );
    if (body.length != count * columns * 8) {
      throw const FormatException('Frames file is cut short');
    }
    final data = ByteData.sublistView(body);
    double at(int column, int i) =>
        data.getFloat64((column * count + i) * 8, Endian.little);
    if (kind == _envelopeKind) {
      return FramesFile.envelope(
        sampleRate: rate,
        sampleCount: samples,
        envelope: [for (var i = 0; i < count; i++) at(0, i)],
      );
    }
    return FramesFile.voice(
      sampleRate: rate,
      sampleCount: samples,
      voice: [
        for (var i = 0; i < count; i++)
          VoiceFrame(
            rms: at(0, i),
            level: at(1, i),
            bands: [for (var b = 0; b < 5; b++) at(2 + b, i)],
            zcr: at(7, i),
            pitchHz: at(8, i).isNaN ? null : at(8, i),
          ),
      ],
    );
  }
}

/// A clip's voice frames from its mono PCM16 samples at [rate], as
/// [VoiceClip] has always read them (a live voice's analyser, fed the
/// whole clip at once).
List<VoiceFrame> voiceFramesOf(int rate, Uint8List pcm) =>
    VoiceAnalyzer(sampleRate: rate).addBytes(pcm);

/// The sample rate and the PCM16 samples of a mono 16-bit PCM WAV.
(int, Uint8List) pcm16MonoFromWav(Uint8List bytes) {
  final b = ByteData.sublistView(bytes);
  String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('Not a WAV file');
  }
  int? rate;
  Uint8List? data;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final id = tag(at);
    final size = b.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ') {
      final format = b.getUint16(body, Endian.little);
      final channels = b.getUint16(body + 2, Endian.little);
      final bits = b.getUint16(body + 14, Endian.little);
      if (format != 1 || channels != 1 || bits != 16) {
        throw const FormatException('Need a mono 16-bit PCM WAV');
      }
      rate = b.getUint32(body + 4, Endian.little);
    } else if (id == 'data') {
      final end = math.min(body + size, bytes.length);
      data = Uint8List.sublistView(bytes, body, end - (end - body) % 2);
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }
  if (rate == null || data == null) {
    throw const FormatException('WAV has no format or no data');
  }
  return (rate, data);
}

/// The sample rate, channels and samples (all channels) of a PCM16 WAV, read
/// as [LoudnessEnvelope.fromWav] reads it.
(int, int, int) _pcm16Shape(Uint8List bytes) {
  final b = ByteData.sublistView(bytes);
  String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
  int? rate, channels, length;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final size = b.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (tag(at) == 'fmt ') {
      channels = b.getUint16(body + 2, Endian.little);
      rate = b.getUint32(body + 4, Endian.little);
    } else if (tag(at) == 'data') {
      length = math.min(size, bytes.length - body);
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }
  if (rate == null || channels == null || length == null) {
    throw const FormatException('WAV has no format or no data');
  }
  return (rate, channels, length ~/ 2);
}
