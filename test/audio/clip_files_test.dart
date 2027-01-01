// The clips the app ships, against their WAV masters (2026-12-16): for every
// master in audio_masters/ an AAC clip (.m4a) and its frames (.frames) at the
// same path under assets/audio/, as tools/audio/build_clips.py makes them,
// and nothing else: no WAV left in assets/.
//
// What a test can't hear is checked on the phones by playing the clips
// (~/tools/audio_compress_session, report/RESULTS.md): each decodes to its
// master, from its first sample, within 10 ms on the iOS simulator and an
// Android emulator. `python3 tools/audio/build_clips.py --check` says
// whether each clip is still the one its master makes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment_sound.dart';
import 'package:german_tutor_mobile/live/clip_frames.dart';
import 'package:german_tutor_mobile/live/voice_analyzer.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/audio_lip_sync.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

import '../course/fake_sound.dart' show recordedClipTexts;
import '../elsewhere.dart';
import 'masters.dart';
import 'mp4.dart';

/// Apple's AAC encoder's start-up samples, which the edit list skips.
const _priming = 2112;

/// The tutors who have recorded the units' words and lines (the course,
/// 2026-12-17: Emma first; Nico's come later).
const _unitVoices = ['emma'];

/// Every clip the app plays: both tutors' lines, the lip-sync demo's, and
/// the recorded units' words and lines (`UnitSound`, since 2026-12-17).
final _played = <String>{
  for (final tutor in Tutors.all) ...[
    for (final g in tutor.lines.greetings.all) ...[g.clip, g.aloneClip],
    tutor.lines.invitation.clip,
    tutor.lines.welcome.clip,
    for (final l in tutor.lines.onboarding.all) l.clip,
    for (final l in tutor.lines.mic.all) l.clip,
    for (final l in tutor.lines.placement.all) l.clip,
    for (final l in tutor.lines.minutes.all) l.clip,
  ],
  ...AudioLipSyncPlayer.defaultClips,
  for (final tutor in _unitVoices)
    for (final key in recordedClipTexts().keys) 'audio/units/$tutor/$key.m4a',
  for (final clip in _ofAppointments.values) clip.asset,
};

/// What "Termin üben" says, as its index lists it. Which sentences those are, the
/// backend knows: a recording is called after its sentence
/// (german-tutor-backend/app/appointments/sound.py).
final _ofAppointments = AppointmentClips.parse(
  jsonDecode(File(AppointmentClips.index).readAsStringSync()),
);

/// A unit's word (`audio/units/<tutor>/<topic>/w_*.m4a`) and what "Termin üben"
/// says: only heard, never spoken by a face, so they ship without frames
/// (2026-12-17).
bool _onlyHeard(String clip) =>
    clip.startsWith('audio/appointments/') ||
    clip.startsWith('audio/units/') && clip.split('/').last.startsWith('w_');

List<String> _files(String dir, bool Function(String) keep) => [
  for (final f in Directory(dir).listSync(recursive: true))
    if (f is File && keep(f.path)) f.path,
]..sort();

