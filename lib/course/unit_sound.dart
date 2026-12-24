import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../live/voice_clip.dart';
import 'unit_clips.dart';

/// A word of a text as the phone's voice comes to it: its letters there.
/// (iOS tells every word; Android from 8 on, if the voice itself does.)
typedef SaidLetters = ({int from, int to});

/// What plays the units' recordings on the Themen pages (no tutor there,
/// so no face follows them), and says a word that has no recording in the
/// phone's own German voice (the course, 2026-12-17).
///
/// One sound at a time: playing anything stops what played. [playing] says
/// what is playing (a [UnitClip], or the text the phone says), for the
/// speaker buttons and the words that light up.
///
/// [current] is the app's (set at start-up); until then, and in tests, a
/// silent one that plays nothing and has no voice ([SilentUnitSound]).
abstract class UnitSound {
  /// What plays now; null when quiet.
  ValueListenable<Object?> get playing;

  /// Plays [clip] from its start. Each of [cues] runs when what is heard
  /// gets to it; any left run when it ends or can't play, none after a
  /// [stop]. True once it was heard to its end; false if it was stopped (or
  /// another sound took over) or couldn't play.
  Future<bool> play(UnitClip clip, {List<ClipCue> cues = const []});

  /// Whether the phone can say German ([say]): false until it is known, and
  /// on a phone without a German voice.
  bool get canSay;

  /// Says [text] in the phone's German voice; true once said to its end.
  Future<bool> say(String text);

  /// Which letters of the text the phone says now, a word at a time; null: none,
  /// or its voice doesn't tell.
  ValueListenable<SaidLetters?> get saying;

  /// Stops whatever plays.
  Future<void> stop();

  /// The app's.
  static UnitSound current = SilentUnitSound();
}

/// Plays nothing and has no voice: what the pages have until start-up made
/// the app's, and in tests.
class SilentUnitSound implements UnitSound {
  final _playing = ValueNotifier<Object?>(null);
  final _saying = ValueNotifier<SaidLetters?>(null);

  @override
  ValueListenable<Object?> get playing => _playing;

  @override
  ValueListenable<SaidLetters?> get saying => _saying;

  @override
  bool get canSay => false;

  @override
  Future<bool> play(UnitClip clip, {List<ClipCue> cues = const []}) async {
    CueSheet(cues).reach(null);
    return false;
  }

  @override
  Future<bool> say(String text) async => false;

  @override
  Future<void> stop() async {}
}

/// The app's: the recordings through one audioplayers player, as the
/// tutors' clips play ([VoiceClip.audioContext]: the media volume, mixed
/// with other apps, on silent too, no audio focus on Android); the phone's
/// voice through flutter_tts, in the same way on iOS.
class AppUnitSound implements UnitSound {
  AppUnitSound({AudioPlayer Function()? player, FlutterTts Function()? voice})
    : _makePlayer = player ?? AudioPlayer.new,
      _makeVoice = voice ?? FlutterTts.new;

  final AudioPlayer Function() _makePlayer;
  final FlutterTts Function() _makeVoice;

  final _playing = ValueNotifier<Object?>(null);
  final _saying = ValueNotifier<SaidLetters?>(null);
  AudioPlayer? _player;
  FlutterTts? _voice;
  bool _canSay = false;
  bool _sessionSet = false;

  /// Each sound's turn: a newer one ends the older.
  int _turn = 0;
  Completer<bool>? _done;
  StreamSubscription<void>? _complete;
  Timer? _tick;
  CueSheet? _cues;
  final _clock = Stopwatch();
  bool _polling = false;

  @override
  ValueListenable<Object?> get playing => _playing;

  @override
  ValueListenable<SaidLetters?> get saying => _saying;

  @override
  bool get canSay => _canSay;

  /// Finds out whether the phone has a German voice (in the background,
  /// at start-up): [canSay] from then.
  Future<void> prepare() async {
    try {
      final voice = _voice ??= _makeVoice();
      final available = await voice.isLanguageAvailable('de-DE');
      if (available != true) return;
      await voice.setLanguage('de-DE');
      // A little slower than its usual pace, for a learner.
      await voice.setSpeechRate(0.42);
      await voice.awaitSpeakCompletion(true);
      voice.setProgressHandler(_onWord);
      _canSay = true;
    } catch (e) {
      debugPrint('UnitSound: no German voice on this phone: $e');
    }
  }

