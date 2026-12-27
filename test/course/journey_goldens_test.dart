// The course's pages as they look (the course, phase 5, 2026-12-17), beside
// the goldens each phase brought (the Themen page, Heute, the Stufen-Check,
// the grammar cards, the recall card): Hören, the listening exercises, a
// grammar card's exercise, Fertig as the bridge, Probe (its recording orb
// since 2026-12-18), the Sprechzeit's
// states, the review's exercise cards and the Themen page with the check.
// Light and dark, small and large text, Emma and Nico (whose Probe is here
// with his recordings, as it will be).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/probe.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/tutor_calls.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/probe_screen.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/course/level_check_card.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';
import 'package:german_tutor_mobile/widgets/topics/listen_view.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../grammar/fake_grammar.dart';
import '../review/review_engine_test.dart' show now, pattern, unit;
import '../screens/cheat_sheet_harness.dart' as stage;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_sound.dart';
import 'speaking_data_test.dart' show allowanceJson;

/// How a page is looked at.
typedef _Look = ({String name, bool dark, double scale});

const _light = (name: 'light', dark: false, scale: 1.0);
const _dark = (name: 'dark', dark: true, scale: 1.0);
const _large = (name: 'light_large', dark: false, scale: 1.5);
const _darkLarge = (name: 'dark_large', dark: true, scale: 1.5);

ThemeData _theme(_Look look) => look.dark ? AppTheme.dark : AppTheme.light;

Future<void> _golden(WidgetTester tester, String name, _Look look) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(AmbientWash).first,
    matchesGoldenFile('goldens/${name}_${look.name}.png'),
  );
}

/// A clip of the tutor's, silent: its cues run on the test's clock.
class _SilentVoice extends VoiceClip {
  _SilentVoice(super.asset, super.lipSync, {super.track});

  final _timers = <Timer>[];

  @override
  Future<bool> load() async => true;
  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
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

VoiceClip _voice(String asset, TutorLipSync lipSync, {VisemeTrack? track}) =>
    _SilentVoice(asset, lipSync, track: track);

class _Takes implements TakeRecorder {
  StreamController<MicChunk>? mic;

  @override
  Future<Stream<MicChunk>> start() async =>
      (mic = StreamController<MicChunk>()).stream;
  @override
  Future<Take?> stop() async {
    unawaited(mic?.close());
    return (play: '/tmp/take.wav');
  }

  @override
  Future<void> discard() async {}