/// The rate and length in samples of a mono PCM16 WAV master.
(int, int) _shape(String clip) {
  final (rate, pcm) = pcm16MonoFromWav(masterBytes(clip));
  return (rate, pcm.lengthInBytes ~/ 2);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // (Not the retired ones: lines the app no longer says, kept unshipped.)
  final masters = _files(
    mastersDir,
    (p) => p.endsWith('.wav') && !isRetired(p),
  );
  final clips = [for (final m in masters) clipOf(m)];

  test('every clip the app plays has its master, and every master is '
      'played', () {
    expect(masters, isNotEmpty);
    expect(clips.toSet(), _played);
    expect(_played, everyElement(endsWith('.m4a')));
  });

  test('the warm-up\'s lines are retired: their masters are kept, and '
      'nothing of them ships', () {
    // The warm-up before a call went on 2026-12-17; its three lines per
    // tutor stay as masters, where build_clips.py builds nothing.
    final retired = _files(retiredMastersDir, (p) => p.endsWith('.wav'));
    expect(retired, [
      for (final tutor in ['emma/', ''])
        for (final line in ['go_a', 'go_b', 'opening'])
          '$retiredMastersDir/${tutor}warmup/$line.wav',
    ]);
    expect(Directory('assets/audio/warmup').existsSync(), isFalse);
    expect(Directory('assets/audio/emma/warmup').existsSync(), isFalse);
    expect(Directory('assets/audio/_retired').existsSync(), isFalse);
    final builder = File('tools/audio/build_clips.py').readAsStringSync();
    expect(builder, contains('RETIRED = "_retired"'));
    expect(builder, contains('if not retired(m)'));
  });

  test('no WAV is left in assets/', () {
    expect(_files('assets', (p) => p.toLowerCase().endsWith('.wav')), isEmpty);
  });

  test('every master has its clip and its frames, and assets/audio/ holds '
      'nothing else', () {
    // (Since 2026-12-17 a unit's word has no frames, and each tutor who
    // recorded the units has their index.json.)
    expect(
      _files('assets/audio', (_) => true),
      [
        ...{
          for (final clip in clips) ...[
            'assets/$clip',
            if (!_onlyHeard(clip)) 'assets/${FramesFile.pathOf(clip)}',
          ],
          for (final tutor in _unitVoices)
            'assets/audio/units/$tutor/index.json',
          AppointmentClips.index,
        },
      ]..sort(),
    );
  });

  group('what "Termin üben" says', () {
    test('has a folder of its own, which the app bundles', () async {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('\n    - assets/audio/appointments/\n'));
      // (From the bundle, as the app reads it.)
      final clips = await AppointmentClips.load();
      expect(clips.count, _ofAppointments.length);
    });

    test(
      'is as long as its masters, and no sentence is cut short or drags',
      () {
        for (final MapEntry(:key, :value) in _ofAppointments.entries) {
          final (rate, samples) = _shape(value.asset);
          final ms = value.length.inMilliseconds;
          expect(ms, (samples * 1000 / rate).round(), reason: key);
          expect(ms, inInclusiveRange(600, 7000), reason: key);
          expect(key, matches(RegExp(r'^[a-z0-9]+(_[a-z0-9]+)*_[0-9a-f]{8}$')));
        }
      },
    );

    test('makes the app no more than 6 MB larger', () {
      final size = Directory('assets/audio/appointments')
          .listSync(recursive: true)
          .whereType<File>()
          .fold<int>(0, (n, f) => n + f.lengthSync());
      expect(size, lessThan(6 * 1000 * 1000));
    });
  });

  test('the app bundles the clips, not the masters', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      RegExp(r'^\s*- audio_masters', multiLine: true).hasMatch(pubspec),
      isFalse,
    );
    expect(
      RegExp(r'^\s*- assets/audio/$', multiLine: true).hasMatch(pubspec),
      isTrue,
    );
  });

  group('each clip', () {
    for (final clip in clips) {
      if (!_onlyHeard(clip)) {
        test('$clip: its frames are its master\'s, frame for frame', () {
          final file = FramesFile.decode(
            File('assets/${FramesFile.pathOf(clip)}').readAsBytesSync(),
          );
          final (rate, samples) = _shape(clip);
          expect(file.sampleRate, rate);
          expect(file.sampleCount, samples);
          if (!clip.contains('/', 'audio/'.length)) {
            // One of the lip-sync demo's words.
            expect(file.voice, isNull);
            expect(
              file.envelope,
              sameNumbers(LoudnessEnvelope.fromWav(masterBytes(clip)).values),
            );
            return;
          }
          expect(file.envelope, isNull);
          final shipped = file.voice!;
          final analysed = VoiceClip.analyse(masterBytes(clip));
          expect(shipped, hasLength(analysed.length));
          expect(shipped, hasLength(samples ~/ (rate ~/ 100)));
          for (var i = 0; i < analysed.length; i++) {
            final a = analysed[i], s = shipped[i];
            // Bit for bit (on the Mac, where they are made): == on doubles,
            // the same pitch or none.
            expect(
              [s.rms, s.level, ...s.bands, s.zcr, s.pitchHz],
              sameNumbers([a.rms, a.level, ...a.bands, a.zcr, a.pitchHz]),
              reason: 'frame $i',
            );
          }
        });
      }
      test('$clip: AAC, mono, from the master\'s first sample to its '
          'last', () {
        final m4a = M4aTiming.read(File('assets/$clip').readAsBytesSync());
        final (rate, samples) = _shape(clip);
        expect(m4a.brand, 'M4A ');
        expect(m4a.codec, 'mp4a');
        expect(m4a.channels, 1);
        expect(m4a.mediaScale, rate);
        expect(m4a.movieScale, rate);
        // Play from past the encoder's priming and the silence before the
        // master, for exactly the master's length: a player's 0 is the
        // master's first sample, and the clip is as long as the master to
        // the sample.
        final silence = -(_priming + samples) % 1024;
        expect(m4a.edits, [(samples, _priming + silence)]);
        expect(m4a.movieLength, samples);
        expect(m4a.trackLength, samples);
        // Whole AAC frames (each decodes to 1024 samples) that end where the
        // master ends: nothing after it for a player to cut. Android's
        // MediaPlayer holds what it cuts back and stamps what it plays late
        // by as much (build_clips.py).
        expect(m4a.packets, hasLength(1));
        expect(m4a.packets.single.$2, 1024);
        expect(m4a.mediaLength, m4a.packets.single.$1 * 1024);
        expect(m4a.mediaLength, _priming + silence + samples);
      });
    }
  });

  test('the app\'s bundle holds every clip and its frames', () async {
    for (final clip in clips) {
      expect((await rootBundle.load('assets/$clip')).lengthInBytes, isPositive);
      if (_onlyHeard(clip)) continue;
      final frames = FramesFile.decode(
        (await rootBundle.load('assets/${FramesFile.pathOf(clip)}')).buffer
            .asUint8List(),
      );
      expect(frames.sampleCount, _shape(clip).$2, reason: clip);
    }
  });

  test(
    'the lip-sync demo reads each word\'s envelope from its frames',
    () async {
      for (final clip in AudioLipSyncPlayer.defaultClips) {
        final env = await AudioLipSyncPlayer.loadEnvelope(clip);
        expect(
          env.values,
          sameNumbers(LoudnessEnvelope.fromWav(masterBytes(clip)).values),
        );
      }
    },
  );

  group('VoiceClip.load', () {
    late _FakePlayers players;
    setUp(() => players = _FakePlayers()..install());
    tearDown(() => players.uninstall());

    test('plays the m4a and follows the frames shipped with it', () async {
      const clip = 'audio/emma/placement/r_genau.m4a';
      final lipSync = TutorLipSync();
      final voice = VoiceClip(clip, lipSync);
      expect(await voice.load(), isTrue);
      expect(players.sources, hasLength(1));
      expect(players.sources.single, endsWith('/$clip'));
      // What it follows: its master's frames, as the shipped file has them.
      // Without a track the shapes are guessed from them too, so the
      // whole frame counts, not only its level.
      final analysed = VoiceClip.analyse(masterBytes(clip));
      final probeLips = TutorLipSync();
      final probe = VoiceClip(clip, probeLips)..frames = analysed;
      var moved = false;
      for (var ms = 0; ms < analysed.length * 10; ms += 10) {
        voice.follow(Duration(milliseconds: ms), VoiceAnalyzer.frame);
        probe.follow(Duration(milliseconds: ms), VoiceAnalyzer.frame);
        expect(lipSync.viseme, probeLips.viseme, reason: 'at $ms ms');
        expect(lipSync.level, probeLips.level, reason: 'at $ms ms');
        moved |= lipSync.level > 0;
      }
      expect(moved, isTrue);
      await voice.dispose();
      await probe.dispose();
    });

    // VoiceClip.restartsAfresh: Android's MediaPlayer, sought back to 0 in
    // an AAC clip, played it again without its first 85 ms.
    test('a clip stopped while it gets ready again stays stopped', () async {
      VoiceClip.debugRestartsAfresh = true;
      addTearDown(() => VoiceClip.debugRestartsAfresh = null);
      final voice = VoiceClip('audio/placement/r_genau.m4a', TutorLipSync());
      expect(await voice.load(), isTrue);
      await voice.play();
      await voice.stop();
      players.calls.clear();
      final replay = voice.play();
      await voice.stop();
      await replay;
      expect(players.calls, contains('setSourceUrl'));
      expect(players.calls.last, isNot('resume'));
      expect(players.calls.where((c) => c == 'resume'), isEmpty);
      await voice.dispose();
    });

    for (final afresh in [true, false]) {
      test(
        'plays a clip again ${afresh ? 'afresh (Android)' : 'from 0 (iOS)'}',
        () async {
          VoiceClip.debugRestartsAfresh = afresh;
          addTearDown(() => VoiceClip.debugRestartsAfresh = null);
          const clip = 'audio/placement/r_genau.m4a';
          final voice = VoiceClip(clip, TutorLipSync());
          expect(await voice.load(), isTrue);
          await voice.play();
          await voice.stop();
          players.calls.clear();
          await voice.play();
          await voice.stop();
          if (afresh) {
            expect(
              players.calls,
              containsAllInOrder(['release', 'setSourceUrl', 'resume']),
            );
            expect(players.calls, isNot(contains('seek')));
            expect(players.sources, hasLength(2));
            expect(players.sources.last, endsWith('/$clip'));
          } else {
            expect(players.calls, containsAllInOrder(['seek', 'resume']));
            expect(players.calls, isNot(contains('release')));
            expect(players.sources, hasLength(1));
          }
          await voice.dispose();
        },
      );
    }
  });
}

