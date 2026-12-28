// "Noch einmal sagen": the learner's corrected sentences right after a call.
// The backend's clips unpacked, the round got ready while the card shows, and
// the page end to end with stand-ins: the tutor's sentence, the learner's
// take, both heard, "Passt", and nothing recorded kept.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/course/say_again.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/probe_screen.dart';
import 'package:german_tutor_mobile/screens/say_again_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_sound.dart';

/// The same clip as the backend's test packs (tests/test_say_again.py).
final _packed = Uint8List.fromList([0x70, 0xf7, 0xf7, 0xf7, 0x02]);
const _unpacked = [0, 11, 41, -22, 114, -179, 452, -905, 65];

Map<String, Object?> _json(
  int ord,
  String sentence, {
  String voice = 'none',
  Object? clip,
}) => {
  'ord': ord,
  'said': 'Heute ich gehe',
  'sentence': sentence,
  'voice': voice,
  'clip': clip,
};

final _clip = {
  'codec': 'ima-adpcm',
  'rate': 24000,
  'samples': 9,
  'data': base64Encode(_packed),
};

/// The backend, answer by answer; the last one stays.
class _Source implements SayAgainSource {
  _Source(this.answers);

  /// Lists of sentences, or an error to throw.
  final List<Object> answers;
  final asked = <String>[];

  Future<List<SentenceToSay>> _next() async {
    final next = answers.length > 1 ? answers.removeAt(0) : answers.single;
    if (next is List<SentenceToSay>) return next;
    throw next;
  }

  @override
  Future<List<SentenceToSay>> ask(String talk) {
    asked.add('ask $talk');
    return _next();
  }

  @override
  Future<List<SentenceToSay>> read(String talk) {
    asked.add('read $talk');
    return _next();
  }

  @override
  Future<void> practised(String talk, int ord) async {
    asked.add('practised $talk $ord');
    if (answers.single case final ApiException e) throw e;
  }
}

/// What was heard, in order: the tutor's clips and the takes.
final _heard = <String>[];

class _SilentClip extends VoiceClip {
  _SilentClip(this.name, super.asset, super.lipSync, {this.loads = true});

  final String name;
  final bool loads;
  final _timers = <Timer>[];

  @override
  Future<bool> load() async => loads;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    _heard.add(name);
    for (final cue in cues) {
      _timers.add(Timer(cue.at, cue.run));
    }
  }

  @override
  Future<void> stop() async {
    for (final t in _timers) {
      t.cancel();
    }
  }

  @override
  Future<void> dispose() => stop();
}

class _Takes implements TakeRecorder {
  StreamController<MicChunk>? mic;
  final asked = <String>[];
  bool fails = false;

  @override
  Future<Stream<MicChunk>> start() async {
    asked.add('start');
    if (fails) throw StateError('no mic');
    return (mic = StreamController<MicChunk>()).stream;
  }

  @override
  Future<Take?> stop() async {
    asked.add('stop');
    unawaited(mic?.close());
    return (play: 'take');
  }

  @override
  Future<void> discard() async => asked.add('discard');

  void speak({int loudMs = 800, int quietMs = 1300}) {
    for (var t = 0; t < loudMs + quietMs; t += 100) {
      mic!.add((
        rms: t < loudMs ? 0.2 : 0.005,
        length: const Duration(milliseconds: 100),
      ));
    }
  }
}