  void speak() {
    for (var t = 0; t < 2100; t += 100) {
      mic!.add((
        rms: t < 800 ? 0.2 : 0.001,
        length: const Duration(milliseconds: 100),
      ));
    }
  }
}

class _Player implements TakePlayer {
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

Topic _unit(String id, {Set<Station> done = const {}, String tutor = 'emma'}) =>
    TopicDetail.fromJson(detailJson(id)).topic
        .withReported(done)
        .forTutor(tutor);

void main() {
  group('golden: a unit\'s new stations', () {
    for (final (look, help) in [(_light, true), (_darkLarge, false)]) {
      testWidgets('Hören, half way, ${look.name}', (tester) async {
        useSound();
        final step = detailOf(
          'baecker',
          help: help,
        ).steps.whereType<ListenStep>().single;
        await show(
          tester,
          page(
            ListenStepView(
              step: step,
              help: help,
              cues: StepCues.alone(),
              onHeard: () {},
            ),
          ),
          theme: _theme(look),
          textScale: look.scale,
        );
        await frames(tester, 6200);
        await _golden(tester, 'listen', look);
      });
    }

    for (final (look, help) in [(_dark, true), (_large, true)]) {
      testWidgets('Was hörst du?, answered, ${look.name}', (tester) async {
        useSound();
        final step = detailOf('baecker').steps.whereType<HearPickStep>().first;
        await show(
          tester,
          page(
            HearStepView(
              step: step,
              help: help,
              seed: 2,
              cues: StepCues.alone(),
              onAnswer: (_) {},
            ),
          ),
          theme: _theme(look),
          textScale: look.scale,
        );
        await frames(tester, 1200);
        await answer(tester, step, wrong: true);
        await frames(tester, 4000);
        await _golden(tester, 'hear_pick', look);
      });
    }

    for (final look in [_light, _dark]) {
      testWidgets('Welches Wort?, ${look.name}', (tester) async {
        useSound();
        await show(
          tester,
          page(
            HearStepView(
              step: detailOf('cafe').steps.whereType<HearWordStep>().single,
              help: true,
              seed: 2,
              cues: StepCues.alone(),
              onAnswer: (_) {},
            ),
          ),
          theme: _theme(look),
        );
        await frames(tester, 3000);
        await _golden(tester, 'hear_word', look);
      });
    }

    for (final look in [_light, _darkLarge]) {
      testWidgets('Hör und bau, ${look.name}', (tester) async {
        useSound();
        await show(
          tester,
          page(
            ExerciseStepView(
              step: detailOf('baecker').steps.whereType<HearBuildStep>().single,
              help: !look.dark,
              seed: 4,
              cues: StepCues.alone(),
              onAnswer: (_) {},
            ),
          ),
          theme: _theme(look),
          textScale: look.scale,
        );
        await frames(tester, 4500);
        await _golden(tester, 'hear_build', look);
      });
    }

    for (final look in [_dark, _large]) {
      testWidgets('a grammar card\'s exercise, ${look.name}', (tester) async {
        useSound();
        await show(
          tester,
          page(
            GrammarCardView(
              card: fixtureGrammar()['case.accusative']!,
              help: true,
              cues: StepCues.alone(),
              onDone: () {},
            ),
          ),
          theme: _theme(look),
          textScale: look.scale,
        );
        await frames(tester, 3500);
        await tester.tap(find.text(GrammarCardView.practise));
        await frames(tester, 1500);
        await _golden(tester, 'grammar_exercise', look);
      });
    }
  });

  group('golden: Fertig as the bridge', () {
    for (final (look, tutor, what) in [
      (_light, Tutors.emma, 'open'),
      (_dark, Tutors.emma, 'rehearsed'),
      (_large, Tutors.emma, 'open'),
      (_light, Tutors.nico, 'open'),
      (_dark, Tutors.nico, 'used_up'),
      (_light, Tutors.emma, 'offline'),
    ]) {
      testWidgets('${tutor.name}, $what, ${look.name}', (tester) async {
        useSound(clips: FakeUnitClips());
        final detail = detailOf('baecker', help: true);
        await show(
          tester,
          page(
            FinishView(
              detail: detail,
              correct: 9,
              total: 11,
              settled: true,
              help: tutor == Tutors.emma,
              unit: _unit(
                'baecker',
                tutor: tutor.id,
                done: {if (what == 'rehearsed') Station.probe},
              ),
              speaking: SpeakingBridge(
                tutorId: tutor.id,
                tutorName: tutor.name,
                onSprechzeit: (_) {},
                onProbe: (_) {},
                allowance: () => what == 'used_up'
                    ? LiveAllowance.fromJson(
                        allowanceJson(
                          used: 600,
                          left: 0,
                          resets: '2999-01-01T00:00:00Z',
                        ),
                      )
                    : null,
                offline: () => what == 'offline',
              ),
              onAgain: () {},
              onClose: () {},
            ),
          ),
          theme: _theme(look),
          textScale: look.scale,
        );
        await frames(tester, 1200);
        await _golden(tester, 'bridge_${tutor.id}_$what', look);
      });
    }
  });

  group('golden: Probe', () {
    late _Takes takes;

    Future<void> open(
      WidgetTester tester,
      _Look look,
      Tutor tutor, {
      String id = 'baecker',
    }) async {
      useSound(clips: FakeUnitClips(tutors: {tutor.id}));
      takes = _Takes();
      final presence = TutorPresence(tutor: tutor);
      addTearDown(presence.dispose);
      final detail = TopicDetail.fromJson(detailJson(id));
      await show(
        tester,
        ProbeScreen(
          presence: presence,
          script: ProbeScript.of(
            detail,
            tutorId: tutor.id,
            feminine: tutor == Tutors.emma,
          )!,
          help: detail.topic.level != TopicLevel.a2,
          voice: _voice,
          recorder: () => takes,
          player: _Player.new,
          onDone: () {},
        ),
        theme: _theme(look),
        textScale: look.scale,
        size: const Size(402, 874),
      );
    }

    Future<void> theirTurn(WidgetTester tester) async {
      for (var t = 0; t < 9000; t += 50) {
        if (find.byType(TutorOrb).evaluate().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 50));
      }
      await frames(tester, 800);
    }

    for (final (look, tutor) in [(_light, Tutors.emma), (_dark, Tutors.nico)]) {
      testWidgets('the tutor\'s line, ${tutor.name}, ${look.name}', (
        tester,
      ) async {
        await open(tester, look, tutor);
        await frames(tester, 1500);
        await _golden(tester, 'probe_line_${tutor.id}', look);
      });
    }

    for (final (look, tutor, id) in [
      (_light, Tutors.emma, 'baecker'),
      (_dark, Tutors.emma, 'arzt'),
      (_large, Tutors.nico, 'hallo'),
    ]) {
      testWidgets('the learner\'s turn, ${tutor.name}, ${look.name}', (
        tester,
      ) async {
        await open(tester, look, tutor, id: id);
        await theirTurn(tester);
        await _golden(tester, 'probe_turn_${tutor.id}', look);
      });

      // (New with the course polish of 2026-12-18: the orb recording, in its
      // coral with a stop sign, and only the card and one line with it.)
      testWidgets('recording a take, ${tutor.name}, ${look.name}', (
        tester,
      ) async {
        await open(tester, look, tutor, id: id);
        await theirTurn(tester);
        await tester.tap(find.byType(TutorOrb));
        await frames(tester, 600);
        expect(
          tester.widget<TutorOrb>(find.byType(TutorOrb)).state,
          OrbState.recording,
        );
        await _golden(tester, 'probe_recording_${tutor.id}', look);
      });

      testWidgets('a take, ${tutor.name}, ${look.name}', (tester) async {
        await open(tester, look, tutor, id: id);
        await theirTurn(tester);
        await tester.tap(find.byType(TutorOrb));
        await frames(tester, 100);
        takes.speak();
        await frames(tester, 2200);
        await _golden(tester, 'probe_check_${tutor.id}', look);
      });
    }
  });

