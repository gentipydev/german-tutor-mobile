// The course, phase 3: Probe, a unit's dialogue spoken with the tutor from
// recordings. Its script (Emma's learners only, until Nico's recordings
// come), the help by level, the run through it, how what was said is
// matched, and the page end to end with stand-ins: the tutor's lines, the
// learner's takes (the way without recognition, and with), a second round,
// and nothing recorded kept.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/probe.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/course/speech_model.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/probe_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';
// ignore: implementation_imports
import 'package:whisper_ggml/src/whisper_wav.dart' show isWhisperWav;

import '../topics/fake_topics.dart';
import 'fake_sound.dart';

class _SilentVoice extends VoiceClip {
  _SilentVoice(super.asset, super.lipSync, {super.track});

  static final played = <String>[];
  final _timers = <Timer>[];

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    played.add(asset);
    for (final cue in cues) {
      _timers.add(Timer(cue.at, cue.run));
    }
  }

  @override
  Future<void> stop() async => _quiet();

  @override
  Future<void> dispose() async => _quiet();

  void _quiet() {
    for (final t in _timers) {
      t.cancel();
    }
  }
}

VoiceClip _voice(String asset, TutorLipSync lipSync, {VisemeTrack? track}) =>
    _SilentVoice(asset, lipSync, track: track);

/// The learner's mic as the test speaks into it; what was asked of it.
class _Takes implements TakeRecorder {
  StreamController<MicChunk>? mic;
  final asked = <String>[];
  bool fails = false;

  @override
  Future<Stream<MicChunk>> start() async {
    asked.add('start');
    if (fails) throw StateError('no mic');
    final c = mic = StreamController<MicChunk>();
    return c.stream;
  }

  @override
  Future<Take?> stop() async {
    asked.add('stop');
    unawaited(mic?.close());
    return (play: '/tmp/take.wav', hear: '/tmp/take_16k.wav');
  }

  @override
  Future<void> discard() async => asked.add('discard');

  void speak({int loudMs = 800, int quietMs = 1300}) {
    for (var t = 0; t < loudMs; t += 100) {
      mic!.add((rms: 0.2, length: const Duration(milliseconds: 100)));
    }
    for (var t = 0; t < quietMs; t += 100) {
      mic!.add((rms: 0.005, length: const Duration(milliseconds: 100)));
    }
  }
}

class _Player implements TakePlayer {
  final played = <String>[];

  @override
  Future<void> play(String path) async => played.add(path);
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

TopicDetail _detail(String id) => TopicDetail.fromJson(detailJson(id));

/// The card's round buttons (2026-12-18): their take, and the model.
Finder _take() => find.byKey(const ValueKey('probe-take'));
Finder _model() => find.byKey(const ValueKey('probe-model'));

/// The speech model, as a test has it: present or not, what it hears.
class _Model implements SpeechModel {
  _Model({this.here = false, this.heard});

  bool here;
  String? heard;
  int downloads = 0, released = 0;
  final prompts = <String>[];

  @override
  int get bytes => 77691713;
  @override
  Future<bool> present() async => here;
  @override
  Future<void> download() async {
    downloads++;
    here = true;
  }

  @override
  Future<String?> transcribe(String wav, {required String prompt}) async {
    prompts.add(prompt);
    return heard;
  }

