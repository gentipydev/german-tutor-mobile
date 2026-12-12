import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../widgets/tutor_lip_sync.dart';

/// A clip's loudness, 0–1, in [frame] steps, worked out from 16-bit PCM WAV
/// bytes. It stands in for the level a live voice stream would report.
class LoudnessEnvelope {
  LoudnessEnvelope._(this.values);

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

  static Future<LoudnessEnvelope> load(String asset) async {
    final data = await rootBundle.load(asset);
    return fromWav(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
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
    return LoudnessEnvelope._(values);
  }
}

/// Plays the bundled recordings in turn and drives [TutorLipSync] from each
/// one's loudness, read at the player's position so the mouth stays in sync.
class AudioLipSyncPlayer {
  AudioLipSyncPlayer({this.clips = defaultClips});

  static const defaultClips = [
    // Lingua Libre recordings (LL-Q188 deu), renamed to plain ASCII: iOS
    // failed to load the original names with `(`, `)` and `ü`.
    'audio/tragbare_katze.wav',
    'audio/risikoappetit.wav',
    'audio/ohrenentzuendung.wav',
    'audio/klaustrophobie.wav',
  ];

  /// Quiet between clips, with the lips relaxed (not the talking cycle).
  static const pause = Duration(milliseconds: 800);

  /// The glow follows the voice more slowly than the mouth, so it breathes
  /// with phrases and stress and doesn't flicker on each syllable.
  static const glowAttack = Duration(milliseconds: 120);
  static const glowRelease = Duration(milliseconds: 450);

  /// Paths under `assets/` (audioplayers' `AssetSource` adds the prefix).
  final List<String> clips;

  /// A slow-moving voice level, 0–1, for the tutor's `AmbientGlow`.
  final glow = ValueNotifier<double>(0);

  final _player = AudioPlayer();
  final _envelopes = <String, LoudnessEnvelope>{};
  StreamSubscription<void>? _complete;
  Timer? _tick;
  Timer? _gap;
  TutorLipSync? _lipSync;
  LoudnessEnvelope? _playing;
  int _clip = 0;
  int _run = 0;

  /// One-pole follower from [current] towards [target] over [dt], rising
  /// with the [attack] time constant and falling with [release]: the same
  /// filter as `TutorLipSync.pushLoudness`.
  static double smooth(
    double current,
    double target,
    Duration dt,
    Duration attack,
    Duration release,
  ) {
    final t = target.clamp(0.0, 1.0);
    final tau = t > current ? attack : release;
    final k = 1 - math.exp(-dt.inMicroseconds / tau.inMicroseconds);
    return (current + (t - current) * k).clamp(0.0, 1.0);
  }

  Future<void> start(TutorLipSync lipSync) async {
    await stop();
    final run = ++_run;
    _lipSync = lipSync;
    _clip = 0;
    _complete = _player.onPlayerComplete.listen((_) => _onComplete(run));
    // Play through the iOS silent switch, as a spoken lesson should.
    await _player.setAudioContext(
      AudioContextConfig(respectSilence: false).build(),
    );
    if (run != _run) return;
    // One tick for the whole run, so in the gaps between clips the glow
    // eases down instead of snapping off.
    final clock = Stopwatch()..start();
    _tick = Timer.periodic(const Duration(milliseconds: 33), (_) async {
      final env = _playing;
      final pos = env == null ? null : await _player.getCurrentPosition();
      if (run != _run) return;
      final dt = clock.elapsed;
      clock.reset();
      final target = env != null && pos != null ? env.at(pos) : 0.0;
      if (env != null) lipSync.pushLoudness(target, dt);
      glow.value = smooth(glow.value, target, dt, glowAttack, glowRelease);
    });
    try {
      await _play(run);
    } catch (e, s) {
      debugPrint('AudioLipSyncPlayer: playing ${clips[_clip]} failed: $e\n$s');
    }
  }

  Future<void> _play(int run) async {
    final lipSync = _lipSync;
    if (lipSync == null || run != _run) return;
    final clip = clips[_clip];
    final env = _envelopes[clip] ??= await LoudnessEnvelope.load(
      'assets/$clip',
    );
    if (run != _run) return;
    lipSync.set(viseme: TutorViseme.open, level: 0, held: false);
    await _player.play(AssetSource(clip));
    if (run != _run) return;
    _playing = env;
  }

  void _onComplete(int run) {
    if (run != _run) return;
    _playing = null;
    _lipSync?.set(viseme: TutorViseme.open, level: 0);
    _clip = (_clip + 1) % clips.length;
    _gap = Timer(pause, () => _play(run));
  }

  Future<void> stop() async {
    _run++;
    _tick?.cancel();
    _tick = null;
    _gap?.cancel();
    _playing = null;
    await _complete?.cancel();
    _complete = null;
    _lipSync?.stop();
    _lipSync = null;
    glow.value = 0;
    await _player.stop();
  }

  Future<void> dispose() async {
    await stop();
    glow.dispose();
    await _player.dispose();
  }
}