class _Player implements TakePlayer {
  @override
  Future<void> play(String path) async {
    _heard.add(path);
    await Future<void>.delayed(const Duration(milliseconds: 900));
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

/// A second of the tutor's voice.
final _sound = SentenceSound(
  rate: 24000,
  pcm: Uint8List(48000),
  frames: const [],
);

void main() {
  group('a clip', () {
    test('unpacks as the backend packed it', () {
      final pcm = ByteData.sublistView(PackedClip.maybe(_clip)!.unpack());
      expect([
        for (var i = 0; i < 9; i++) pcm.getInt16(i * 2, Endian.little),
      ], _unpacked);
    });

    test('one the app can\'t read is none', () {
      for (final bad in [
        null,
        'x',
        {..._clip, 'codec': 'aac'},
        {..._clip, 'data': '%%'},
        {..._clip, 'samples': 11}, // more than there is
        {..._clip, 'samples': 0},
        {..._clip, 'rate': 0},
      ]) {
        expect(PackedClip.maybe(bad), isNull, reason: '$bad');
      }
    });

    test('its length and its mouth come from its sound', () {
      final sound = SentenceSound.of(
        PackedClip(rate: 24000, samples: 48000, data: Uint8List(24000)),
      );
      expect(sound.length, const Duration(seconds: 2));
      expect(sound.frames, isNotEmpty);
    });
  });

  group('the backend\'s routes', () {
    test('ask, read, practised', () async {
      final calls = <String>[];
      final api = SayAgainApi(
        ApiClient(
          baseUrl: 'http://localhost:8000',
          accessToken: () async => 'token',
          client: MockClient((request) async {
            calls.add('${request.method} ${request.url.path}');
            if (request.url.path.endsWith('/practised')) {
              return http.Response('', 204);
            }
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'sentences': [
                    _json(0, 'Heute gehe ich.', voice: 'ready', clip: _clip),
                    _json(1, 'Ich möchte Käse.', voice: 'coming'),
                    {'ord': 2}, // (nothing to say)
                  ],
                }),
              ),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      );
      final sentences = await api.ask('t 1');
      expect(sentences.map((s) => s.sentence), [
        'Heute gehe ich.',
        'Ich möchte Käse.',
      ]);
      expect(sentences.first.clip, isNotNull);
      expect(sentences.last.voice, SentenceVoice.coming);
      await api.read('t1');
      await api.practised('t1', 1);
      expect(calls, [
        'POST /v1/notebook/conversations/t%201/say-again',
        'GET /v1/notebook/conversations/t1/say-again',
        'POST /v1/notebook/conversations/t1/say-again/1/practised',
      ]);
    });
  });

  group('the round', () {
    SentenceToSay sentence(
      int ord, {
      SentenceVoice voice = SentenceVoice.none,
      bool clip = false,
    }) => SentenceToSay(
      ord: ord,
      sentence: 'Satz $ord.',
      voice: voice,
      clip: clip ? PackedClip.maybe(_clip) : null,
    );
    final coming = [sentence(0, voice: SentenceVoice.coming)];
    final ready = [sentence(0, voice: SentenceVoice.ready, clip: true)];

    Future<SayAgainRound?> round(_Source source, {bool Function()? wanted}) =>
        SayAgainDesk(
          source,
          waits: const [0, 0, 0],
        ).roundOf('t1', wanted: wanted ?? () => true);

    test('waits for the tutor\'s voice', () async {
      final source = _Source([
        coming,
        const ApiException(ApiFailure.offline), // (a look that fails)
        ready,
      ]);
      final got = (await round(source))!;
      expect(source.asked, ['ask t1', 'read t1', 'read t1']);
      expect(got.sentences.single.sentence, 'Satz 0.');
    });

    test('a sentence without a clip is left out, as is one whose clip can\'t '
        'be read', () async {
      final broken = SentenceToSay(
        ord: 2,
        sentence: 'Satz 2.',
        voice: SentenceVoice.ready,
        // (Ten samples are five bytes.)
        clip: PackedClip(rate: 24000, samples: 10, data: Uint8List(2)),
      );
      final got = (await round(
        _Source([
          [sentence(1), broken, ...ready],
        ]),
      ))!;
      expect([for (final s in got.sentences) s.ord], [0]);
    });

    test('the tutor\'s voice for none of them: there is no round', () async {
      expect(await round(_Source([coming])), isNull);
      expect(
        await round(
          _Source([
            [sentence(0), sentence(1)],
          ]),
        ),
        isNull,
      );
    });

    test('nothing to say again, or a backend that doesn\'t know it', () async {
      expect(await round(_Source([<SentenceToSay>[]])), isNull);
      const unknown = ApiException(ApiFailure.notFound, '', 404);
      expect(await round(_Source([unknown])), isNull);
    });

    test('not wanted any more: it stops looking', () async {
      final source = _Source([coming]);
      expect(await round(source, wanted: () => false), isNull);
      expect(source.asked, ['ask t1']);
    });

    test('a "practised" that fails is let go', () async {
      final source = _Source([const ApiException(ApiFailure.offline)]);
      await SayAgainDesk(source).practised('t1', 2);
      expect(source.asked, ['practised t1 2']);
    });
  });

  group('the page', () {
    late _Takes takes;
    late List<int> practised;
    late int left;
    late FakeUnitSound phone;
    tearDown(() => expect(phone.played, isEmpty));
    final orb = find.byType(TutorOrb);
    final fits = find.text(ProbeScreen.fits);
    final take = find.byKey(const ValueKey('say-again-take'));
    final model = find.byKey(const ValueKey('say-again-model'));

    const first = 'Heute gehe ich ins Kino.';
    const second = 'Ich bin mit meiner Freundin gegangen.';

    Future<void> wait(WidgetTester tester, int ms) async {
      for (var t = 0; t < ms; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    /// The page with two sentences; the clips of [broken] ("say_again_0") can't
    /// be played. (The phone has a German voice of its own: it says nothing.)
    Future<void> open(
      WidgetTester tester, {
      bool help = true,
      double textScale = 1,
      Size size = const Size(402, 874),
      Set<String> broken = const {},
    }) async {
      phone = useSound(sound: FakeUnitSound(canSay: true));
      _heard.clear();
      takes = _Takes();
      practised = [];
      left = 0;
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final presence = TutorPresence(tutor: Tutors.emma);
      addTearDown(presence.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SayAgainScreen(
            presence: presence,
            help: help,
            round: SayAgainRound(
              talk: 't1',
              sentences: [
                RoundSentence(ord: 0, sentence: first, sound: _sound),
                RoundSentence(ord: 2, sentence: second, sound: _sound),
              ],
            ),
            recorder: () => takes,
            player: _Player.new,
            voice: (name, sound, lipSync) =>
                _SilentClip(name, name, lipSync, loads: !broken.contains(name)),
            onPractised: practised.add,
            onDone: () => left++,
          ),
        ),
      );
    }

    Future<void> say(WidgetTester tester) async {
      await tester.tap(orb);
      await wait(tester, 100);
      takes.speak();
      await wait(tester, 100);
    }

    testWidgets('the tutor first, then the learner, then both; to the end', (
      tester,
    ) async {
      await open(tester);
      await wait(tester, 800);
      expect(find.text('Noch einmal sagen · 1 von 2'), findsOneWidget);
      expect(find.text(first), findsOneWidget);
      expect(_heard, ['say_again_0']);
      expect(find.text(SayAgainScreen.listen), findsOneWidget);
      // Not their turn yet: the orb does nothing.
      await tester.tap(orb, warnIfMissed: false);
      await wait(tester, 100);
      expect(takes.asked, isEmpty);

      await wait(tester, 1000);
      expect(find.text(ProbeScreen.tapToSpeak), findsOneWidget);
      expect(fits, findsNothing);
      final place = tester.getTopLeft(find.text(first));
      await say(tester);
      expect(practised, [0]);
      expect(take.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text(first)), place);
      await wait(tester, 3000);
      expect(_heard, ['say_again_0', 'take', 'say_again_0']);

      // Each once more, by a tap.
      await tester.tap(take);
      await wait(tester, 1000);
      await tester.tap(model);
      await wait(tester, 1200);
      expect(_heard.skip(3), ['take', 'say_again_0']);

      await tester.tap(fits);
      await wait(tester, 1800);
      expect(find.text('Noch einmal sagen · 2 von 2'), findsOneWidget);
      expect(find.text(second), findsOneWidget);
      expect(_heard.last, 'say_again_1');
      expect(practised, [0]); // once
      await say(tester);
      expect(practised, [0, 2]);
      await tester.tap(fits);
      await wait(tester, 500);
      expect(find.text(ProbeScreen.done), findsOneWidget);
      await tester.tap(find.text(ProbeScreen.finish));
      await wait(tester, 600);
      expect(left, 1);
      expect(takes.asked.last, 'discard');
    });

    testWidgets('"Passt" while both are heard: what plays stops', (
      tester,
    ) async {
      await open(tester);
      await wait(tester, 1900);
      await say(tester);
      await wait(tester, 400);
      expect(_heard.last, 'take');
      await tester.tap(fits);
      await wait(tester, 1500);
      // Not the first sentence's voice after it: the next one's.
      expect(_heard, ['say_again_0', 'take', 'say_again_1']);
      expect(find.text(second), findsOneWidget);
    });

    testWidgets('nothing heard: said so, not counted, and it waits', (
      tester,
    ) async {
      await open(tester);
      await wait(tester, 1900);
      await tester.tap(orb);
      await wait(tester, 100);
      takes.speak(loudMs: 0, quietMs: 8100);
      await wait(tester, 200);
      expect(find.text(ProbeScreen.nothingHeard), findsOneWidget);
      expect(fits, findsNothing);
      expect(practised, isEmpty);
    });

    testWidgets('no mic: hear it, say it along, "Passt" leads on', (
      tester,
    ) async {
      await open(tester);
      takes.fails = true;
      await wait(tester, 1900);
      await tester.tap(orb);
      await wait(tester, 200);
      expect(find.text(ProbeScreen.micOff), findsOneWidget);
      expect(take, findsNothing);
      expect(model.hitTestable(), findsOneWidget);
      expect(practised, isEmpty);
      await tester.tap(fits);
      await wait(tester, 1500);
      expect(practised, [0]);
      expect(find.text(second), findsOneWidget);
    });

    testWidgets('a clip that won\'t load: its sentence is left out', (
      tester,
    ) async {
      await open(tester, broken: {'say_again_0'});
      await wait(tester, 1900);
      expect(find.text(first), findsNothing);
      expect(find.text(second), findsOneWidget);
      // One sentence: nothing to count.
      expect(find.text(SayAgainScreen.title), findsOneWidget);
      expect(_heard, ['say_again_1']);
      await say(tester);
      expect(practised, [2]);
      await tester.tap(fits);
      await wait(tester, 500);
      expect(find.text(ProbeScreen.done), findsOneWidget);
    });

    testWidgets(
      'none of them loads: back to the tutor, and nothing was shown',
      (tester) async {
        await open(tester, broken: {'say_again_0', 'say_again_1'});
        for (var t = 0; t < 1500; t += 50) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text(first), findsNothing);
          expect(find.text(second), findsNothing);
          expect(orb, findsNothing);
        }
        expect(left, 1);
        expect(_heard, isEmpty);
        expect(practised, isEmpty);
        expect(takes.asked, ['discard']);
      },
    );

    testWidgets('left while recording: the take is gone', (tester) async {
      await open(tester);
      await wait(tester, 1900);
      await tester.tap(orb);
      await wait(tester, 100);
      await tester.tap(find.byTooltip('Schließen'));
      await wait(tester, 600);
      expect(left, 1);
      expect(takes.asked.last, 'discard');
      expect(practised, isEmpty);
    });

    testWidgets('a small phone, large text: "Passt" is in view', (
      tester,
    ) async {
      await open(tester, size: const Size(375, 667), textScale: 1.6);
      await wait(tester, 1900);
      await say(tester);
      await wait(tester, 400);
      expect(tester.takeException(), isNull);
      expect(fits.hitTestable(), findsOneWidget);
      await wait(tester, 3000);
    });
  });
}