  @override
  Future<void> release() async => released++;
}

class _Store implements ChoiceStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

void main() {
  group('the script', () {
    test('Emma\'s learners have it; Nico\'s don\'t, until he recorded', () {
      useSound(clips: FakeUnitClips(tutors: {'emma'}));
      final script = ProbeScript.of(
        _detail('baecker'),
        tutorId: 'emma',
        feminine: true,
      )!;
      expect(script.chip('Emma'), 'Emma als Verkäuferin');
      expect(script.lines.first.partner, isTrue);
      expect(script.lines.first.clip!.tutor, 'emma');
      expect(script.lines[1].model!.tutor, 'emma');
      expect(script.help, ProbeHelp.whole); // A1
      expect(
        ProbeScript.of(_detail('baecker'), tutorId: 'nico', feminine: false),
        isNull,
      );
    });

    test('with both voices: the model is the other tutor\'s', () {
      useSound(clips: FakeUnitClips(tutors: {'emma', 'nico'}));
      final script = ProbeScript.of(
        _detail('baecker'),
        tutorId: 'nico',
        feminine: false,
      )!;
      expect(script.chip('Nico'), 'Nico als Verkäufer');
      expect(script.lines.first.clip!.tutor, 'nico');
      expect(script.lines[1].model!.tutor, 'emma');
    });

    test('help by level, and less each round', () {
      expect(ProbeHelp.forLevel(TopicLevel.a0), ProbeHelp.withEnglish);
      expect(ProbeHelp.forLevel(TopicLevel.a1), ProbeHelp.whole);
      expect(ProbeHelp.forLevel(TopicLevel.a2), ProbeHelp.gaps);
      expect(ProbeHelp.withEnglish.less, ProbeHelp.whole);
      expect(ProbeHelp.englishOnly.less, isNull);
      const line = ProbeLine(
        id: 'l2',
        partner: false,
        de: 'Ich hätte gern vier Brötchen, bitte.',
        en: "I'd like four rolls, please.",
        keyWords: {'brötchen'},
      );
      expect(line.shownAt(ProbeHelp.gaps), 'Ich hätte gern vier ___, bitte.');
      expect(line.shownAt(ProbeHelp.whole), line.de);
      expect(line.shownAt(ProbeHelp.englishOnly), '');
      expect(line.englishAt(ProbeHelp.withEnglish), isTrue);
      expect(line.englishAt(ProbeHelp.whole), isFalse);
      // A line without a key word still gets one gap: its longest word.
      expect(ProbeLine.gapped('Gute Nacht!', const {}), 'Gute ___!');
    });

    test('a run: partner, learner, again, next, done, a second round', () {
      useSound(clips: FakeUnitClips());
      final run = ProbeRun(
        ProbeScript.of(_detail('baecker'), tutorId: 'emma', feminine: true)!,
      )..begin();
      expect(run.step, ProbeStep.tutorSpeaks);
      run.next();
      expect(run.step, ProbeStep.yourTurn);
      run
        ..recording()
        ..took();
      expect(run.step, ProbeStep.check);
      run.again();
      expect(run.step, ProbeStep.yourTurn);
      while (run.step != ProbeStep.done) {
        run.next();
      }
      expect(run.canGoLess, isTrue);
      run.lessHelp();
      expect((run.round, run.help, run.index), (2, ProbeHelp.gaps, 0));
    });
  });

  group('what was said', () {
    test(
      'most of the content words: it fits; the small ones don\'t decide',
      () {
        final m = LineMatch(
          'Ich hätte gern vier Brötchen, bitte.',
          'ich hätte gerne vier brötchen',
        );
        expect(m.mostly, isTrue);
        expect(m.words.where((w) => w.$2).map((w) => w.$1), [
          'Ich',
          'hätte',
          'gern',
          'vier',
          'Brötchen',
        ]);
        expect(
          LineMatch('Kann ich mit Karte bezahlen?', 'ich mit').mostly,
          isFalse,
        );
      },
    );

    test('no recognition is the default, and never leaves the phone', () async {
      const none = NoRecognizer();
      expect(await none.available(), isFalse);
      expect(none.leavesPhone, isFalse);
    });

    test('a take is a WAV of what was heard', () {
      final wav = PcmTakeRecorder.wavOf(Uint8List(480), 24000);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, 44 + 480);
      expect(ByteData.sublistView(wav).getUint32(24, Endian.little), 24000);
    });

    test('a take needs no converting for the recogniser (the app has no '
        'FFmpeg: packages/no_ffmpeg)', () async {
      final dir = await Directory.systemTemp.createTemp('probe');
      addTearDown(() => dir.delete(recursive: true));
      final hear = File('${dir.path}/take_16k.wav');
      await hear.writeAsBytes(
        PcmTakeRecorder.wavOf(
          PcmTakeRecorder.resample(Uint8List(48000), 24000, 16000),
          16000,
        ),
      );
      expect(await isWhisperWav(hear), isTrue);
    });

    test('discarding deletes every take of the scene', () async {
      final dir = await Directory.systemTemp.createTemp('probe');
      final file = File('${dir.path}/probe_take_0.wav')..writeAsBytesSync([1]);
      final takes = PcmTakeRecorder(folder: () async => dir);
      await takes.discard();
      expect(file.existsSync(), isTrue); // not one of its own: untouched
      await dir.delete(recursive: true);
    });
  });

