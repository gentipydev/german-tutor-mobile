import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../live/clip_frames.dart';
import '../live/loudness_envelope.dart';
import '../widgets/tutor_lip_sync.dart';

export '../live/loudness_envelope.dart';

/// Plays the bundled recordings in turn and drives [TutorLipSync] from each
/// one's loudness, read at the player's position so the mouth stays in sync.
class AudioLipSyncPlayer {
  AudioLipSyncPlayer({this.clips = defaultClips});

  static const defaultClips = [
    // Lingua Libre recordings (LL-Q188 deu), renamed to plain ASCII: iOS
    // failed to load the original names with `(`, `)` and `ü`. Their WAV
    // masters are in audio_masters/ (tools/audio/build_clips.py).
    'audio/tragbare_katze.m4a',
    'audio/risikoappetit.m4a',
    'audio/ohrenentzuendung.m4a',
    'audio/klaustrophobie.m4a',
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

  /// The loudness of [clip] (a path under `assets/`), from the frames file
  /// shipped next to it: the envelope [LoudnessEnvelope.fromWav] reads from
  /// its WAV master.
  static Future<LoudnessEnvelope> loadEnvelope(String clip) async {
    final data = await rootBundle.load('assets/${FramesFile.pathOf(clip)}');
    final file = FramesFile.decode(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return LoudnessEnvelope(
      file.envelope ?? (throw FormatException('$clip has no envelope')),
    );
  }

  Future<void> _play(int run) async {
    final lipSync = _lipSync;
    if (lipSync == null || run != _run) return;
    final clip = clips[_clip];
    final env = _envelopes[clip] ??= await loadEnvelope(clip);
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
