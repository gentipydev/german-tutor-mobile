import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'live_tutor_session.dart';
import 'voice_clip.dart';

/// One piece of the learner's mic: how loud it was (RMS, 0–1) and how long
/// it lasted.
typedef MicChunk = ({double rms, Duration length});

/// The learner's mic, opened on the device only, for the mic page's check
/// that Nico can hear them ([HelloCheck]). Nothing goes to the network.
abstract interface class MicListener {
  /// Opens the mic. The stream ends if the mic stops by itself (another
  /// app took it, a call came in). Throws if it can't open.
  Future<Stream<MicChunk>> open();

  /// Stops and lets go of the mic, and puts the sound back the way Nico's
  /// recorded lines play ([VoiceClip.audioContext]), so a line played after
  /// this sounds as before. Safe to call more than once, and while [open]
  /// is still under way.
  Future<void> close();
}

/// Mono PCM16 little-endian chunks to [MicChunk]s, carrying a stray byte
/// over to the next chunk as the live session does.
class PcmMeter {
  PcmMeter({this.rate = RecordMicListener.rate});

  /// Samples a second.
  final int rate;
  int? _odd;

  /// The chunk's loudness and length; null if it held no whole sample.
  MicChunk? add(Uint8List chunk) {
    var data = chunk;
    final carried = _odd;
    if (carried != null) {
      data = Uint8List(chunk.length + 1)
        ..[0] = carried
        ..setRange(1, chunk.length + 1, chunk);
    }
    _odd = null;
    if (data.length.isOdd) {
      _odd = data.last;
      data = Uint8List.sublistView(data, 0, data.length - 1);
    }
    final n = data.length ~/ 2;
    if (n == 0) return null;
    final view = ByteData.sublistView(data);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final v = view.getInt16(i * 2, Endian.little) / 32768.0;
      sum += v * v;
    }
    return (
      rms: math.sqrt(sum / n),
      length: Duration(microseconds: n * 1000000 ~/ rate),
    );
  }

  void reset() => _odd = null;
}

/// [MicListener] on the device's mic, through the `record` plugin, the way
/// the live session opens it (PCM16, 24 kHz, mono, to the speaker), but with
/// a recorder of its own.
///
/// On iOS the recorder switches the app's sound to play-and-record and
/// never switches it back, while Nico's recorded lines play with the
/// playback category ([VoiceClip.audioContext]); [close] puts that back.
/// Nothing may load a [VoiceClip] while the mic is open: loading sets the
/// category for the whole app, under the mic.
class RecordMicListener implements MicListener {
  RecordMicListener({
    AudioRecorder Function()? recorder,
    Future<void> Function()? restorePlayback,
  }) : _make = recorder ?? AudioRecorder.new,
       _restore = restorePlayback ?? _restoreClipSound;

  static const rate = 24000;

  final AudioRecorder Function() _make;
  final Future<void> Function() _restore;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _sub;
  StreamController<MicChunk>? _out;
  final _meter = PcmMeter();

  /// Bumped by each [close]: an [open] still under way gives up.
  int _gen = 0;

  static Future<void> _restoreClipSound() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await AudioPlayer.global.setAudioContext(VoiceClip.audioContext);
    } catch (e) {
      debugPrint('RecordMicListener: restoring the clip sound failed: $e');
    }
  }

  @override
  Future<Stream<MicChunk>> open() async {
    await close();
    final gen = _gen;
    final recorder = _recorder = _make();
    final Stream<Uint8List> stream;
    try {
      stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: rate,
          numChannels: 1,
          iosConfig: IosRecordConfig(
            categoryOptions: [
              IosAudioCategoryOption.defaultToSpeaker,
              IosAudioCategoryOption.allowBluetooth,
              IosAudioCategoryOption.allowBluetoothA2DP,
            ],
          ),
        ),
      );
    } catch (_) {
      if (gen == _gen) await close();
      rethrow;
    }
    if (gen != _gen) {
      // Closed while it opened: let go of what just opened.
      await _release(recorder);
      return const Stream.empty();
    }
    final out = _out = StreamController<MicChunk>();
    _meter.reset();
    _sub = stream.listen(
      (chunk) {
        final measured = _meter.add(chunk);
        if (measured != null && !out.isClosed) out.add(measured);
      },
      onError: (Object e) {
        debugPrint('RecordMicListener: the mic stream failed: $e');
        if (!out.isClosed) unawaited(out.close());
      },
      onDone: () {
        if (!out.isClosed) unawaited(out.close());
      },
    );
    return out.stream;
  }

  @override
  Future<void> close() async {
    _gen++;
    final sub = _sub, recorder = _recorder, out = _out;
    _sub = null;
    _recorder = null;
    _out = null;
    await sub?.cancel();
    if (out != null && !out.isClosed) unawaited(out.close());
    if (recorder == null) return;
    await _release(recorder);
    await _restore();
  }

  static Future<void> _release(AudioRecorder recorder) async {
    try {
      if (await recorder.isRecording()) await recorder.stop();
    } catch (e) {
      debugPrint('RecordMicListener: stopping the mic failed: $e');
    }
    try {
      await recorder.dispose();
    } catch (_) {}
  }
}

/// Whether the learner said something Nico could hear ("Hallo, Nico!"),
/// from their mic's loudness alone: the live session's voice activity
/// ([MicVad]) on each chunk, after the mic has settled.
///
/// Heard: a stretch of speech that ends with at least [word] of it above
/// the voice threshold, or [plenty] of it while they still speak. A cough,
/// a click or the room isn't. It can't tell words apart: what counts is
/// that the mic carries a voice.
class HelloCheck {
  /// The mic's first moments, which can click or pop: not listened to.
  static const settle = Duration(milliseconds: 200);

  /// Voice in a stretch that ended, enough for a word.
  static const word = Duration(milliseconds: 300);

  /// Voice in a stretch still going, enough to be sure.
  static const plenty = Duration(milliseconds: 1200);

  final _vad = MicVad();
  Duration _time = Duration.zero;
  Duration _loud = Duration.zero;
  bool _heard = false;

  bool get heard => _heard;

  /// They're speaking now.
  bool get speaking => _vad.speaking;

  /// Their voice, 0–1, for the orb: the room's noise left out.
  double get voice => _heard || _time < settle
      ? 0
      : LiveTutorSession.voiceShare(_vad.level, muted: false);

  /// Takes one chunk; true once heard (and from then on).
  bool add(MicChunk chunk) {
    if (_heard) return true;
    _time += chunk.length;
    if (_time <= settle) return false;
    final changed = _vad.add(chunk.rms, chunk.length);
    final loud = chunk.rms > _vad.threshold;
    if (loud) _loud += chunk.length;
    if (_vad.speaking) {
      if (_loud >= plenty) _heard = true;
    } else if (changed) {
      // A stretch of speech just ended.
      if (_loud >= word) {
        _heard = true;
      } else {
        _loud = Duration.zero;
      }
    } else if (!loud) {
      // Quiet, and no speech under way: a blip before doesn't count.
      _loud = Duration.zero;
    }
    return _heard;
  }

  /// Starts over, for another try. The room's level it learnt stays.
  void reset() {
    _vad.reset();
    _time = Duration.zero;
    _loud = Duration.zero;
    _heard = false;
  }
}