/// audioplayers' platform side, faked: records the file each player is
/// given and says it's prepared; the asset cache writes to a temp folder.
class _FakePlayers {
  final sources = <String>[];

  /// Every call the players made, by method name.
  final calls = <String>[];
  late final Directory _tmp;
  late final AudioCache _cache;

  static const _channel = MethodChannel('xyz.luan/audioplayers');
  static const _global = MethodChannel('xyz.luan/audioplayers.global');
  static const _globalEvents = EventChannel(
    'xyz.luan/audioplayers.global/events',
  );

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final _sinks = <String, MockStreamHandlerEventSink>{};

  void install() {
    _tmp = Directory.systemTemp.createTempSync('clip_files_test');
    _cache = AudioCache.instance;
    AudioCache.instance = _TempCache(_tmp.path);
    _messenger.setMockMethodCallHandler(_global, (_) async => null);
    _messenger.setMockStreamHandler(
      _globalEvents,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    _messenger.setMockMethodCallHandler(_channel, (call) async {
      final args = (call.arguments as Map).cast<String, Object?>();
      final id = args['playerId'] as String;
      calls.add(call.method);
      switch (call.method) {
        case 'create':
          _messenger.setMockStreamHandler(
            EventChannel('xyz.luan/audioplayers/events/$id'),
            MockStreamHandler.inline(onListen: (_, sink) => _sinks[id] = sink),
          );
        case 'setSourceUrl':
          sources.add(args['url'] as String);
          scheduleMicrotask(
            () => _sinks[id]?.success({
              'event': 'audio.onPrepared',
              'value': true,
            }),
          );
        case 'seek':
          scheduleMicrotask(
            () => _sinks[id]?.success({'event': 'audio.onSeekComplete'}),
          );
        case 'getCurrentPosition' || 'getDuration':
          return 0;
      }
      return null;
    });
  }

  void uninstall() {
    _messenger.setMockMethodCallHandler(_channel, null);
    _messenger.setMockMethodCallHandler(_global, null);
    _messenger.setMockStreamHandler(_globalEvents, null);
    AudioCache.instance = _cache;
    _tmp.deleteSync(recursive: true);
  }
}

class _TempCache extends AudioCache {
  _TempCache(this.dir);

  final String dir;

  @override
  Future<String> getTempDir() async => dir;
}