  group('golden: the Sprechzeit', () {
    LiveAllowance minutes({int used = 240, int left = 360}) =>
        LiveAllowance.fromJson(
          allowanceJson(used: used, left: left, resets: '2999-01-01T00:00:00Z'),
        )!;

    for (final (look, tutor) in [
      (_light, Tutors.emma),
      (_dark, Tutors.nico),
      (_large, Tutors.emma),
    ]) {
      final brightness = look.dark ? Brightness.dark : Brightness.light;
      final name = '${tutor.id}_${look.name}';

      Future<stage.TutorPage> openStage(
        WidgetTester tester, {
        bool offered = false,
        LiveAllowance? allowance,
      }) {
        useSound(clips: FakeUnitClips());
        return stage.openTutorPage(
          tester,
          tutor: tutor,
          brightness: brightness,
          textScale: look.scale,
          allowance: allowance ?? minutes(),
          offer: offered
              ? SprechzeitOffer(topic: _unit('baecker'), minutes: 4)
              : null,
          onCallRecord: (id) async => CallRecord(
            id: id,
            mode: 'mission',
            topicId: 'baecker',
            endReason: 'limit',
            mission: const MissionResult(
              used: ['Ich hätte gern …', 'Danke, Ihnen auch!'],
              turns: 5,
              seconds: 240,
              done: true,
            ),
            recapDe:
                'Vier Brötchen und eine Brezel gekauft, mit Karte '
                'bezahlt.',
          ),
        );
      }

      Future<void> shot(WidgetTester tester, String what) async {
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(LiveTutorScreen),
          matchesGoldenFile('goldens/sprechzeit_${what}_$name.png'),
        );
      }

      testWidgets('offered on the orb stage, $name', (tester) async {
        await openStage(tester, offered: true);
        await shot(tester, 'offer');
      });

      testWidgets('used up, $name', (tester) async {
        await openStage(tester, allowance: minutes(used: 600, left: 0));
        await shot(tester, 'used_up');
      });

      testWidgets('the call and its recap, $name', (tester) async {
        final page = await openStage(tester);
        page.session
          ..limits = const LiveLimits(
            sessionId: 'c1',
            mode: 'mission',
            topic: 'baecker',
            limitSeconds: 240,
          )
          ..timeLeft.value = 0.6;
        await stage.goLive(tester, page);
        await stage.frames(tester, 600);
        await shot(tester, 'call');
        page.session.endedBy = 'limit';
        page.session.show(status: LiveStatus.offline);
        await stage.frames(tester, 1800);
        await shot(tester, 'recap');
      });

      testWidgets('after a free conversation, $name', (tester) async {
        var reviewed = false;
        useSound(clips: FakeUnitClips());
        final page = await stage.openTutorPage(
          tester,
          tutor: tutor,
          brightness: brightness,
          textScale: look.scale,
          allowance: minutes(),
          onConversation: (id) async => ConversationDetail.fromJson({
            'id': id,
            'started_at': '2026-12-22T10:00:00Z',
            'status': reviewed ? 'done' : 'reviewing',
            'recap_de': reviewed
                ? 'Wir haben über deine Woche gesprochen und über das '
                      'Wandern im Harz. Nächstes Mal üben wir das Perfekt '
                      'mit sein: ich bin gewandert.'
                : null,
            'recap_en': reviewed
                ? 'We talked about your week and about hiking in the Harz. '
                      "Next time we'll practise the perfect with sein: ich "
                      'bin gewandert.'
                : null,
            'turns': [
              for (var i = 0; i < 4; i++)
                {'seq': i, 'speaker': 'learner', 'text': 'Ja.'},
            ],
            'marks': [
              if (reviewed)
                for (final (rule, said, correct) in const [
                  ('dative', 'mit meine Freundin', 'mit meiner Freundin'),
                  ('perfect', 'ich habe gewandert', 'ich bin gewandert'),
                  (
                    'order',
                    'Am Samstag ich gehe schwimmen',
                    'Am Samstag gehe ich schwimmen',
                  ),
                ])
                  {
                    'turn_seq': 1,
                    'said': said,
                    'correct': correct,
                    'key': rule,
                    'label_de': rule,
                  },
            ],
          }),
        );
        page.session.limits = const LiveLimits(
          sessionId: 'c1',
          limitSeconds: 600,
        );
        await stage.goLive(tester, page);
        page.session.show(status: LiveStatus.offline);
        await stage.frames(tester, 1800);
        await shot(tester, 'talk_waiting');
        reviewed = true;
        await stage.frames(tester, 3000);
        await shot(tester, 'talk');
      });

      // (With days of its own: on the page they go by today.)
      testWidgets('the card with a call that had to move, $name', (
        tester,
      ) async {
        tester.view.physicalSize = Size(402, 400 * look.scale) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final now = DateTime(2026, 12, 26, 20);
        final at = DateTime(2026, 12, 28, 17);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: _theme(look),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(look.scale)),
              child: child!,
            ),
            home: Scaffold(
              body: AmbientWash(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: RecapCard(
                      title: tutor.talkWith,
                      body: TalkRecap(
                        talk: ConversationDetail(
                          id: 'c1',
                          startedAt: now,
                          status: ReviewStatus.reviewing,
                        ),
                        tutor: tutor,
                        help: true,
                        ending: CallEndings.onCard('allowance'),
                        next: (
                          CallWords.movedTo(tutor.name, at, now),
                          CallWords.movedToEn(tutor.name, at, now),
                        ),
                      ),
                      done: TalkRecap.more,
                      onDone: () {},
                      onClose: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await stage.frames(tester, 600);
        await _golden(tester, 'recap_next_call_${tutor.id}', look);
      });
    }
  });

