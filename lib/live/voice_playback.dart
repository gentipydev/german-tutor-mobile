import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

/// Plays the tutor's streamed PCM16 and keeps an exact count of the samples
/// heard, so lip sync and timed cues follow the *played* voice, not the
/// network.
///
/// Positions are sample indexes on one stream that only grows: received
/// audio is appended at [received], playback reads at [position]. Gaps
/// (the model pausing) just stop both; nothing depends on wall time.
class VoicePlayback {
  VoicePlayback({this.sampleRate = 24000});

  final int sampleRate;

  /// Buffer this much before starting, against network jitter.
  static const jitter = Duration(milliseconds: 120);

  /// Ask for more when the native queue drops below this.
  static const lowWater = Duration(milliseconds: 160);

  /// Feed at most this much per callback.
  static const chunk = Duration(milliseconds: 240);

  int _samples(Duration d) => sampleRate * d.inMicroseconds ~/ 1000000;

  final _queue = <Int16List>[];
  int _queued = 0;
  int _queueOffset = 0; // samples already taken from _queue.first

  int _received = 0;
  int _fed = 0;

  // Native-queue estimate: [_nativeLeft] samples at [_nativeAt].
  int _nativeLeft = 0;
  final _clock = Stopwatch()..start();
  Duration _nativeAt = Duration.zero;

  bool _ready = false;
  bool _started = false;
  int? _pendingOddByte;

  /// The plugin is set up ([init]) and not released since.
  bool _setUp = false;

  /// Samples received so far (where newly arriving audio lands).
  int get received => _received;

  /// Samples played so far (estimated between native callbacks).
  int get position => _fed - _nativeLeftNow;

  /// Audio waiting (ours + native), in samples.
  int get backlog => _received - position;

  Future<void> init() async {
    await FlutterPcmSound.setLogLevel(LogLevel.error);
    await FlutterPcmSound.setup(
      sampleRate: sampleRate,
      channelCount: 1,
      // Shared with the mic; the recorder then routes it to the speaker.
      iosAudioCategory: IosAudioCategory.playAndRecord,
    );
    await FlutterPcmSound.setFeedThreshold(_samples(lowWater));
    FlutterPcmSound.setFeedCallback(_onFeed);
    _setUp = true;
    _ready = true;
    // What came before it was ready (the call's sound held back while a
    // recorded line finished, `LiveTutorSession.audioAfter`) plays now, as
    // it would have on arrival.
    if (!_started && _queued >= _samples(jitter)) {
      _started = true;
      _feed();
    }
  }

  /// Appends little-endian PCM16; any odd trailing byte waits for the next.
  void add(Uint8List bytes) {
    var data = bytes;
    if (_pendingOddByte != null) {
      data = Uint8List(bytes.length + 1)
        ..[0] = _pendingOddByte!
        ..setRange(1, bytes.length + 1, bytes);
      _pendingOddByte = null;
    }
    if (data.length.isOdd) {
      _pendingOddByte = data.last;
      data = Uint8List.sublistView(data, 0, data.length - 1);
    }
    if (data.isEmpty) return;
    final samples = Int16List(data.length ~/ 2);
    final view = ByteData.sublistView(data);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = view.getInt16(i * 2, Endian.little);
    }
    _queue.add(samples);
    _queued += samples.length;
    _received += samples.length;
    if (!_started && _ready && _queued >= _samples(jitter)) {
      _started = true;
      _feed();
    } else if (_started && _nativeLeftNow == 0) {
      // Drained earlier (underrun or pause): restart right away.
      _feed();
    }
  }

  /// Samples still queued natively, estimated from the last callback.
  int get _nativeLeftNow =>
      math.max(0, _nativeLeft - _samples(_clock.elapsed - _nativeAt));

  void _onFeed(int remaining) {
    _nativeLeft = remaining;
    _nativeAt = _clock.elapsed;
    if (_queued == 0) {
      if (remaining == 0) _started = false; // re-buffer the next turn
      return;
    }
    _feed();
  }

  void _feed() {
    if (_queued == 0) return;
    final n = math.min(_queued, _samples(chunk));
    final out = Int16List(n);
    var filled = 0;
    while (filled < n) {
      final head = _queue.first;
      final take = math.min(n - filled, head.length - _queueOffset);
      out.setRange(filled, filled + take, head, _queueOffset);
      filled += take;
      _queueOffset += take;
      if (_queueOffset >= head.length) {
        _queue.removeAt(0);
        _queueOffset = 0;
      }
    }
    _queued -= n;
    final left = _nativeLeftNow;
    _fed += n;
    _nativeLeft = left + n;
    _nativeAt = _clock.elapsed;
    FlutterPcmSound.feed(PcmArrayInt16(bytes: ByteData.sublistView(out)))
        .catchError((Object e) => debugPrint('VoicePlayback: feed failed: $e'));
  }

  /// Drops everything not yet heard (barge-in). The native queue is
  /// recreated, so the voice stops at once; [position] jumps to [received].
  Future<void> flush() async {
    _queue.clear();
    _queued = 0;
    _queueOffset = 0;
    _pendingOddByte = null;
    _started = false;
    _fed = _received;
    _nativeLeft = 0;
    _nativeAt = _clock.elapsed;
    if (!_ready) return;
    _ready = false;
    _setUp = false;
    await FlutterPcmSound.release();
    await init();
  }

  Future<void> dispose() async {
    _ready = false;
    // Never set up (held back, then gone): nothing to release.
    if (!_setUp) return;
    _setUp = false;
    FlutterPcmSound.setFeedCallback(null);
    await FlutterPcmSound.release();
  }
}