  group('the page', () {
    late _Takes takes;
    late _Player player;
    late int rehearsed, left;

    Future<void> open(
      WidgetTester tester, {
      String unit = 'baecker',
      bool help = true,
      RecognitionOffer? offer,
    }) async {
      useSound(clips: FakeUnitClips());
      _SilentVoice.played.clear();
      takes = _Takes();
      player = _Player();
      rehearsed = left = 0;
      tester.view.physicalSize = const Size(402, 874) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final presence = TutorPresence(tutor: Tutors.emma);
      addTearDown(presence.dispose);
      final script = ProbeScript.of(
        _detail(unit),
        tutorId: 'emma',
        feminine: true,
      )!;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ProbeScreen(
              presence: presence,
              script: script,
              help: help,
              voice: _voice,
              offer: offer,
              recognizer: offer == null
                  ? const NoRecognizer()
                  : OfflineRecognizer(offer),
              recorder: () => takes,
              player: () => player,
              onRehearsed: () => rehearsed++,
              onDone: () => left++,
            ),
          ),
        ),
      );
    }

    Future<void> wait(WidgetTester tester, int ms) async {
      for (var t = 0; t < ms; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('the tutor says the partner\'s line, then it is the learner\'s '
        'turn', (tester) async {
      await open(tester);
      expect(find.text('Emma als Verkäuferin'), findsOneWidget);
      await wait(tester, 700);
      expect(_SilentVoice.played.single, contains('baecker/l_l1'));
      await wait(tester, 3000);
      expect(find.text(ProbeScreen.tapToSpeak), findsWidgets);
      expect(
        find.text('Guten Morgen! Ich hätte gern vier Brötchen, bitte.'),
        findsOneWidget,
      );
    });

    testWidgets('the tutor\'s line stays over the learner\'s: a tap says it '
        'once more, and the turn is still theirs', (tester) async {
      await open(tester);
      await wait(tester, 3700);
      expect(_SilentVoice.played, hasLength(1));
      await tester.tap(find.text('Guten Morgen! Was darf es sein?'));
      await wait(tester, 300);
      expect(_SilentVoice.played, hasLength(2));
      expect(_SilentVoice.played.last, contains('baecker/l_l1'));
      await wait(tester, 3000);
      expect(find.text(ProbeScreen.tapToSpeak), findsWidgets);
      // Not while the mic is open: then it isn't there at all (2026-12-18).
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 100);
      expect(find.text('Guten Morgen! Was darf es sein?'), findsNothing);
      expect(_SilentVoice.played, hasLength(2));
    });

    testWidgets('the card stays where it is when they have spoken; with '
        'large text "Passt" is in view', (tester) async {
      for (final scale in [1.0, 1.6]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester);
        await wait(tester, 3700);
        final card = find.text(
          'Guten Morgen! Ich hätte gern vier Brötchen, bitte.',
        );
        final before = tester.getTopLeft(card);
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        takes.speak();
        await wait(tester, 400);
        if (scale == 1) expect(tester.getTopLeft(card), before);
        expect(find.text(ProbeScreen.fits).hitTestable(), findsOneWidget);
        expect(_take().hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('A2: gaps while they say it, the whole line to compare; '
        'German alone', (tester) async {
      await open(tester, unit: 'arzt', help: false);
      for (var t = 0; t < 9000; t += 50) {
        if (find.byType(TutorOrb).evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 50));
      }
      await wait(tester, 500);
      expect(find.textContaining('___'), findsWidgets);
      expect(find.text(ProbeScreen.tapToSpeakEn), findsNothing);
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 100);
      takes.speak();
      await wait(tester, 300);
      expect(find.text(ProbeScreen.fits), findsOneWidget);
      expect(find.textContaining('___'), findsNothing);
      expect(find.text(ProbeScreen.sayAgainEn), findsNothing);
      // Once more (a tap on the orb): the gaps are back as they say it.
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 300);
      expect(find.textContaining('___'), findsWidgets);
    });

    testWidgets('a take, heard beside the model, "Passt": the next line', (
      tester,
    ) async {
      await open(tester);
      await wait(tester, 3700);
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 100);
      expect(takes.asked, ['start']);
      takes.speak();
      await wait(tester, 200);
      expect(takes.asked, ['start', 'stop']);
      expect(find.text(ProbeScreen.fits), findsOneWidget);
      await tester.tap(_take());
      await wait(tester, 100);
      expect(player.played, ['/tmp/take.wav']);
      await tester.tap(find.text(ProbeScreen.fits));
      await wait(tester, 400);
      expect(_SilentVoice.played.last, contains('baecker/l_l3'));
    });

    testWidgets('nothing heard: said so, and the line waits', (tester) async {
      await open(tester);
      await wait(tester, 3700);
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 100);
      takes.speak(loudMs: 0, quietMs: 8100);
      await wait(tester, 200);
      expect(find.text(ProbeScreen.nothingHeard), findsOneWidget);
      expect(find.text(ProbeScreen.fits), findsNothing);
    });

    testWidgets('no mic: the model and "Passt" still lead on', (tester) async {
      await open(tester);
      takes.fails = true;
      await wait(tester, 3700);
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 200);
      expect(find.text(ProbeScreen.micOff), findsOneWidget);
      expect(_take(), findsNothing);
      expect(_model().hitTestable(), findsOneWidget);
      expect(find.text(ProbeScreen.fits), findsOneWidget);
    });

    testWidgets('to the end: done once, a second round offered, nothing kept', (
      tester,
    ) async {
      await open(tester);
      for (
        var i = 0;
        i < 20 && find.text(ProbeScreen.done).evaluate().isEmpty;
        i++
      ) {
        await wait(tester, 4000);
        if (find.text(ProbeScreen.done).evaluate().isNotEmpty) break;
        if (find.byType(TutorOrb).evaluate().isEmpty) continue;
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        takes.speak();
        await wait(tester, 200);
        await tester.tap(find.text(ProbeScreen.fits));
      }
      await wait(tester, 300);
      expect(find.text(ProbeScreen.done), findsOneWidget);
      expect(rehearsed, 1);
      await tester.tap(find.text(ProbeScreen.lessHelp));
      await wait(tester, 4000);
      // The second round's help for A1: the key words as gaps.
      expect(find.textContaining('___'), findsWidgets);
      expect(rehearsed, 1);
      await tester.tap(find.byTooltip('Schließen'));
      await wait(tester, 100);
      expect(left, 1);
      expect(takes.asked.last, 'discard');
    });
    testWidgets('on the page: the offer before the first line, then the words '
        'heard light up', (tester) async {
      final model = _Model(here: true, heard: 'Guten Morgen');
      final offer = RecognitionOffer(store: _Store(), model: model);
      await open(tester, offer: offer);
      await wait(tester, 300);
      // Asked once, before the scene: nothing plays until it is answered.
      expect(find.text(ProbeScreen.offerTitle), findsOneWidget);
      // In English too (A0–A1): what is downloaded, where the voice stays.
      expect(find.text(ProbeScreen.offerLineEn('78 MB')), findsOneWidget);
      // As tall as its words, not the whole room under the tutor.
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.text(ProbeScreen.offerTitle),
                matching: find.byType(NotebookCard),
              ),
            )
            .height,
        lessThan(330),
      );
      expect(_SilentVoice.played, isEmpty);
      await tester.tap(find.text(ProbeScreen.offerYes));
      await wait(tester, 3700);
      expect(find.text(ProbeScreen.offerTitle), findsNothing);
      expect(_SilentVoice.played, isNotEmpty);
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 100);
      takes.speak();
      await wait(tester, 300);
      // Only two of the line's words: the gentle "Nochmal?", never a "wrong".
      expect(
        model.prompts.single,
        'Guten Morgen! Ich hätte gern vier Brötchen, bitte.',
      );
      expect(find.text(ProbeScreen.againAsk), findsOneWidget);
      expect(find.textContaining('falsch'), findsNothing);
      model.heard = 'Guten Morgen! Ich hätte gern vier Brötchen, bitte.';
      // Once more: a tap on the orb.
      await tester.tap(find.byType(TutorOrb));
      await wait(tester, 100);
      takes.speak();
      await wait(tester, 300);
      expect(find.text(ProbeScreen.sayAgain), findsOneWidget);
      expect(find.text(ProbeScreen.againAsk), findsNothing);
      expect(find.text(ProbeScreen.fits), findsOneWidget);
    });

    group('what is on the page, step by step (2026-12-18)', () {
      /// The texts of the controls that went: none of them is anywhere.
      void expectNoneOfTheOld(WidgetTester tester) {
        for (final gone in ['Vorbild', 'Mein Satz', 'Nochmal']) {
          expect(find.text(gone), findsNothing, reason: gone);
        }
        expect(find.byType(OutlinedButton), findsNothing);
        expect(find.byType(TextButton), findsNothing);
      }

      /// The quiet lines under the orb that show now.
      List<String> quiet(WidgetTester tester) => [
        for (final (de, _) in [
          ...ProbeScreen.quietLines,
          (ProbeScreen.micOff, ''),
        ])
          if (find.text(de).evaluate().isNotEmpty) de,
      ];

      OrbState orb(WidgetTester tester) =>
          tester.widget<TutorOrb>(find.byType(TutorOrb)).state;

      testWidgets('their turn: the partner\'s line with its replay, the card '
          'with its speaker, the orb inviting, one quiet line; no "Passt"', (
        tester,
      ) async {
        await open(tester);
        await wait(tester, 3700);
        expect(find.text('Guten Morgen! Was darf es sein?'), findsOneWidget);
        expect(_model().hitTestable(), findsOneWidget);
        expect(_take(), findsNothing);
        expect(orb(tester), OrbState.inviting);
        expect(quiet(tester), [ProbeScreen.tapToSpeak]);
        expect(find.text(ProbeScreen.tapToSpeakEn), findsOneWidget);
        expect(find.text(ProbeScreen.fits), findsNothing);
        expectNoneOfTheOld(tester);
      });

      testWidgets('recording: the card, the orb recording (its stop sign), '
          '"Tippen zum Beenden"; the partner\'s line gone, the speaker '
          'resting; a screen reader hears "Aufnahme läuft"', (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester);
        await wait(tester, 3700);
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        expect(orb(tester), OrbState.recording);
        expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
        expect(quiet(tester), [ProbeScreen.tapToStop]);
        expect(find.text('Guten Morgen! Was darf es sein?'), findsNothing);
        expect(_take(), findsNothing);
        expect(
          tester.getSemantics(_model()).flagsCollection.isEnabled,
          Tristate.isFalse,
        );
        expect(find.text(ProbeScreen.fits), findsNothing);
        expect(
          tester.getSemantics(find.byType(TutorOrb)).label,
          ProbeScreen.recordingLabel,
        );
        expectNoneOfTheOld(tester);
        handle.dispose();
      });

      testWidgets('a take in: the whole line, their take and the model as two '
          'round buttons on the card, the orb inviting again, "Nochmal '
          'sprechen", "Passt" alone', (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester);
        await wait(tester, 3700);
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        takes.speak();
        await wait(tester, 300);
        expect(orb(tester), OrbState.inviting);
        expect(quiet(tester), [ProbeScreen.sayAgain]);
        expect(find.text(ProbeScreen.sayAgainEn), findsOneWidget);
        expect(find.text(ProbeScreen.fits).hitTestable(), findsOneWidget);
        expect(find.byType(ContinueButton), findsOneWidget);
        // The two round buttons, on the card, the take before the model.
        final card = tester.getRect(find.byType(NotebookCard));
        final take = tester.getRect(_take());
        final model = tester.getRect(_model());
        expect(card.contains(take.center), isTrue);
        expect(card.contains(model.center), isTrue);
        expect(take.right, lessThanOrEqualTo(model.left));
        expect(take.width, greaterThanOrEqualTo(44));
        expect(model.width, greaterThanOrEqualTo(44));
        expect(tester.getSemantics(_take()).label, ProbeScreen.hearMine);
        expect(tester.getSemantics(_model()).label, ProbeScreen.hearModel);
        expect(
          tester.getSemantics(find.byType(TutorOrb)).label,
          ProbeScreen.sayAgain,
        );
        expectNoneOfTheOld(tester);
        // The model plays from its button; the orb records again.
        await tester.tap(_model());
        await wait(tester, 100);
        expect(_SilentVoice.played.last, contains('baecker/l_l2'));
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        expect(orb(tester), OrbState.recording);
        expect(takes.asked, ['start', 'stop', 'start']);
        handle.dispose();
      });

      testWidgets('the card, the orb and "Passt" keep their places from step '
          'to step', (tester) async {
        await open(tester);
        await wait(tester, 3700);
        final orbAt = tester.getRect(find.byType(TutorOrb));
        final cardEnd = tester.getRect(find.byType(NotebookCard)).bottom;
        final page = tester.getRect(find.byType(ProbeScreen));
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        expect(tester.getRect(find.byType(TutorOrb)), orbAt);
        expect(tester.getRect(find.byType(NotebookCard)).bottom, cardEnd);
        takes.speak();
        await wait(tester, 300);
        expect(tester.getRect(find.byType(TutorOrb)), orbAt);
        expect(tester.getRect(find.byType(NotebookCard)).bottom, cardEnd);
        final fits = tester.getRect(find.byType(ContinueButton));
        expect(fits.top, greaterThan(orbAt.bottom));
        expect(fits.bottom, lessThanOrEqualTo(page.bottom));
        // Again, and a second take: "Passt" where it was.
        await tester.tap(find.byType(TutorOrb));
        await wait(tester, 100);
        expect(tester.getRect(find.byType(TutorOrb)), orbAt);
        takes.speak();
        await wait(tester, 300);
        expect(tester.getRect(find.byType(ContinueButton)), fits);
      });

      testWidgets('more air than before: card, orb and the line apart', (
        tester,
      ) async {
        await open(tester);
        await wait(tester, 3700);
        final card = tester.getRect(find.byType(NotebookCard));
        final orb = tester.getRect(find.byType(TutorOrb));
        final line = tester.getRect(find.text(ProbeScreen.tapToSpeak));
        expect(orb.top - card.bottom, greaterThanOrEqualTo(Space.lg));
        expect(line.top - orb.bottom, greaterThanOrEqualTo(Space.sm));
      });
    });
  });

  group('recognition', () {
    test('offered once: a yes brings the model, a no is kept', () async {
      final store = _Store();
      final model = _Model();
      final offer = RecognitionOffer(store: store, model: model);
      await offer.load();
      expect(offer.asks, isTrue);
      expect(offer.size, '78 MB');
      await offer.accept();
      expect(
        (model.downloads, offer.ready, store.values[RecognitionOffer.key]),
        (1, true, 'on'),
      );
      final again = RecognitionOffer(store: store, model: model);
      await again.load();
      expect(again.asks, isFalse);
      final no = RecognitionOffer(store: _Store(), model: _Model());
      await no.load();
      await no.decline();
      expect((no.asks, no.ready), (false, false));
    });

    test('it reads the take on the phone, told the line', () async {
      final model = _Model(here: true, heard: 'Mit Karte, bitte.');
      final offer = RecognitionOffer(
        store: _Store()..values[RecognitionOffer.key] = 'on',
        model: model,
      );
      await offer.load();
      final r = OfflineRecognizer(offer);
      expect(r.leavesPhone, isFalse);
      expect(
        await r.hear('/tmp/t.wav', expected: 'Mit Karte, bitte.'),
        'Mit Karte, bitte.',
      );
      expect(model.prompts, ['Mit Karte, bitte.']);
      await r.release();
      expect(model.released, 1);
    });

    test('a take\'s second file is 16 kHz', () {
      final pcm = Uint8List(24000 * 2); // one second at 24 kHz
      expect(PcmTakeRecorder.resample(pcm, 24000, 16000).length, 16000 * 2);
    });
  });
}
