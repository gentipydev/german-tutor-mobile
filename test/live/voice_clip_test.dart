import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/widgets/tutor_mouth.dart';

const _rate = 24000;

/// A 200 Hz tone (a voice stand-in) or silence, [ms] long.
List<int> _tone(int ms) => [
  for (var i = 0; i < _rate * ms ~/ 1000; i++)
    (8000 * math.sin(2 * math.pi * 200 * i / _rate)).round(),
];
List<int> _silence(int ms) => List.filled(_rate * ms ~/ 1000, 0);

/// A WAV of [samples]; [extra] chunks go between "fmt " and "data", as
/// afconvert's "FLLR" padding does.
Uint8List _wav(
  List<int> samples, {
  int channels = 1,
  int format = 1,
  Map<String, int> extra = const {},
}) {
  final out = BytesBuilder();
  void tag(String s) => out.add(s.codeUnits);
  void u32(int v) => out.add(
    (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List(),
  );
  void u16(int v) => out.add(
    (ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List(),
  );
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  tag('RIFF');
  u32(0); // size: not read
  tag('WAVE');
  tag('fmt ');
  u32(16);
  u16(format);
  u16(channels);
  u32(_rate);
  u32(_rate * 2 * channels);
  u16(2 * channels);
  u16(16);
  for (final MapEntry(key: id, value: size) in extra.entries) {
    tag(id);
    u32(size);
    out.add(Uint8List(size + size % 2));
  }
  tag('data');
  u32(samples.length * 2);
  out.add(data.buffer.asUint8List());
  return out.toBytes();
}

void main() {
  group('pcm16MonoFromWav', () {
    test('reads the rate and the samples, skipping other chunks', () {
      final samples = _tone(50);
      final (rate, pcm) = pcm16MonoFromWav(
        _wav(samples, extra: {'FLLR': 3, 'LIST': 10}),
      );
      expect(rate, _rate);
      expect(pcm.lengthInBytes, samples.length * 2);
      expect(ByteData.sublistView(pcm).getInt16(2, Endian.little), samples[1]);
    });

    test('turns down what it can\'t analyse', () {
      expect(
        () => pcm16MonoFromWav(_wav(_tone(10), channels: 2)),
        throwsFormatException,
      );
      expect(
        () => pcm16MonoFromWav(_wav(_tone(10), format: 3)),
        throwsFormatException,
      );
      expect(
        () => pcm16MonoFromWav(Uint8List.fromList('not a wav'.codeUnits)),
        throwsFormatException,
      );
    });
  });

  group('a viseme track', () {
    const track = VisemeTrack([
      (100, TutorViseme.open),
      (300, TutorViseme.bmp),
      (400, TutorViseme.closed),
    ]);

    test('holds each shape until the next; rest before the first', () {
      TutorViseme at(int ms) => track.at(Duration(milliseconds: ms));
      expect(at(0), TutorViseme.rest);
      expect(at(99), TutorViseme.rest);
      expect(at(100), TutorViseme.open);
      expect(at(299), TutorViseme.open);
      expect(at(300), TutorViseme.bmp);
      expect(at(5000), TutorViseme.closed);
    });

    test('sets the clip\'s shapes, 90 ms ahead; the voice sets the jaw', () {
      final lipSync = TutorLipSync();
      expect(lipSync.lead, MouthMixer.lead);
      final clip = VoiceClip('x.m4a', lipSync, track: track)
        ..frames = VoiceClip.analyse(_wav([..._silence(100), ..._tone(400)]));
      const tick = Duration(milliseconds: 16);
      clip.follow(Duration.zero, tick); // shows 90 ms
      expect(lipSync.viseme, TutorViseme.rest);
      clip.follow(const Duration(milliseconds: 10), tick); // shows 100 ms
      expect(lipSync.viseme, TutorViseme.open);
      for (var ms = 26; ms < 200; ms += 16) {
        clip.follow(Duration(milliseconds: ms), tick);
      }
      expect(lipSync.viseme, TutorViseme.open);
      expect(lipSync.level, greaterThan(0.5)); // the tone is loud
      clip.follow(const Duration(milliseconds: 210), tick); // shows 300 ms
      expect(lipSync.viseme, TutorViseme.bmp);
    });

    test('runs ahead of the sound by the lead the face asks for', () {
      final lipSync = TutorLipSync()..lead = const Duration(milliseconds: 40);
      final clip = VoiceClip('x.m4a', lipSync, track: track)
        ..frames = VoiceClip.analyse(_wav([..._silence(100), ..._tone(400)]));
      const tick = Duration(milliseconds: 16);
      clip.follow(const Duration(milliseconds: 50), tick); // shows 90 ms
      expect(lipSync.viseme, TutorViseme.rest);
      clip.follow(const Duration(milliseconds: 60), tick); // shows 100 ms
      expect(lipSync.viseme, TutorViseme.open);
      clip.follow(const Duration(milliseconds: 260), tick); // shows 300 ms
      expect(lipSync.viseme, TutorViseme.bmp);
    });

    test('follows what is heard, not what the player reports', () {
      const ms = Duration(milliseconds: 1);
      // Told to play, the player reports 0 for a while: the first sound is
      // counted down to from the start delay...
      expect(VoiceClip.heardAt(Duration.zero, Duration.zero), ms * -100);
      expect(VoiceClip.heardAt(Duration.zero, ms * 40), ms * -60);
      // ...and waited for just before it when the player takes longer.
      expect(VoiceClip.heardAt(Duration.zero, ms * 65), ms * -35);
      expect(VoiceClip.heardAt(Duration.zero, ms * 400), ms * -35);
      // Once it moves, the sound is the output lag behind it, all the way.
      expect(VoiceClip.heardAt(ms * 10, ms * 75), ms * -25);
      expect(VoiceClip.heardAt(ms * 35, ms * 100), Duration.zero);
      expect(VoiceClip.heardAt(ms * 2000, ms * 2065), ms * 1965);
      // The hand-over is seamless at the measured start: 65 ms in, 0 or 1 ms
      // reported are the same moment.
      expect(
        (VoiceClip.heardAt(ms, ms * 66) -
                VoiceClip.heardAt(Duration.zero, ms * 65))
            .inMilliseconds
            .abs(),
        lessThanOrEqualTo(1),
      );
    });

    test('before the first sample is heard the mouth rests', () {
      final lipSync = TutorLipSync();
      final frames = VoiceClip.analyse(_wav([..._silence(60), ..._tone(400)]));
      final clip = VoiceClip('x.m4a', lipSync, track: track)..frames = frames;
      var cued = false;
      clip.cues = [ClipCue(Duration.zero, () => cued = true)];
      const tick = Duration(milliseconds: 16);
      // 100 ms before the sound: even a lead ahead is before the clip.
      clip.follow(const Duration(milliseconds: -100), tick);
      expect(lipSync.viseme, TutorViseme.rest);
      expect(lipSync.opening, 0);
      expect(cued, isFalse, reason: 'a cue at 0 waits for the first sample');
      clip.follow(Duration.zero, tick);
      expect(cued, isTrue);
    });

    test('holds an m, b, p until 45 ms before the sound after it', () {
      // open from 100 ms, lips together from 300, wide from 360.
      const held = VisemeTrack([
        (100, TutorViseme.open),
        (300, TutorViseme.bmp),
        (360, TutorViseme.wide),
      ]);
      final lipSync = TutorLipSync(); // the face's own lead, 90 ms
      final frames = VoiceClip.analyse(_wav([..._silence(100), ..._tone(500)]));
      final clip = VoiceClip('x.m4a', lipSync, track: held)..frames = frames;
      const tick = Duration(milliseconds: 16);
      clip.follow(const Duration(milliseconds: 200), tick); // 290: still open
      expect(lipSync.viseme, TutorViseme.open);
      clip.follow(
        const Duration(milliseconds: 215),
        tick,
      ); // 305: his lips close
      expect(lipSync.viseme, TutorViseme.bmp);
      // A lead before the wide (270) they would part; they are held.
      clip.follow(const Duration(milliseconds: 280), tick);
      expect(lipSync.viseme, TutorViseme.bmp);
      clip.follow(
        const Duration(milliseconds: 310),
        tick,
      ); // 355 is still the m
      expect(lipSync.viseme, TutorViseme.bmp);
      clip.follow(const Duration(milliseconds: 316), tick); // 361: they part
      expect(lipSync.viseme, TutorViseme.wide);
      // The lips already aim for the shape that follows.
      clip.follow(const Duration(milliseconds: 280), tick);
      expect(lipSync.aheadLips, TutorViseme.wide);
    });

    test('says which shape comes next, 50 ms on; guessing, it can\'t', () {
      final lipSync = TutorLipSync()..lead = const Duration(milliseconds: 40);
      final frames = VoiceClip.analyse(_wav([..._silence(100), ..._tone(400)]));
      final clip = VoiceClip('x.m4a', lipSync, track: track)..frames = frames;
      const tick = Duration(milliseconds: 16);
      clip.follow(const Duration(milliseconds: 10), tick); // 50 ms, then 100
      expect(lipSync.viseme, TutorViseme.rest);
      expect(lipSync.ahead, TutorViseme.open);
      clip.follow(const Duration(milliseconds: 220), tick); // 260 ms, then 310
      expect(lipSync.viseme, TutorViseme.open);
      expect(lipSync.ahead, TutorViseme.bmp);
      lipSync.stop();
      expect(lipSync.ahead, isNull);

      VoiceClip('x.m4a', lipSync)
        ..frames = frames
        ..follow(const Duration(milliseconds: 220), tick);
      expect(lipSync.viseme, isNot(TutorViseme.rest));
      expect(lipSync.ahead, isNull);
    });

    test('without one, the shapes are guessed from the sound', () {
      final lipSync = TutorLipSync();
      final clip = VoiceClip('x.m4a', lipSync)
        ..frames = VoiceClip.analyse(_wav([..._silence(100), ..._tone(400)]));
      for (var ms = 0; ms < 300; ms += 16) {
        clip.follow(
          Duration(milliseconds: ms),
          const Duration(milliseconds: 16),
        );
      }
      expect(lipSync.viseme, isNot(TutorViseme.rest));
    });
  });

  test('a spliced take\'s keys move to where it starts', () {
    const greeting = VisemeTrack([
      (80, TutorViseme.open),
      (400, TutorViseme.closed),
    ]);
    const take = VisemeTrack([
      (50, TutorViseme.bmp),
      (300, TutorViseme.closed),
    ]);
    final clip = greeting.then(take, at: 1000);
    expect(clip.keys, [
      (80, TutorViseme.open),
      (400, TutorViseme.closed),
      (1050, TutorViseme.bmp),
      (1300, TutorViseme.closed),
    ]);
    // The greeting's last shape holds through the pause.
    expect(clip.at(const Duration(milliseconds: 1049)), TutorViseme.closed);
  });

  group('cues', () {
    test('run in time order as playback reaches them, each once', () {
      final ran = <String>[];
      final sheet = CueSheet([
        ClipCue(const Duration(milliseconds: 900), () => ran.add('row')),
        ClipCue(const Duration(milliseconds: 300), () => ran.add('words')),
        ClipCue(const Duration(milliseconds: 600), () => ran.add('G')),
      ]);
      sheet.reach(const Duration(milliseconds: 299));
      expect(ran, isEmpty);
      sheet.reach(const Duration(milliseconds: 650));
      expect(ran, ['words', 'G']);
      sheet.reach(const Duration(milliseconds: 650));
      expect(ran, ['words', 'G']);
      // At the end (or if it can't play), the rest run.
      sheet.reach(null);
      expect(ran, ['words', 'G', 'row']);
    });

    test('cancelled, the ones left never run', () {
      final ran = <String>[];
      CueSheet([
          ClipCue(const Duration(milliseconds: 100), () => ran.add('a')),
          ClipCue(const Duration(milliseconds: 500), () => ran.add('b')),
        ])
        ..reach(const Duration(milliseconds: 200))
        ..cancel()
        ..reach(null);
      expect(ran, ['a']);
    });

    test('follow the player\'s position, not the mouth\'s lead', () {
      final ran = <int>[];
      final clip = VoiceClip('x.m4a', TutorLipSync())
        ..frames = VoiceClip.analyse(_wav([..._silence(100), ..._tone(400)]))
        ..cues = [
          ClipCue(const Duration(milliseconds: 200), () => ran.add(200)),
          ClipCue(const Duration(milliseconds: 260), () => ran.add(260)),
        ];
      const tick = Duration(milliseconds: 16);
      clip.follow(const Duration(milliseconds: 190), tick);
      expect(ran, isEmpty); // the mouth shows 230 ms; the cue waits for 200
      clip.follow(const Duration(milliseconds: 206), tick);
      expect(ran, [200]);
      clip.follow(const Duration(milliseconds: 300), tick);
      expect(ran, [200, 260]);
    });
  });

  test('his lines play as his live voice does: on silent too, at the media '
      'volume, mixed with other sound, never taking audio focus', () {
    final context = VoiceClip.audioContext;
    expect(context.iOS.category, AVAudioSessionCategory.playback);
    expect(context.iOS.options, {AVAudioSessionOptions.mixWithOthers});
    expect(context.android.usageType, AndroidUsageType.media);
    expect(context.android.contentType, AndroidContentType.speech);
    expect(context.android.audioFocus, AndroidAudioFocus.none);
  });
}
