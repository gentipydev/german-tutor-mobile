import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../widgets/tutor_lip_sync.dart';
import 'clip_frames.dart';
import 'viseme_estimator.dart';
import 'viseme_track.dart';
import 'voice_analyzer.dart';

export 'clip_frames.dart' show pcm16MonoFromWav;

/// Something to do when a clip's playback reaches [at]: a caption, a look,
/// a button, timed to a word of a recording whose words are known.
class ClipCue {
  const ClipCue(this.at, this.run);

  final Duration at;
  final VoidCallback run;
}

/// A clip's [ClipCue]s, fired in time order as playback passes them; cues
/// at the same time in the order they were given (a line's word cues can
/// take a sheet past the length where `List.sort` stops keeping that
/// order).
class CueSheet {
  CueSheet(Iterable<ClipCue> cues) : _cues = _inOrder(cues);

  static List<ClipCue> _inOrder(Iterable<ClipCue> cues) {
    final indexed = [...cues.indexed]
      ..sort((a, b) {
        final byTime = a.$2.at.compareTo(b.$2.at);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    return [for (final (_, cue) in indexed) cue];
  }

  final List<ClipCue> _cues;
  int _next = 0;

  /// Fires every cue up to [position] not fired yet; every one left when
  /// [position] is null.
  void reach(Duration? position) {
    while (_next < _cues.length &&
        (position == null || _cues[_next].at <= position)) {
      _cues[_next++].run();
    }
  }

  /// Drops the cues not fired yet.
  void cancel() => _next = _cues.length;
}

/// A recorded line in Nico's voice (an AAC `.m4a` under `assets/`, made
/// from its WAV master in audio_masters/ by tools/audio/build_clips.py),
/// played with his mouth following it, read at the player's position.
///
/// The mouth's shapes come from the clip's hand-timed [track] when it has
/// one; otherwise they're guessed from the sound as in a live session (the
/// same [VoiceAnalyzer] and [VisemeEstimator]). Either way, how far it opens
/// follows the voice's loudness. The frames for both come with the clip
/// ([FramesFile], `<clip>.frames`): its master's, as [analyse] reads them,
/// so nothing is decoded on the phone.
///
/// [play]'s cues run off the same position, so whatever is timed to his
/// words stays with his voice even when the sound starts late. The position
/// is the one heard, not the one the player reports ([heardAt]).
///
/// It plays the way his live voice does: at the media volume, even with the
/// phone on silent or vibrate, mixed with whatever else is playing (the
/// learner's music goes on). See [audioContext].
class VoiceClip {
  VoiceClip(this.asset, this.lipSync, {this.track});

  /// How every clip plays.
  ///
  /// - iOS: the playback category, so the silent switch doesn't mute him,
  ///   mixed with other apps' sound.
  /// - Android: speech at the media volume (not the ringtone's, which
  ///   vibrate and Do Not Disturb mute), and no audio focus: audioplayers
  ///   (5.3.0 on Android) pauses a clip for good when it loses focus, to
  ///   another clip or to the microphone, leaving the rest of its line
  ///   silent.
  static final audioContext = AudioContext(
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
    android: const AudioContextAndroid(
      contentType: AndroidContentType.speech,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  /// How long before the sound that follows an m, b, p his lips part.
  ///
  /// Every other shape is taken a whole lead ([TutorLipSync.lead], 90 ms)
  /// before its sound, because the jaw needs that long to get there. Lips
  /// that are together part in a frame: let go a lead early, they were open
  /// for up to 90 ms of an m's hum or a b's closure (a tenth of the 114
  /// m, b, p in the recorded lines by more than 75 ms; a line that starts on
  /// one, "Melde dich…", always). Held until 45 ms before the next sound
  /// they part 23 ms before it at the median and never more than 43
  /// (2026-12-10, tools/face_check/voice_clean_2026_12_10/lipsync,
  /// RELEASE_MS).
  static const lipsPartBefore = Duration(milliseconds: 45);

  /// How far the player's position runs ahead of the sound.
  ///
  /// The player says where it is in the clip; what is heard at that moment
  /// is this much earlier, still on its way out. Measured on the iOS
  /// simulator (2026-12-10, tools/face_check/voice_clean_2026_12_10/sync:
  /// every position the player reported in a run, against the run's own
  /// recorded sound): 36 ms, the same to within 1 ms from a clip's start to
  /// its end (24 ms for two short clips). So his mouth, and everything cued
  /// to his words, ran 36 ms earlier than meant. A phone's own speaker is of
  /// this order; Bluetooth adds far more, which nothing here knows about.
  static const outputLag = Duration(milliseconds: 35);

  /// How long the player takes from being told to play to its first sound
  /// (measured with [outputLag]: 92 to 106 ms). For the first 65 to 85 ms of
  /// that it reports 0, and a mouth that followed the 0 began the line's
  /// first sound up to 190 ms before it was heard.
  static const startDelay = Duration(milliseconds: 100);

  /// Whether a clip played again starts afresh (its player released and
  /// given the clip again) rather than sought back to 0: on Android.
  ///
  /// Android's MediaPlayer, sought to 0 in an AAC clip, starts decoding at
  /// the packet that holds 0 and skips the encoder's whole start-up again
  /// from there: the clip played again without its first 85 ms (two AAC
  /// frames; measured on an Android 16 emulator, 2026-12-16), and its first
  /// word with it where that comes early ("Genau!" at 41 ms). Started
  /// afresh, every play is a first play, which starts at the clip's first
  /// sample. iOS plays a clip sought to 0 from its first sample (the same
  /// day, on the simulator) and goes on doing so.
  @visibleForTesting
  static bool get restartsAfresh =>
      debugRestartsAfresh ?? defaultTargetPlatform == TargetPlatform.android;

  /// Overrides [restartsAfresh] in tests.
  @visibleForTesting
  static bool? debugRestartsAfresh;

  /// The position heard when the player reports [reported], [sincePlay]
  /// after it was told to play.
  ///
  /// Once the player moves: its position less [outputLag]. While it still
  /// reports 0: counted down to the first sound from [startDelay], and held
  /// just before it if the player takes longer than that (it never runs
  /// ahead of a player that hasn't started). Negative before the first
  /// sample is heard. (The Themen pages' player times a line's words by it
  /// too: `UnitSound`.)
  static Duration heardAt(Duration reported, Duration sincePlay) {
    if (reported > Duration.zero) return reported - outputLag;
    final counted = sincePlay - startDelay;
    return counted < -outputLag ? counted : -outputLag;
  }

  /// The path under `assets/`, e.g. `audio/greetings/hallo.m4a`.
  final String asset;

  final TutorLipSync lipSync;

  /// The clip's mouth shapes, timed by hand to its words; null guesses them.
  final VisemeTrack? track;

  AudioPlayer? _player;
  Source? _source;
  List<VoiceFrame> _frames = const [];
  final _visemes = VisemeEstimator();
  CueSheet? _cues;
  StreamSubscription<void>? _complete;
  Timer? _tick;
  final _clock = Stopwatch();
  Duration _lastTick = Duration.zero;
  int _next = 0;
  double _level = 0;
  bool _polling = false;
  bool _played = false;
  bool _disposed = false;
  int _run = 0;

  /// The clip's frames, and where the player finds its sound: this one's are
  /// in the app. (A sentence of the learner's in the tutor's voice brings its
  /// own: `SentenceClip`.)
  @protected
  Future<(List<VoiceFrame>, Source)> open() async {
    final data = await rootBundle.load('assets/${FramesFile.pathOf(asset)}');
    final frames = FramesFile.decode(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    ).voice;
    if (frames == null) throw FormatException('$asset has no voice frames');
    return (frames, AssetSource(asset));
  }

  /// Reads the clip's frames and readies the player. False if it can't
  /// play.
  Future<bool> load() async {
    try {
      final (frames, source) = await open();
      if (_disposed) return false;
      _frames = frames;
      _source = source;
      final player = _player = AudioPlayer();
      await player.setAudioContext(audioContext);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(source);
      return !_disposed;
    } catch (e, s) {
      debugPrint('VoiceClip: loading $asset failed: $e\n$s');
      return false;
    }
  }

  /// Plays the clip from the start, the mouth following it, and hands the
  /// mouth back to the mood when it ends. Each of [cues] runs when the
  /// player gets to it; any left run when the clip ends or can't play, and
  /// none after [stop].
  Future<void> play({List<ClipCue> cues = const []}) async {
    final player = _player;
    if (player == null || _disposed) return;
    final run = _halt();
    _cues?.cancel();
    _cues = CueSheet(cues);
    _next = 0;
    _level = 0;
    _visemes.reset();
    _complete = player.onPlayerComplete.listen((_) => _finish(run));
    _clock
      ..reset()
      ..start();
    _lastTick = Duration.zero;
    _tick = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _onTick(run),
    );
    try {
      if (_played) {
        await player.setVolume(1);
        if (restartsAfresh) {
          await player.release();
          await player.setSource(_source!);
          // Stopped, played again or gone while it got ready: not ours.
          if (run != _run || _disposed) return;
          // Counted from now, as on a first play: the player was only just
          // told to play.
          _clock
            ..reset()
            ..start();
          _lastTick = Duration.zero;
        } else {
          await player.seek(Duration.zero);
        }
      }
      _played = true;
      await player.resume();
    } catch (e, s) {
      debugPrint('VoiceClip: playing $asset failed: $e\n$s');
      _finish(run);
    }
  }

  Future<void> _onTick(int run) async {
    if (_polling) return;
    _polling = true;
    Duration? pos;
    try {
      pos = await _player?.getCurrentPosition();
    } catch (_) {
      pos = null;
    } finally {
      _polling = false;
    }
    if (run != _run || pos == null) return;
    final now = _clock.elapsed;
    final dt = now - _lastTick;
    _lastTick = now;
    follow(heardAt(pos, now), dt);
  }

  /// Moves the mouth to [position] in the clip (what is heard now: see
  /// [heardAt]; negative before its first sample), [elapsed] after the last
  /// call: walks the frames up to the position plus the lead, as the live
  /// session's face loop does, and runs the cues it has reached. The mouth
  /// runs ahead of the sound by the lead the face asks for
  /// ([TutorLipSync.lead]). The player's tick calls it; tests call it
  /// directly, after setting [frames] (and [cues]).
  @visibleForTesting
  void follow(Duration position, Duration elapsed) {
    final leadFrames =
        lipSync.lead.inMicroseconds ~/ VoiceAnalyzer.frame.inMicroseconds;
    final lead = VoiceAnalyzer.frame * leadFrames;
    final target =
        position.inMicroseconds ~/ VoiceAnalyzer.frame.inMicroseconds +
        leadFrames;
    while (_next <= target && _next < _frames.length) {
      final ahead = _frames.sublist(
        _next + 1,
        math.min(_frames.length, _next + 7),
      );
      _visemes.next(_frames[_next], ahead);
      _level = _frames[_next].level;
      _next++;
    }
    var viseme = track?.at(position + lead) ?? _visemes.current;
    // His lips stay together until just before the sound after an m, b, p.
    if (viseme != TutorViseme.bmp &&
        track?.at(position + lipsPartBefore) == TutorViseme.bmp) {
      viseme = TutorViseme.bmp;
    }
    lipSync
      ..ahead = track?.at(position + lead + TutorLipSync.aheadBy)
      ..aheadLips = track?.at(position + lead + TutorLipSync.lipsAheadBy)
      ..set(viseme: viseme, held: false)
      ..pushLoudness(_level, elapsed);
    _cues?.reach(position);
  }

  /// The clip's voice frames, normally from [load].
  @visibleForTesting
  set frames(List<VoiceFrame> frames) => _frames = frames;

  /// The cues [follow] runs, normally from [play].
  @visibleForTesting
  set cues(List<ClipCue> cues) => _cues = CueSheet(cues);

  void _finish(int run) {
    if (run != _run) return;
    _halt();
    lipSync.stop();
    // What the clip didn't get to (it ended early, or couldn't play) still
    // happens, so nothing waits on it.
    _cues?.reach(null);
  }

  /// Ends the run in progress (its tick and completion); returns the next.
  int _halt() {
    _tick?.cancel();
    _tick = null;
    _complete?.cancel();
    _complete = null;
    _clock.stop();
    return ++_run;
  }

  /// Stops playing, drops the cues not reached yet and gives the mouth back
  /// to the mood.
  Future<void> stop() async {
    if (_disposed) return;
    _cues?.cancel();
    _halt();
    lipSync.stop();
    try {
      await _player?.stop();
    } catch (_) {}
  }

  /// How long [fadeOut] takes: too short to hear as a fade, long enough not
  /// to click or to sound cut off.
  static const fade = Duration(milliseconds: 120);

  /// [stop], his voice fading out over [fade] first: for a line the learner
  /// leaves while he's in it (the carousel). The cues not reached yet are
  /// dropped and the mouth is given back at once.
  Future<void> fadeOut() async {
    final player = _player;
    if (_disposed || player == null || _tick == null) return stop();
    _cues?.cancel();
    final run = _halt();
    lipSync.stop();
    const steps = 8;
    for (var i = 1; i <= steps; i++) {
      await Future<void>.delayed(fade ~/ steps);
      // Played again, or gone: the volume is theirs.
      if (_disposed || run != _run) return;
      try {
        await player.setVolume(1 - i / steps);
      } catch (_) {}
    }
    if (_disposed || run != _run) return;
    await stop();
    try {
      await player.setVolume(1);
    } catch (_) {}
  }

  /// Releases the player. Leaves [lipSync] alone: its owner may be
  /// disposing it too.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cues?.cancel();
    _halt();
    final player = _player;
    _player = null;
    await player?.dispose();
  }

  /// The clip's voice frames, from its WAV master's [bytes]: what
  /// tools/audio/build_clips.py ships next to the clip, and [load] reads.
  static List<VoiceFrame> analyse(Uint8List bytes) {
    final (rate, pcm) = pcm16MonoFromWav(bytes);
    return voiceFramesOf(rate, pcm);
  }
}
