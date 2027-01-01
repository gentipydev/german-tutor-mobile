// What plays the units' recordings on the Themen pages (AppUnitSound,
// 2026-12-17): one sound at a time, each clip from a fresh source, its cues
// on the heard position; and the phone's German voice for a word without a
// recording, only where the phone has one.
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/course/unit_sound.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';

class _Player implements AudioPlayer {
  final calls = <String>[];
  final sources = <String>[];
  final complete = StreamController<void>.broadcast();
  Duration position = Duration.zero;
  bool failing = false;

  @override
  Future<void> setSource(Source source) async {
    if (failing) throw StateError('no such file');
    calls.add('setSource');
    sources.add((source as AssetSource).path);
  }

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> setAudioContext(AudioContext ctx) async =>
      calls.add('setAudioContext');

  @override
  Future<void> setReleaseMode(ReleaseMode releaseMode) async {}

  @override
  Future<void> setPlaybackRate(double playbackRate) async =>
      calls.add('rate $playbackRate');

  @override
  Future<Duration?> getCurrentPosition() async => position;

  @override
  Stream<void> get onPlayerComplete => complete.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Voice implements FlutterTts {
  _Voice({required this.german});

  final bool german;
  final said = <String>[];
  final calls = <String>[];

  @override
  Future<dynamic> isLanguageAvailable(String language) async =>
      german && language == 'de-DE';

  @override
  Future<dynamic> setLanguage(String language) async => calls.add(language);

  @override
  Future<dynamic> setSpeechRate(double rate) async => 1;

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  /// What [speak] does until it is over; null: it is over at once.
  Completer<void>? speaking;

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    said.add(text);
    await speaking?.future;
    return 1;
  }

  @override
  Future<dynamic> stop() async => calls.add('stop');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _clip = UnitClip(
  tutor: 'emma',
  key: 'baecker/l_l1',
  length: Duration(milliseconds: 1500),
  starts: [0, 400, 800],
  face: true,
);
const _other = UnitClip(
  tutor: 'emma',
  key: 'baecker/w_brot',
  length: Duration(milliseconds: 700),
);

/// Lets what is queued run.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('a recording', () {
    test(
      'plays from a fresh source, as the tutors\' clips play, and says '
      'so to its end',
      () => () async {
        final player = _Player();
        final sound = AppUnitSound(player: () => player);
        bool? heard;
        sound.play(_clip).then((h) => heard = h);
        await _settle();
        expect(sound.playing.value, _clip);
        expect(player.sources, [_clip.asset]);
        expect(player.calls, containsAllInOrder(['setSource', 'resume']));
        expect(player.calls, contains('setAudioContext'));
        player.complete.add(null);
        await _settle();
        expect(heard, isTrue);
        expect(sound.playing.value, isNull);
      }(),
    );

    test(
      'plays more slowly when asked to, and the next one at its own speed',
      () => () async {
        final player = _Player();
        final sound = AppUnitSound(player: () => player);
        Future<List<String>> played({double speed = 1}) async {
          player.calls.clear();
          final heard = sound.play(_clip, speed: speed);
          await _settle();
          player.complete.add(null);
          expect(await heard, isTrue);
          return [
            for (final c in player.calls)
              if (c.startsWith('rate') || c == 'resume') c,
          ];
        }

        // (Nobody else's sound has the player asked for anything new.)
        expect(await played(), ['resume']);
        expect(await played(speed: 0.75), ['rate 0.75', 'resume']);
        expect(await played(speed: 0.75), ['resume']);
        expect(await played(), ['rate 1.0', 'resume']);
      }(),
    );

    test(
      'its cues run on the heard position, the rest at its end',
      () => () async {
        final player = _Player();
        final sound = AppUnitSound(player: () => player);
        final reached = <int>[];
        sound.play(
          _clip,
          cues: [
            for (final (i, ms) in _clip.starts!.indexed)
              ClipCue(Duration(milliseconds: ms), () => reached.add(i)),
          ],
        );
        await _settle();
        player.position = const Duration(milliseconds: 500);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        // 500 reported is 465 heard: the first two words.
        expect(reached, [0, 1]);
        player.complete.add(null);
        await _settle();
        expect(reached, [0, 1, 2]);
      }(),
    );

    test(
      'one at a time: a new one ends the one playing (not heard to its '
      'end); a stop ends it too',
      () => () async {
        final player = _Player();
        final sound = AppUnitSound(player: () => player);
        final results = <bool>[];
        sound.play(_clip).then(results.add);
        await _settle();
        sound.play(_other).then(results.add);
        await _settle();
        expect(results, [false]);
        expect(sound.playing.value, _other);
        sound.stop();
        await _settle();
        expect(results, [false, false]);
        expect(sound.playing.value, isNull);
        expect(player.sources, [_clip.asset, _other.asset]);
      }(),
    );

    test(
      'one that can\'t play says so, and runs its cues',
      () => () async {
        final player = _Player()..failing = true;
        final sound = AppUnitSound(player: () => player);
        var ran = 0;
        bool? heard;
        sound
            .play(_clip, cues: [ClipCue(Duration.zero, () => ran++)])
            .then((h) => heard = h);
        await _settle();
        expect(heard, isFalse);
        expect(ran, 1);
        expect(sound.playing.value, isNull);
      }(),
    );
  });

  group('the phone\'s German voice', () {
    test('a phone without one can\'t say anything', () async {
      final voice = _Voice(german: false);
      final sound = AppUnitSound(player: _Player.new, voice: () => voice);
      expect(sound.canSay, isFalse);
      await sound.prepare();
      expect(sound.canSay, isFalse);
      expect(await sound.say('die Brezel'), isFalse);
      expect(voice.said, isEmpty);
    });

    test('a phone with one says the word, in German, once known', () async {
      final voice = _Voice(german: true);
      final sound = AppUnitSound(player: _Player.new, voice: () => voice);
      await sound.prepare();
      expect(sound.canSay, isTrue);
      expect(voice.calls, contains('de-DE'));
      final said = sound.say('die Brezel');
      expect(sound.playing.value, 'die Brezel');
      expect(await said, isTrue);
      expect(voice.said, ['die Brezel']);
      expect(sound.playing.value, isNull);
    });

    test('a word that is stopped wasn\'t heard', () async {
      final voice = _Voice(german: true)..speaking = Completer();
      final sound = AppUnitSound(player: _Player.new, voice: () => voice);
      await sound.prepare();
      final said = sound.say('die Brezel');
      await _settle();
      expect(sound.playing.value, 'die Brezel');
      await sound.stop();
      expect(sound.playing.value, isNull);
      voice.speaking!.complete();
      expect(await said, isFalse);
    });

    test('a newer word is the one that plays, also once the older one is '
        'over', () async {
      final voice = _Voice(german: true);
      final sound = AppUnitSound(player: _Player.new, voice: () => voice);
      await sound.prepare();
      final older = voice.speaking = Completer();
      final first = sound.say('die Brezel');
      await _settle();
      final newer = voice.speaking = Completer();
      final second = sound.say('das Brot');
      await _settle();
      expect(voice.said, ['die Brezel', 'das Brot']);
      older.complete();
      expect(await first, isFalse);
      expect(sound.playing.value, 'das Brot');
      newer.complete();
      expect(await second, isTrue);
      expect(sound.playing.value, isNull);
    });
  });
}