  group('golden: the review\'s exercise cards', () {
    for (final (look, kind) in [
      (_light, 'article'),
      (_dark, 'build'),
      (_large, 'listen'),
      (_dark, 'choose'),
    ]) {
      testWidgets('$kind, ${look.name}', (tester) async {
        useSound();
        final all = reviewItems(
          units: [
            unit('baecker', {
              Station.words,
              Station.dialogue,
              Station.exercises,
            }),
          ],
          patterns: [
            pattern('case.accusative', 'Akkusativ', [
              ('Ich habe ein Bruder', 'Ich habe einen Bruder'),
            ]),
          ],
        );
        final wanted = ReviewKind.values.byName(kind);
        final item = all.firstWhere((i) => i.kinds.contains(wanted));
        await show(
          tester,
          ReviewScreen(
            plan: ReviewPlan([ReviewTurn(item, wanted)], due: 1, fresh: 0),
            cards: const <String, KeptCard>{},
            help: true,
            grammar: fixtureGrammar(),
            clock: () => now,
            onAnswered: (_, _) {},
            onFinished: () {},
            onClose: () {},
          ),
          theme: _theme(look),
          textScale: look.scale,
        );
        await frames(tester, 4000);
        await _golden(tester, 'review_$kind', look);
      });
    }
  });

  group('golden: the Themen page with the Stufen-Check', () {
    for (final (look, passed) in [(_dark, false), (_light, true)]) {
      testWidgets('${passed ? 'passed' : 'open'}, ${look.name}', (
        tester,
      ) async {
        final source = FakeTopics();
        for (final id in unitsOf('A2')) {
          source.stations[id] = {...allThree};
        }
        final store = TopicStore(source, ownerId: 'mia');
        addTearDown(store.dispose);
        await show(
          tester,
          TopicsScreen(
            store: store,
            onClose: () {},
            level: CefrLevel.a2,
            course: true,
            below: (context) => LevelCheckCard(
              level: CefrLevel.a2,
              passed: passed,
              help: false,
              onTap: () {},
            ),
          ),
          theme: _theme(look),
        );
        await frames(tester, 3500);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
        await frames(tester, 800);
        await _golden(
          tester,
          'themen_check_${passed ? 'passed' : 'open'}',
          look,
        );
      });
    }
  });
}
