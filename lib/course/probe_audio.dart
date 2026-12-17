import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../live/mic_check.dart';
import '../live/voice_clip.dart';

/// One take: the file to play back (as recorded, 24 kHz) and the file a
/// recogniser reads (16 kHz mono WAV). Both on the phone only.
typedef Take = ({String play, String hear});

/// The learner's takes in Probe (the course, phase 3): each line they say,
/// recorded on the phone so they can hear it beside the model. A take never
/// leaves the phone and is deleted when the scene ends ([discard]).
///
/// The sound hands over as the mic page's does ([RecordMicListener]): no
/// clip plays or loads while the mic is open; closing it puts the sound
/// back the way the tutor's recorded lines play, so the next line sounds as
/// before, and the mic is never left open.
abstract interface class TakeRecorder {
  /// Opens the mic and records: its loudness as it comes (for the orb, and
  /// for the pause that ends a take). Throws if it can't open.
  Future<Stream<MicChunk>> start();

  /// Stops and lets go of the mic; the take (files on the phone), or null
  /// if it can't be kept.
  Future<Take?> stop();

  /// Closes the mic if it is open and deletes every take of this scene.
  Future<void> discard();
}

/// [TakeRecorder] on the device's mic: PCM16, 24 kHz, mono, as the mic page
/// and the live call open it; a take is a WAV in the app's own temporary
/// folder.
class PcmTakeRecorder implements TakeRecorder {
  PcmTakeRecorder({
    AudioRecorder Function()? recorder,
    Future<Directory> Function()? folder,
  }) : _make = recorder ?? AudioRecorder.new,
       _folder = folder ?? getTemporaryDirectory;

  static const rate = RecordMicListener.rate;

  final AudioRecorder Function() _make;
  final Future<Directory> Function() _folder;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _sub;
  StreamController<MicChunk>? _out;
  final _meter = PcmMeter();
  final _pcm = BytesBuilder(copy: false);
  final _files = <File>[];
  int _n = 0;

