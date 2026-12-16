// The tutor page with a warm-up, as its tests open it: a silent voice that
// keeps what it played, a conversation that only records what is asked of
// it, the mic's permission as the test sets it, and the device's store in
// memory.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/warmup/level_warm_up.dart';
import 'package:german_tutor_mobile/warmup/warm_up_setup.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';
import 'package:german_tutor_mobile/widgets/warmup/warm_up_tile.dart';
import 'package:german_tutor_mobile/widgets/warmup/warm_up_view.dart';

/// The device's store, in memory.
class MemoryStore implements ChoiceStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// The tutor's recorded voice, silent: it loads, and runs its cues on the
/// clock as if the clip played from the moment it's asked to. [played] keeps
/// every clip started, in order; [playing] the ones not stopped or through.
class SilentVoice extends VoiceClip {
  SilentVoice(super.asset, super.lipSync, {super.track, required this.log});

  final VoiceLog log;
  final _timers = <Timer>[];

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    log.played.add(asset);
    log.playing.add(asset);
    final last = cues.fold(Duration.zero, (a, c) => c.at > a ? c.at : a);
    for (final cue in cues) {
      _timers.add(Timer(cue.at, cue.run));
    }
    _timers.add(Timer(last, () => log.playing.remove(asset)));
  }

  @override
  Future<void> stop() async => _quiet();

  @override
  Future<void> fadeOut() async {
    log.faded.add(asset);
    _quiet();
  }

  @override
  Future<void> dispose() async => _quiet();

  void _quiet() {
    log.playing.remove(asset);
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }
}

class VoiceLog {
  final played = <String>[], playing = <String>[], faded = <String>[];

  VoiceClip make(String asset, TutorLipSync lipSync, {VisemeTrack? track}) =>
      SilentVoice(asset, lipSync, track: track, log: this);
}

/// The tutor page's conversation, as a test sets it: what was asked of it,
/// and what its sound was told to wait for.
class FakeSession extends LiveTutorSession {
  FakeSession(TutorLipSync lipSync, ExpressionDirector director)
    : super(
        lipSync: lipSync,
        director: director,
        accessToken: () async => null,
      );

  /// Every call made on it, in order ("start", "stop", "interrupt", …).
  final asked = <String>[];
  int get starts => asked.where((a) => a == 'start').length;

  /// What each start's sound was told to wait for; null: nothing.
  final heldFor = <Future<void>?>[];

  @override
  Future<void> start() async {
    asked.add('start');
    heldFor.add(audioAfter);
    audioAfter = null;
    topic = null;
    status = LiveStatus.connecting;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    asked.add('stop');
    status = LiveStatus.offline;
    notifyListeners();
  }

  @override
  Future<void> interrupt() async => asked.add('interrupt');

  @override
  void setMuted(bool value) => asked.add('mute $value');

  @override
  void lessonEvent(LessonEvent e) => asked.add('lesson ${e.name}');

  void show({LiveStatus? status, String? tutor, String? student}) {
    if (status != null) this.status = status;
    if (tutor != null) tutorCaption = tutor;
    if (student != null) studentCaption = student;
    notifyListeners();
  }
}

/// The mic's permission, as the test sets it.
class FakeMic implements MicAccess {
  FakeMic(this.now);

  MicPermission now;
  int reads = 0;

  @override
  bool deniedThisRun = false;

  @override
  Future<MicPermission> status() async {
    reads++;
    return now;
  }

  @override
  Future<bool> request() async => true;

  @override
  Future<bool> openSettings() async => true;
}

/// Where the items shown would go with the call: what it was handed.
class RecordingCarry implements WarmUpCarry {
  final calls = <(WarmUpPlan, Set<String>)>[];

  @override
  void withCall(WarmUpPlan plan, {Set<String> seen = const {}}) =>
      calls.add((plan, seen));
}

/// The tutor page a test has open, and everything behind it.
class WarmPage {
  WarmPage({
    required this.tutor,
    required this.level,
    required this.prefs,
    required this.mic,
  });

  final Tutor tutor;
  final CefrLevel level;
  final WarmUpPrefs prefs;
  final FakeMic mic;
  final voice = VoiceLog();
  final carry = RecordingCarry();
  final sessions = <FakeSession>[];
  final haptics = <String>[];
  int micPages = 0;

  FakeSession get session => sessions.single;
}

/// Opens the tutor page with a warm-up for a learner at [level], on a
/// phone-sized view.
Future<WarmPage> openTutorPage(
  WidgetTester tester, {
  CefrLevel level = CefrLevel.a1,
  Tutor? tutor,
  String? name = 'Ana',
  MicPermission mic = MicPermission.granted,
  ChoiceStore? store,
  bool formal = false,
  ExplanationAmount? amount,
  Size size = const Size(402, 874),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  bool reduceMotion = false,
  bool micPage = true,
  String? topic,
  bool startOnOpen = false,
  bool withWarmUp = true,
}) async {
  final who = tutor ?? Tutors.nico;
  final prefs = WarmUpPrefs(ownerId: 'mia', store: store ?? MemoryStore());
  final page = WarmPage(
    tutor: who,
    level: level,
    prefs: prefs,
    mic: FakeMic(mic),
  );
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        page.haptics.add(
          '${call.arguments}'.replaceFirst('HapticFeedbackType.', ''),
        );
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  final presence = TutorPresence(tutor: who);
  addTearDown(presence.dispose);
  addTearDown(prefs.dispose);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: LiveTutorScreen(
        presence: presence,
        micAccess: page.mic,
        onMicNeeded: micPage
            ? () {
                page.micPages++;
                return false;
              }
            : null,
        help: level == CefrLevel.a0 || level == CefrLevel.a1,
        topic: topic,
        startOnOpen: startOnOpen,
        warmUp: withWarmUp
            ? WarmUpSetup(
                source: const LevelWarmUp(),
                learner: () async => WarmUpLearner(
                  level: level,
                  tutorName: who.name,
                  name: name,
                  formal: formal,
                  explanationAmount: amount,
                ),
                prefs: prefs,
                carry: page.carry,
              )
            : null,
        voice: page.voice.make,
        session: (lipSync, director) {
          final session = FakeSession(lipSync, director);
          page.sessions.add(session);
          return session;
        },
      ),
    ),
  );
  // The page's controls come in.
  await frames(tester, 800);
  return page;
}

/// [ms] of frames, 16 ms apart.
Future<void> frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Finder get orb => find.byType(TutorOrb);
Finder get warmUp => find.byType(WarmUpView);
Finder get tiles => find.byType(WarmUpTile);
Finder get menuButton => find.byType(HubButton);

TutorCharacter face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(find.byType(TutorCharacter));

/// A tap on the orb, and the warm-up all the way up (or the call asked for).
Future<void> tapOrb(WidgetTester tester) async {
  await tester.tap(orb);
  await frames(tester, 1700);
}

/// The tile of [T]'s kind.
Finder tileOf<T extends WarmUpItem>() =>
    find.byWidgetPredicate((w) => w is WarmUpTile && w.item is T);

/// Scrolls the warm-up's tiles until [finder] can be tapped.
Future<void> bringUp(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await frames(tester, 100);
}
