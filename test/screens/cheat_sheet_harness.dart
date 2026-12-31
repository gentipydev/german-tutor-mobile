// The tutor page with its Spickzettel, as its tests open it: a conversation
// that only records what is asked of it, the mic's permission as the test
// sets it, and the device's store in memory. (Until 2026-12-17 this was the
// warm-up's harness: its silent voice for the warm-up's lines and what the
// call's sound waited for went with the warm-up.)
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_setup.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_marks.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/say_again.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/level/level_desk.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/places/play_guide.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet_tile.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// The device's store, in memory.
class MemoryStore implements ChoiceStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

/// The tutor page's conversation, as a test sets it: what was asked of it,
/// and the topic each start was about.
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

  /// What was asked for with each start; null: nothing, a free conversation.
  final requests = <CallRequest?>[];

  /// What each start was about; null: a free conversation.
  final topics = <String?>[];

  /// Whether each start was a Sprechzeit (the course).
  final missions = <bool>[];

  final _taught = StreamController<LiveWord>.broadcast();
  @override
  Stream<LiveWord> get words => _taught.stream;

  /// What the page told the backend of a feature's own, in order.
  final told = <(String, Map<String, Object?>)>[];

  final _theirs = StreamController<LiveOwn>.broadcast();
  @override
  Stream<LiveOwn> get own => _theirs.stream;

  @override
  void sendOwn(String type, [Map<String, Object?> data = const {}]) =>
      told.add((type, data));

  /// The backend tells the page something of a feature's own.
  void tellsUs(String type, Map<String, dynamic> data) =>
      _theirs.add(LiveOwn(type, data));

  /// A word the backend found in the call.
  void teach(LiveWord word) => _taught.add(word);

  @override
  Future<void> start() async {
    asked.add('start');
    requests.add(request);
    topics.add(request?.topic);
    missions.add(request?.mission ?? false);
    request = null;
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
  void leave() => asked.add('leave');

  @override
  void back() => asked.add('back');

  @override
  Future<void> interrupt() async => asked.add('interrupt');

  @override
  void setMuted(bool value) => asked.add('mute $value');

  @override
  void lessonEvent(LessonEvent e) => asked.add('lesson ${e.name}');

  /// Whose turn it is, and whether the learner has let theirs go by.
  @override
  CallTurn turn = CallTurn.thinking;
  @override
  bool learnerWaits = false;

  /// What the page shows from now on. Words of the tutor's are heard in their
  /// turn, words of the learner's in the learner's.
  void show({
    LiveStatus? status,
    String? tutor,
    String? student,
    CallTurn? turn,
    bool? waits,
    bool? muted,
  }) {
    if (status != null) this.status = status;
    if (tutor != null) {
      tutorCaption = tutor;
      learnerSaidLast = false;
      this.turn = CallTurn.tutor;
    }
    if (student != null) {
      studentCaption = student;
      learnerSaidLast = true;
      this.turn = CallTurn.learner;
    }
    if (turn != null) this.turn = turn;
    if (waits != null) learnerWaits = waits;
    if (muted != null) this.muted = muted;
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

/// A source that puts items of its own first for a call about a topic, as
/// a unit's Sprechzeit will: what it was asked, and the level's items behind
/// it.
class TopicFirstSource implements CheatSheetSource {
  TopicFirstSource(this.first);

  final List<CheatSheetItem> first;
  final asked = <(CefrLevel, String?)>[];

  @override
  bool onByDefault(CheatSheetLearner learner) =>
      const LevelCheatSheet().onByDefault(learner);

  @override
  Future<CheatSheetPlan> sheetFor(
    CheatSheetLearner learner, {
    String? topic,
  }) async {
    asked.add((learner.level, topic));
    final plan = const LevelCheatSheet().planFor(learner);
    return topic == null ? plan : plan.withFirst(first);
  }
}

/// The tutor page a test has open, and everything behind it.
class TutorPage {
  TutorPage({
    required this.tutor,
    required this.level,
    required this.prefs,
    required this.mic,
  });

  final Tutor tutor;
  final CefrLevel level;
  final CheatSheetPrefs prefs;
  final FakeMic mic;
  final sessions = <FakeSession>[];
  final haptics = <String>[];

  /// Whether their voice may go to OpenAI, and how often they said yes.
  bool voiceAllowed = true;
  int yeses = 0;

  /// The recorded lines the page made a voice for (the gift).
  final lines = <String>[];
  int micPages = 0;

  FakeSession get session => sessions.single;
}

/// Opens the tutor page with the Spickzettel's setup for a learner at
/// [level], on a phone-sized view with [insets] for its bars.
Future<TutorPage> openTutorPage(
  WidgetTester tester, {
  CefrLevel level = CefrLevel.a1,
  Tutor? tutor,
  String? name = 'Ana',
  MicPermission mic = MicPermission.granted,
  ChoiceStore? store,
  bool formal = false,
  Size size = const Size(402, 874),
  EdgeInsets insets = const EdgeInsets.only(top: 62, bottom: 34),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  bool reduceMotion = false,
  bool micPage = true,
  String? topic,
  CallRequest? request,
  bool startOnOpen = false,
  bool withCheatSheet = true,
  CheatSheetSource source = const LevelCheatSheet(),
  bool mission = false,
  SprechzeitOffer? offer,
  LiveAllowance? allowance,
  List<CheatSheetItem> Function(String topic)? missionSheet,
  Future<CallRecord?> Function(String id)? onCallRecord,
  Future<ConversationDetail?> Function(String id)? onConversation,
  bool Function(String id)? onOpenConversation,
  Future<SayAgainRound?> Function(String id, {required bool Function() wanted})?
  sayAgain,
  bool Function(SayAgainRound round)? onSayAgain,
  VoidCallback? onCallEnded,
  bool Function()? onBackToTopics,
  bool Function(String play, String? item)? onBackToPlay,
  PlayGuide? Function(String play)? guideOf,
  MinutesMemory? minutes,
  ReminderDesk? reminder,
  VoidCallback? onWriting,
  bool menuOnOpen = false,
  bool voiceAllowed = true,
  VoidCallback? onTopicTaken,
  LevelDesk? levels,
}) async {
  final who = tutor ?? Tutors.nico;
  final prefs = CheatSheetPrefs(ownerId: 'mia', store: store ?? MemoryStore());
  final page = TutorPage(
    tutor: who,
    level: level,
    prefs: prefs,
    mic: FakeMic(mic),
  )..voiceAllowed = voiceAllowed;
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(
    top: insets.top * 3,
    bottom: insets.bottom * 3,
  );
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
        voiceAllowed: () => page.voiceAllowed,
        onVoiceAllowed: () {
          page.yeses++;
          page.voiceAllowed = true;
        },
        onRequestTaken: onTopicTaken,
        request:
            request ??
            (topic == null
                ? null
                : CallRequest(topic: topic, mission: mission)),
        startOnOpen: startOnOpen,
        offer: offer,
        allowance: allowance,
        missionSheet: missionSheet,
        onCallRecord: onCallRecord,
        onConversation: onConversation,
        onOpenConversation: onOpenConversation,
        sayAgain: sayAgain,
        onSayAgain: onSayAgain,
        onCallEnded: onCallEnded,
        onBackToTopics: onBackToTopics,
        onBackToPlay: onBackToPlay,
        guideOf: guideOf,
        minutes: minutes,
        reminder: reminder,
        onWriting: onWriting,
        menuOnOpen: menuOnOpen,
        level: levels,
        lineVoice: (asset, lipSync, {track}) {
          page.lines.add(asset);
          return SilentVoice(asset, lipSync, track: track);
        },
        titleOf: (id) => id == 'baecker' ? 'Beim Bäcker' : id,
        cheatSheet: withCheatSheet
            ? CheatSheetSetup(
                source: source,
                learner: () async => CheatSheetLearner(
                  level: level,
                  tutorName: who.name,
                  name: name,
                  formal: formal,
                ),
                prefs: prefs,
              )
            : null,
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
Finder get chip => find.byType(CheatSheetButton);
Finder get sheet => find.byType(CheatSheet);
Finder get tiles => find.byType(CheatSheetTile);
Finder get menuButton => find.byType(HubButton);

TutorCharacter face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(find.byType(TutorCharacter));

/// A tap on the orb, and what follows it settled.
Future<void> tapOrb(WidgetTester tester) async {
  await tester.tap(orb);
  await frames(tester, 600);
}

/// The call the page asked for runs.
Future<void> goLive(WidgetTester tester, TutorPage page) async {
  page.session.show(status: LiveStatus.live, tutor: 'Hallo Ana!');
  await frames(tester, 300);
}

/// A tap on the orb, and the call running.
Future<TutorPage> inCall(
  WidgetTester tester, {
  CefrLevel level = CefrLevel.a1,
  Tutor? tutor,
  ChoiceStore? store,
  Brightness brightness = Brightness.light,
  bool reduceMotion = false,
  double textScale = 1,
  Size size = const Size(402, 874),
  EdgeInsets insets = const EdgeInsets.only(top: 62, bottom: 34),
  CheatSheetSource source = const LevelCheatSheet(),
}) async {
  final page = await openTutorPage(
    tester,
    level: level,
    tutor: tutor,
    store: store,
    brightness: brightness,
    reduceMotion: reduceMotion,
    textScale: textScale,
    size: size,
    insets: insets,
    source: source,
  );
  await tapOrb(tester);
  await goLive(tester, page);
  return page;
}

/// The tile of [T]'s kind.
Finder tileOf<T extends CheatSheetItem>() =>
    find.byWidgetPredicate((w) => w is CheatSheetTile && w.item is T);

/// Opens the Spickzettel from its chip.
Future<void> openSheet(WidgetTester tester) async {
  await tester.tap(chip);
  await frames(tester, 700);
}

/// A recorded line's voice, silent: its cues run on the test's clock.
class SilentVoice extends VoiceClip {
  SilentVoice(super.asset, super.lipSync, {super.track});

  final _timers = <Timer>[];
  bool played = false;

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    played = true;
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