  @override
  Future<Stream<MicChunk>> start() async {
    await _close();
    _pcm.clear();
    _meter.reset();
    final recorder = _recorder = _make();
    final stream = await recorder.startStream(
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
    final out = _out = StreamController<MicChunk>();
    _sub = stream.listen(
      (chunk) {
        _pcm.add(chunk);
        final measured = _meter.add(chunk);
        if (measured != null && !out.isClosed) out.add(measured);
      },
      onDone: () {
        if (!out.isClosed) unawaited(out.close());
      },
      onError: (Object e) {
        if (!out.isClosed) unawaited(out.close());
      },
    );
    return out.stream;
  }

  @override
  Future<Take?> stop() async {
    await _close();
    final pcm = _pcm.takeBytes();
    if (pcm.length < 2) return null;
    try {
      final dir = await _folder();
      final n = _n++;
      final play = File('${dir.path}/probe_take_$n.wav');
      final hear = File('${dir.path}/probe_take_${n}_16k.wav');
      _files.addAll([play, hear]);
      await play.writeAsBytes(wavOf(pcm, rate), flush: true);
      await hear.writeAsBytes(
        wavOf(resample(pcm, rate, 16000), 16000),
        flush: true,
      );
      return (play: play.path, hear: hear.path);
    } catch (e) {
      debugPrint('PcmTakeRecorder: the take could not be kept: $e');
      return null;
    }
  }

  @override
  Future<void> discard() async {
    await _close();
    _pcm.clear();
    for (final file in _files) {
      try {
        if (file.existsSync()) await file.delete();
      } catch (e) {
        debugPrint('PcmTakeRecorder: a take was not deleted: $e');
      }
    }
    _files.clear();
  }

  Future<void> _close() async {
    final sub = _sub, recorder = _recorder, out = _out;
    _sub = null;
    _recorder = null;
    _out = null;
    await sub?.cancel();
    if (out != null && !out.isClosed) unawaited(out.close());
    if (recorder == null) return;
    try {
      if (await recorder.isRecording()) await recorder.stop();
    } catch (e) {
      debugPrint('PcmTakeRecorder: stopping the mic: $e');
    }
    await recorder.dispose();
    // The sound back the way the tutor's lines play.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await AudioPlayer.global.setAudioContext(VoiceClip.audioContext);
      } catch (e) {
        debugPrint('PcmTakeRecorder: restoring the clip sound: $e');
      }
    }
  }

  /// Mono PCM16 little-endian [pcm] from [from] Hz to [to] Hz (linear).
  static Uint8List resample(Uint8List pcm, int from, int to) {
    final input = ByteData.sublistView(pcm);
    final n = pcm.length ~/ 2;
    final m = n * to ~/ from;
    final out = ByteData(m * 2);
    for (var i = 0; i < m; i++) {
      final x = i * from / to;
      final a = x.floor().clamp(0, n - 1), b = (a + 1).clamp(0, n - 1);
      final t = x - a;
      final va = input.getInt16(a * 2, Endian.little);
      final vb = input.getInt16(b * 2, Endian.little);
      out.setInt16(i * 2, (va + (vb - va) * t).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  /// Mono PCM16 little-endian [pcm] at [rate] as a WAV file's bytes.
  static Uint8List wavOf(Uint8List pcm, int rate) {
    final header = ByteData(44);
    void text(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        header.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    header.setUint32(4, 36 + pcm.length, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    header
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, rate, Endian.little)
      ..setUint32(28, rate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little);
    text(36, 'data');
    header.setUint32(40, pcm.length, Endian.little);
    return (BytesBuilder(copy: false)
          ..add(header.buffer.asUint8List())
          ..add(pcm))
        .takeBytes();
  }
}

/// Plays the learner's take (a file on the phone) the way the tutor's
/// lines play ([VoiceClip.audioContext]).
abstract interface class TakePlayer {
  /// Plays [path]; completes when it has played (or couldn't).
  Future<void> play(String path);
  Future<void> stop();
  Future<void> dispose();
}

class DeviceTakePlayer implements TakePlayer {
  AudioPlayer? _player;
  Completer<void>? _done;

  @override
  Future<void> play(String path) async {
    await stop();
    final player = _player ??= AudioPlayer();
    final done = _done = Completer<void>();
    try {
      await player.setAudioContext(VoiceClip.audioContext);
      await player.setReleaseMode(ReleaseMode.stop);
      final sub = player.onPlayerComplete.listen((_) {
        if (!done.isCompleted) done.complete();
      });
      await player.play(DeviceFileSource(path));
      await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
      await sub.cancel();
    } catch (e) {
      debugPrint('DeviceTakePlayer: $e');
      if (!done.isCompleted) done.complete();
    }
  }

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete();
    try {
      await _player?.stop();
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _player?.dispose();
    _player = null;
  }
}

/// Checking what the learner said (the course, phase 3): one interface,
/// with "no recognition" ([NoRecognizer]) as its fallback and default. A
/// recogniser never blocks the scene: it is off when unavailable or
/// declined, and the learner then hears their own take beside the model
/// and says themselves whether it fits ("Passt", "Nochmal").
///
/// It reads a take already recorded ([Take.hear]), so the mic has one user
/// only, and it is told the line the learner tried to say ([expected]).
abstract interface class LineRecognizer {
  /// Whether it can check a take now: ready on the phone, and wanted.
  Future<bool> available();

  /// What it heard in [take] (a 16 kHz mono WAV on the phone); null if it
  /// couldn't say.
  Future<String?> hear(String take, {required String expected});

  /// Whether what it hears leaves the phone (a platform recogniser that may
  /// send audio to its maker's servers); false: on the phone only.
  bool get leavesPhone;

  /// Lets go of what it holds in memory (after a scene).
  Future<void> release();
}

/// No recognition: the scene's own way (record, compare, rate).
class NoRecognizer implements LineRecognizer {
  const NoRecognizer();

  @override
  Future<bool> available() async => false;

  @override
  Future<String?> hear(String take, {required String expected}) async => null;

  @override
  bool get leavesPhone => false;

  @override
  Future<void> release() async {}
}

/// How much of a line a learner said, by its words (no score is ever
/// shown): which of the line's words were heard, and whether most of its
/// content words were.
class LineMatch {
  LineMatch(this.line, String heard)
    : heard = {for (final w in _words(heard)) _fold(w)};

  final String line;
  final Set<String> heard;

  static final _word = RegExp(r"[\p{L}\p{N}]+(?:['’][\p{L}]+)*", unicode: true);

  /// Short function words, which don't decide whether a line was said.
  static const _small = {
    'ich',
    'du',
    'er',
    'sie',
    'es',
    'wir',
    'ihr',
    'der',
    'die',
    'das',
    'den',
    'dem',
    'des',
    'ein',
    'eine',
    'einen',
    'und',
    'oder',
    'ja',
    'nein',
    'zu',
    'in',
    'im',
    'am',
    'an',
    'auf',
    'mit',
    'bitte',
    'danke',
    'mir',
    'mich',
  };

  static List<String> _words(String text) => [
    for (final m in _word.allMatches(text)) m.group(0)!,
  ];

  static String _fold(String w) {
    final s = w.toLowerCase().replaceAll('ß', 'ss');
    return s.length > 3 && s.endsWith('e') ? s.substring(0, s.length - 1) : s;
  }

  /// The line's words, each with whether it was heard (for lighting them).
  List<(String, bool)> get words => [
    for (final w in _words(line)) (w, heard.contains(_fold(w))),
  ];

  /// Whether most of its content words were heard (two thirds or more).
  bool get mostly {
    final content = [
      for (final w in _words(line))
        if (!_small.contains(w.toLowerCase())) _fold(w),
    ];
    final wanted = content.isEmpty
        ? [for (final w in _words(line)) _fold(w)]
        : content;
    if (wanted.isEmpty) return false;
    final got = wanted.where(heard.contains).length;
    return got * 3 >= wanted.length * 2;
  }
}