  /// The phone's voice comes to a word. (Android before 8 only tells that the
  /// whole text has begun: that is no word.)
  void _onWord(String text, int from, int to, String word) {
    if (_playing.value != text || from < 0 || to > text.length) return;
    final one = !text.substring(from, to).trim().contains(' ');
    _saying.value = one && to > from ? (from: from, to: to) : null;
  }

  /// Ends the sound in progress (its future says false); the next turn.
  int _end() {
    _tick?.cancel();
    _tick = null;
    _complete?.cancel();
    _complete = null;
    _clock.stop();
    _cues?.cancel();
    _cues = null;
    final done = _done;
    _done = null;
    if (done != null && !done.isCompleted) done.complete(false);
    _saying.value = null;
    _playing.value = null;
    return ++_turn;
  }

  @override
  Future<bool> play(UnitClip clip, {List<ClipCue> cues = const []}) async {
    final turn = _end();
    unawaited(_voice?.stop());
    final done = _done = Completer<bool>();
    final sheet = _cues = CueSheet(cues);
    _playing.value = clip;
    try {
      final player = _player ??= _makePlayer();
      await player.stop();
      await player.setAudioContext(VoiceClip.audioContext);
      await player.setReleaseMode(ReleaseMode.stop);
      // A fresh source every time: on Android a clip sought back to 0 lost
      // its first 85 ms (VoiceClip.restartsAfresh).
      await player.setSource(AssetSource(clip.asset));
      if (turn != _turn) return false;
      _complete = player.onPlayerComplete.listen((_) => _finish(turn, true));
      _clock
        ..reset()
        ..start();
      _tick = Timer.periodic(
        const Duration(milliseconds: 16),
        (_) => _onTick(turn),
      );
      await player.resume();
    } catch (e) {
      debugPrint('UnitSound: playing ${clip.asset} failed: $e');
      sheet.reach(null);
      _finish(turn, false);
    }
    return done.future;
  }

  Future<void> _onTick(int turn) async {
    if (_polling) return;
    _polling = true;
    Duration? at;
    try {
      at = await _player?.getCurrentPosition();
    } catch (_) {
      at = null;
    } finally {
      _polling = false;
    }
    if (turn != _turn || at == null) return;
    _cues?.reach(VoiceClip.heardAt(at, _clock.elapsed));
  }

  void _finish(int turn, bool toTheEnd) {
    if (turn != _turn) return;
    _cues?.reach(null);
    final done = _done;
    _done = null;
    _end();
    if (done != null && !done.isCompleted) done.complete(toTheEnd);
  }

  @override
  Future<bool> say(String text) async {
    final voice = _voice;
    if (!_canSay || voice == null) return false;
    final turn = _end();
    _playing.value = text;
    try {
      await _player?.stop();
    } catch (_) {}
    if (turn != _turn) return false;
    try {
      // iOS: the tutors' clips' way of playing (on silent too, mixed with
      // other apps), set only when the phone's voice is first used, so
      // nothing of the app's sound changes before then.
      if (!_sessionSet && defaultTargetPlatform == TargetPlatform.iOS) {
        _sessionSet = true;
        await voice.setSharedInstance(true);
        await voice.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
        ]);
      }
      await voice.stop();
      await voice.speak(text);
    } catch (e) {
      debugPrint('UnitSound: saying "$text" failed: $e');
      if (turn == _turn) _saying.value = _playing.value = null;
      return false;
    }
    // (With awaitSpeakCompletion, speak returns once it was said, or
    // stopped: a stop moved the turn on.)
    final said = turn == _turn;
    if (said) _saying.value = _playing.value = null;
    return said;
  }

  @override
  Future<void> stop() async {
    _end();
    try {
      await _player?.stop();
    } catch (_) {}
    try {
      await _voice?.stop();
    } catch (_) {}
  }
}
