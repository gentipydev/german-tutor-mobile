// The course polish of 2026-12-18, walked as a learner: its five changes
// (the steps' one way on, the dialogue's choices on the learner's side,
// Probe's few controls and its recording orb, leaving Probe for the list,
// Heute's one suggestion) at A0, A1 and A2, with Nico and with Emma, each
// in another look: light and dark, large text, reduce motion, and with a
// screen reader's labels.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/probe.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/probe_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_entries.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../screens/cheat_sheet_harness.dart' show FakeSession;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_sound.dart';
import 'fake_today.dart';

/// Who walks, and how they see the app.
typedef _Walker = ({
  String level,
  Tutor tutor,
  bool dark,
  double scale,
  bool still,
  bool reader,
});

String _name(_Walker w) => [
  w.level,
  w.tutor.name,
  w.dark ? 'dark' : 'light',
  if (w.scale > 1) 'large text',
  if (w.still) 'reduce motion',
  if (w.reader) 'screen reader',
].join(', ');

ThemeData _theme(_Walker w) => w.dark ? AppTheme.dark : AppTheme.light;

bool _help(_Walker w) => w.level == 'A0' || w.level == 'A1';

/// The first unit of [level].
String _unit(String level) => unitsOf(level).first;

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

/// The learner's mic, as the test speaks into it.
class _Takes implements TakeRecorder {
  StreamController<MicChunk>? mic;

  @override
  Future<Stream<MicChunk>> start() async =>
      (mic = StreamController<MicChunk>()).stream;

  @override
  Future<Take?> stop() async {
    unawaited(mic?.close());
    return (play: '/tmp/take.wav', hear: '/tmp/take_16k.wav');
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

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  final walkers = <_Walker>[
    (
      level: 'A0',
      tutor: Tutors.nico,
      dark: false,
      scale: 1.0,
      still: true,
      reader: true,
    ),
    (
      level: 'A0',
      tutor: Tutors.emma,
      dark: true,
      scale: 1.5,
      still: false,
      reader: false,
    ),
    (
      level: 'A1',
      tutor: Tutors.nico,
      dark: true,
      scale: 1.0,
      still: false,
      reader: true,
    ),
    (
      level: 'A1',
      tutor: Tutors.emma,
      dark: false,
      scale: 1.5,
      still: true,
      reader: false,
    ),
    (
      level: 'A2',
      tutor: Tutors.nico,
      dark: false,
      scale: 1.5,
      still: false,
      reader: true,
    ),
    (
      level: 'A2',
      tutor: Tutors.emma,
      dark: true,
      scale: 1.0,
      still: true,
      reader: true,
    ),
  ];

  for (final w in walkers) {
    group(_name(w), () {
      testWidgets('the words go on by "Weiter", never by a drag; the '
          'dialogue\'s replies stand on the learner\'s side', (tester) async {
        final handle = w.reader ? tester.ensureSemantics() : null;
        final id = _unit(w.level);
        final page = await openCourse(
          tester,
          source: FakeTopics(help: _help(w)),
          level: CefrLevel.fromWire(w.level)!,
          theme: _theme(w),
          textScale: w.scale,
          reduceMotion: w.still,
        );
        final detail = page.store.detailOf(id)!;
        await openUnit(tester, id);
        expect(find.byType(WordsStepView).hitTestable(), findsOneWidget);
        expect(endMark(), findsNothing);

        // A finger across the page: nothing moves.
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(PageView)),
        );
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(-30, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await frames(tester, 800);
        expect(pageOf(tester), 0);

        // "Weiter", under the tiles, there from the start.
        final go = find.descendant(
          of: find.byType(WordsStepView),
          matching: find.byType(ContinueButton),
        );
        expect(go.hitTestable(), findsOneWidget);
        if (w.reader) {
          expect(find.semantics.byLabel('Weiter'), findsOne);
          expect(find.semantics.byLabel(RegExp('^Schritt 1 von ')), findsOne);
        }
        await tester.tap(go);
        await tester.pump();
        await frames(tester, 900);
        expect(pageOf(tester), 1);
        expect(marks(tester)[0], StepMark.done);

        // The dialogue: the replies on the learner's side, under "Du".
        final dialogue = detail.steps[1] as DialogueStep;
        final asks = dialogue.lines.where((l) => l.asks).toList();
        final right = asks.first.choices!.first.de;
        await until(tester, replyOf(right));
        final width = tester.getSize(find.byType(TrainingView)).width;
        for (final c in asks.first.choices!) {
          expect(
            tester.getRect(replyOf(c.de)).right,
            closeTo(width - Space.lg, 0.5),
            reason: c.de,
          );
        }
        expect(find.text(DialogueStepView.you), findsOneWidget);
        expect(
          find.text('· ${DialogueStepView.youEn}'),
          _help(w) ? findsOneWidget : findsNothing,
        );
        if (w.reader) {
          for (final c in asks.first.choices!) {
            final node = tester.getSemantics(replyOf(c.de));
            expect(node.flagsCollection.isButton, isTrue, reason: c.de);
          }
          // Once ("Du", with its English for A0–A1).
          expect(
            find.semantics.byLabel(RegExp('^${DialogueStepView.you}')),
            findsOne,
          );
        }
        await tester.tap(replyOf(right).hitTestable().first);
        await tester.pump();
        await frames(tester, 2400);
        // Said: on the learner's side of the chat, where it was offered.
        expect(
          tester.getRect(replyOf(right)).right,
          closeTo(width - Space.lg, 0.5),
        );
        expect(tester.takeException(), isNull);
        handle?.dispose();
      });

      testWidgets('Probe: only what each step needs; the orb shows it '
          'records', (tester) async {
        final handle = w.reader ? tester.ensureSemantics() : null;
        useSound(clips: FakeUnitClips(tutors: {'nico', 'emma'}));
        final takes = _Takes();
        final presence = TutorPresence(tutor: w.tutor);
        addTearDown(presence.dispose);
        final detail = TopicDetail.fromJson(detailJson(_unit(w.level)));
        var left = 0;
        await show(
          tester,
          ProbeScreen(
            presence: presence,
            script: ProbeScript.of(
              detail,
              tutorId: w.tutor.id,
              feminine: w.tutor == Tutors.emma,
            )!,
            help: _help(w),
            voice: _voice,
            recorder: () => takes,
            player: _Player.new,
            onDone: () => left++,
          ),
          theme: _theme(w),
          textScale: w.scale,
          reduceMotion: w.still,
          size: const Size(402, 874),
        );
        for (var t = 0; t < 12000; t += 50) {
          if (find.byType(TutorOrb).evaluate().isNotEmpty) break;
          await tester.pump(const Duration(milliseconds: 50));
        }
        await frames(tester, 800);
        OrbState orb() => tester.widget<TutorOrb>(find.byType(TutorOrb)).state;

        // Their turn.
        expect(orb(), OrbState.inviting);
        expect(find.text(ProbeScreen.tapToSpeak), findsOneWidget);
        expect(find.byKey(const ValueKey('probe-model')), findsOneWidget);
        expect(find.byKey(const ValueKey('probe-take')), findsNothing);
        expect(find.text(ProbeScreen.fits), findsNothing);
        for (final gone in ['Vorbild', 'Mein Satz', 'Nochmal']) {
          expect(find.text(gone), findsNothing);
        }
        final orbAt = tester.getRect(find.byType(TutorOrb));
        final cardEnd = tester.getRect(find.byType(NotebookCard)).bottom;
        if (w.reader) {
          expect(
            tester.getSemantics(find.byType(TutorOrb)).label,
            ProbeScreen.tapToSpeak,
          );
        }

        // Recording.
        await tester.tap(find.byType(TutorOrb));
        await frames(tester, 200);
        expect(orb(), OrbState.recording);
        expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
        expect(find.text(ProbeScreen.tapToStop), findsOneWidget);
        expect(tester.getRect(find.byType(TutorOrb)), orbAt);
        if (w.reader) {
          expect(
            tester.getSemantics(find.byType(TutorOrb)).label,
            ProbeScreen.recordingLabel,
          );
        }

        // A take in.
        takes.speak();
        await frames(tester, 400);
        expect(orb(), OrbState.inviting);
        expect(find.text(ProbeScreen.sayAgain), findsOneWidget);
        expect(find.byKey(const ValueKey('probe-take')), findsOneWidget);
        expect(find.text(ProbeScreen.fits).hitTestable(), findsOneWidget);
        expect(tester.getRect(find.byType(TutorOrb)), orbAt);
        expect(tester.getRect(find.byType(NotebookCard)).bottom, cardEnd);
        if (w.reader) {
          expect(
            tester.getSemantics(find.byKey(const ValueKey('probe-take'))).label,
            ProbeScreen.hearMine,
          );
          expect(
            tester
                .getSemantics(find.byKey(const ValueKey('probe-model')))
                .label,
            ProbeScreen.hearModel,
          );
        }
        expect(tester.takeException(), isNull);

        // Leaving: "×".
        await tester.tap(find.byTooltip('Schließen'));
        await frames(tester, 300);
        expect(left, 1);
        handle?.dispose();
      });

      testWidgets('back from Probe: the Themen list, the unit\'s card in '
          'view, nothing opened', (tester) async {
        final handle = w.reader ? tester.ensureSemantics() : null;
        final store = TopicStore(FakeTopics(), ownerId: 'mia');
        addTearDown(store.dispose);
        final id = unitsOf(w.level).last;
        await show(
          tester,
          TopicsScreen(
            store: store,
            onClose: () {},
            level: CefrLevel.fromWire(w.level),
            course: true,
            showTopic: id,
            random: math.Random(1),
          ),
          theme: _theme(w),
          textScale: w.scale,
          reduceMotion: w.still,
        );
        await frames(tester, 2400);
        final card = tester.getRect(
          find.ancestor(
            of: find.text(titleOf(id)),
            matching: find.byType(TopicCard),
          ),
        );
        final list = tester.getRect(find.byType(SingleChildScrollView).first);
        expect(card.bottom, lessThanOrEqualTo(list.bottom + 0.5));
        expect(card.top, greaterThanOrEqualTo(list.top - 0.5));
        expect(find.byType(TrainingView), findsNothing);
        if (w.reader) {
          expect(spokenOf(tester, id), contains(titleOf(id)));
        }
        expect(tester.takeException(), isNull);
        handle?.dispose();
      });

      testWidgets('Heute: one suggestion, one tap', (tester) async {
        final handle = w.reader ? tester.ensureSemantics() : null;
        final level = CefrLevel.fromWire(w.level)!;
        // The level's first unit done (its Sprechzeit to do): the plan has
        // the next station and that Sprechzeit; Heute shows the station.
        final plan = planOver(
          TopicsScreen.ordered(
            TopicList.fromJson(listJson(stations: {_unit(w.level): allThree}))
                .at(TopicLevel.fromWire(w.level)!),
            course: true,
          ),
          level: level,
        );
        expect(plan.items.whereType<TodaySprechzeit>(), isNotEmpty);
        final presence = TutorPresence(tutor: w.tutor);
        addTearDown(presence.dispose);
        final opened = <TodayItem?>[];
        tester.view.physicalSize = const Size(440, 956) * 3;
        tester.view.devicePixelRatio = 3;
        tester.view.padding = const FakeViewPadding(
          top: 62 * 3,
          bottom: 34 * 3,
        );
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: _theme(w),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(w.scale),
                disableAnimations: w.still,
              ),
              child: child!,
            ),
            home: AmbientWash(
              child: LiveTutorScreen(
                presence: presence,
                help: _help(w),
                today: TodayView(
                  plan,
                  progress: const TodayProgress(share: 0.5, streak: 2),
                ),
                onToday: (item) {
                  opened.add(item);
                  return true;
                },
                menuOnOpen: true,
                onTopics: () => true,
                session: FakeSession.new,
              ),
            ),
          ),
        );
        await frames(tester, 1200);
        await frames(tester, 3000);
        expect(find.byTooltip(HubButton.closeLabel), findsOneWidget);
        final heute = menuCard(HubEntry.todayId);
        final suggestion = plan.suggestion!;
        expect(suggestion, isNot(isA<TodaySprechzeit>()));
        expect(
          find.descendant(of: heute, matching: find.text(suggestion.line.de)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: heute,
            matching: find.textContaining('Sprechzeit'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: heute, matching: find.text(TodayCard.heute)),
          findsOneWidget,
        );
        if (w.reader) {
          expect(find.semantics.byLabel(suggestion.line.de), findsOne);
          expect(find.semantics.byLabel('Tagesziel: 50 Prozent'), findsOne);
        }
        expect(tester.takeException(), isNull);
        await tester.tap(heute);
        await frames(tester, 1500);
        expect(opened, [suggestion]);
        handle?.dispose();
      });
    });
  }

  test(
    'the walkers: every level with each tutor, every look at least once',
    () {
      expect({
        for (final w in walkers) '${w.level} ${w.tutor.id}',
      }, hasLength(6));
      expect(walkers.any((w) => w.dark), isTrue);
      expect(walkers.any((w) => !w.dark), isTrue);
      expect(walkers.any((w) => w.scale > 1), isTrue);
      expect(walkers.any((w) => w.still), isTrue);
      expect(walkers.any((w) => w.reader), isTrue);
      expect(Station.values, contains(Station.probe));
    },
  );
}
