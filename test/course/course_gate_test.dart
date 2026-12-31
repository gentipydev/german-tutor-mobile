import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_gate.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/course/course_switches.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/screens/level_check_screen.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/widgets/course/level_check_card.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/screens/probe_screen.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_view.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState, Session, User;

import '../data/fake_backend.dart';
import '../topics/fake_topics.dart';
import '../grammar/fake_grammar.dart';
import 'course_harness.dart' show allThree, unitsOf;
import 'fake_course_state.dart';
import 'fake_sound.dart';
import 'speaking_data_test.dart' show allowanceJson;

/// The real AuthGate with the course (2026-12-17): for a learner whose level
/// has it, the tutor page gets Heute and opens with its menu the first time
/// after the entrance; Heute leads to the topics page at today's unit; a
/// level changed on the phone is the learner's level from then. Without the
/// switch (B1, or a backend that says nothing) the page is as it was.
///
/// The fakes are the gate tests' own (test/auth/auth_gate_test.dart).

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

/// The tutor's recorded voice, silent: its cues run on the clock.
class _SilentVoice extends VoiceClip {
  _SilentVoice(super.asset, super.lipSync, {super.track});

  final _playing = <Timer>[];

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    for (final cue in cues) {
      _playing.add(Timer(cue.at, cue.run));
    }
  }

  @override
  Future<void> stop() async => _quiet();

  @override
  Future<void> dispose() async => _quiet();

  void _quiet() {
    for (final timer in _playing) {
      timer.cancel();
    }
  }
}

/// Probe's microphone as a test speaks into it (2026-12-18: the scene
/// played through the gate to its "Fertig").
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

class _NoPlayer implements TakePlayer {
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

VoiceClip _voice(String asset, TutorLipSync lipSync, {VisemeTrack? track}) =>
    _SilentVoice(asset, lipSync, track: track);

Session _session(String user) => Session(
  accessToken: 'token-$user',
  tokenType: 'bearer',
  user: User(
    id: user,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-09T00:00:00Z',
  ),
);

class _Auth implements GateAuth {
  _Auth({String? signedIn})
    : session = signedIn == null ? null : _session(signedIn);

  @override
  Session? session;

  /// Who the next sign-in signs in as.
  String? next;

  final _changes = StreamController<AuthState>.broadcast();

  @override
  Stream<AuthState> get changes => _changes.stream;

  @override
  Future<bool> signIn(SignInProvider provider) async {
    session = _session(next!);
    _changes.add(AuthState(AuthChangeEvent.signedIn, session));
    return true;
  }

  @override
  Future<void> signOut({bool forGood = false}) async {
    session = null;
    _changes.add(const AuthState(AuthChangeEvent.signedOut, null));
  }
}

class _Mic implements MicAccess {
  @override
  bool get deniedThisRun => false;

  @override
  Future<MicPermission> status() async => MicPermission.granted;

  @override
  Future<bool> request() async => true;

  @override
  Future<bool> openSettings() async => true;
}

/// The tutor page's conversation: the starts asked for.
class _Talk extends LiveTutorSession {
  _Talk(TutorLipSync lipSync, ExpressionDirector director)
    : super(
        lipSync: lipSync,
        director: director,
        accessToken: () async => null,
      );

  int starts = 0;

  /// What each start was about: its topic, and whether a Sprechzeit.
  final startedWith = <(String?, bool)>[];

  @override
  Future<void> start() async {
    starts++;
    startedWith.add((request?.topic, request?.mission ?? false));
    request = null;
  }
}

/// The learner's profile as the gate reads it: the backend's `/v1/me` (one
/// learner), what the phone has of it ([keptMe]), the course's switches as
/// the start-up call gave them, and the word that the phone's copy changed.
class _Learners extends LearnerApi {
  _Learners._(this._box, {required String level, CourseSwitches? switches})
    : switches = switches ?? CourseSwitches.none,
      super(
        client: MockClient((request) => _box.answer!(request)),
        baseUrl: 'http://localhost:8000',
        accessToken: () async => 'token-mia',
        timeout: const Duration(minutes: 1),
      ) {
    profile = {
      'id': 'mia',
      'onboarded': true,
      'level': level,
      'topics': <String>[],
      'preferences': <String, dynamic>{
        'voice_consent': {'given': true, 'version': 3},
      },
      'automatic': LearnerPatch.automaticFor({'level': level}),
    };
    _box.answer = _answer;
  }

  factory _Learners({required String level, CourseSwitches? switches}) =>
      _Learners._(_Box(), level: level, switches: switches);

  final _Box _box;

  /// The backend's answer.
  late Map<String, dynamic> profile;

  /// What `PATCH /v1/me` was sent, in order.
  final patches = <Map<String, dynamic>>[];

  /// Each answer waits for this, when set.
  Completer<void>? hold;

  /// The switches as the phone has them (none: the backend hasn't said).
  CourseSwitches switches;

  /// Whether the phone has the profile yet.
  bool known = true;

  final _changed = StreamController<void>.broadcast();

  Future<http.Response> _answer(http.Request request) async {
    await hold?.future;
    if (request.method == 'PATCH') {
      final patch = jsonDecode(request.body) as Map<String, dynamic>;
      patches.add(patch);
      profile = LearnerPatch.applyPatch(profile, patch);
      profile['automatic'] = LearnerPatch.automaticFor(profile);
      // The phone's copy has it: the gate hears.
      _changed.add(null);
    }
    return http.Response.bytes(
      utf8.encode(jsonEncode(profile)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }

  @override
  CourseSwitches get courseSwitches => switches;

  @override
  Stream<void> get changes => _changed.stream;

  @override
  Map<String, dynamic>? get keptMe => known ? profile : null;

  /// The level changed on the phone (the settings' row, another device's
  /// change read at a refresh).
  void setLevel(String level) {
    profile = {...profile, 'level': level};
    _changed.add(null);
  }

  /// The start-up call's answer came: the switches.
  void say(CourseSwitches now) {
    switches = now;
    _changed.add(null);
  }
}

class _Box {
  Future<http.Response> Function(http.Request)? answer;
}

const _a0a2 = CourseSwitches(levels: {'A0', 'A1', 'A2'});

class _Run {
  _Run(this.auth);

  final _Auth auth;
  final talks = <_Talk>[];
  final topicStores = <TopicStore>[];
  final topicSources = <FakeTopics>[];

  FakeTopics get topics => topicSources.single;
}

/// The gate, signed in as Mia (a saved session) or not, her profile as
/// [learners] has it. [course]: the hook's switches; null: as [learners]
/// says (the backend's).
Future<_Run> _start(
  WidgetTester tester, {
  String? signedIn = 'mia',
  LearnerApi? learners,
  CourseSwitches? course,
  AppData Function(_Auth auth)? data,
  void Function(FakeTopics source)? topics,
  FakeCourseState? state,
  TakeRecorder Function()? takes,
}) async {
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final run = _Run(_Auth(signedIn: signedIn));
  final appData = data?.call(run.auth);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: AuthGate(
        data: appData,
        hooks: GateHooks(
          auth: run.auth,
          learners: learners,
          course: course,
          topicsFor: appData != null
              ? null
              : (owner) {
                  final source = FakeTopics();
                  topics?.call(source);
                  final store = TopicStore(source, ownerId: owner);
                  run.topicSources.add(source);
                  run.topicStores.add(store);
                  return store;
                },
          topicsRandom: () => math.Random(1),
          courseStateFor: state == null ? null : (_) => state,
          voice: _voice,
          takes: takes,
          takePlayer: takes == null ? null : _NoPlayer.new,
          tiltEvents: const Stream.empty(),
          clock: () => DateTime(2026, 12, 17, 14),
          mic: _Mic(),
          tutorSession: (lipSync, director) {
            final talk = _Talk(lipSync, director);
            run.talks.add(talk);
            return talk;
          },
        ),
      ),
    ),
  );
  return run;
}

/// [ms] of 16 ms frames.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// A saved session opening: the backend's answer, the fade to the tutor
/// page and its entrance; then long enough for a menu that opens by itself.
Future<void> _launch(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await _frames(tester, 1200);
  await _frames(tester, 3000);
}

LiveTutorScreen _tutorPage(WidgetTester tester) =>
    tester.widget<LiveTutorScreen>(find.byType(LiveTutorScreen));

bool _menuOpen(WidgetTester tester) =>
    find.byTooltip(HubButton.closeLabel).evaluate().isNotEmpty;

List<String> _menu(WidgetTester tester) => [
  for (final e in tester.widget<HubView>(find.byType(HubView)).entries) e.title,
];

Finder _card(String title) =>
    // (Heute has a card of its own kind since the course's phase 4.)
    title == 'Heute'
    ? find.byType(TodayCard)
    : find.byWidgetPredicate((w) => w is HubCard && w.entry.title == title);

/// The menu (opened if it isn't), then its card [title].
Future<void> _fromMenu(WidgetTester tester, String title) async {
  if (!_menuOpen(tester)) {
    await tester.tap(find.byTooltip(HubButton.openLabel));
    await _frames(tester, 1600);
  }
  await tester.ensureVisible(_card(title).first);
  await tester.pump();
  await tester.tap(_card(title).first);
}

/// The Stufen-Check of the day, tried and not passed (the gate's clock is
/// 2026-12-17, 14:00): the plan leaves it out until tomorrow.
final _triedToday = KeptCard(const {
  'passed': false,
}, DateTime(2026, 12, 17, 9));

TopicsScreen _topicsPage(WidgetTester tester) =>
    tester.widget<TopicsScreen>(find.byType(TopicsScreen));

/// The topics on the topics page.
Set<String> _topicsShown(WidgetTester tester) => {
  for (final card in tester.widgetList<TopicCard>(find.byType(TopicCard)))
    card.topic.id,
};

Set<String> _ids(String level) => {
  for (final t in topicsAt(level)) t['id'] as String,
};

void main() {
  setUp(() {
    dotenv.loadFromString(
      envString: 'ONBOARDING_ALWAYS=false\nPLACEMENT_ALWAYS=false',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    dotenv.clean();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  group('a learner whose level has the course (A1)', () {
    testWidgets('a saved session: the tutor page comes on its stage, then '
        'opens its menu by itself, Heute first with today\'s unit', (
      tester,
    ) async {
      final run = await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
      );
      await tester.pump(const Duration(seconds: 1));
      await _frames(tester, 900);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_menuOpen(tester), isFalse, reason: 'the page comes in first');
      await _frames(tester, 3300);
      expect(_menuOpen(tester), isTrue);
      expect(_menu(tester), ['Heute', 'Themen', 'Notizbuch', 'Einstellungen']);
      // Today: the first station of the level's first unit, with its
      // English for A1.
      expect(find.text('Beim Bäcker · Wörter'), findsOneWidget);
      expect(find.text('At the bakery · Words'), findsOneWidget);
      // No conversation was started for it.
      expect(run.talks.last.starts, 0);
      expect(run.topicStores.single.ownerId, 'mia');
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Heute follows what is done: the next station of the first '
        'unit not finished', (tester) async {
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        topics: (source) => source
          ..progress['baecker'] = progressJson(11, 11)
          ..stations['supermarkt'] = {Station.words},
      );
      await _launch(tester);
      expect(find.text('Im Supermarkt · Dialog'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Heute opens the topics page as the course, and today\'s '
        'unit\'s training by itself once the cards are in', (tester) async {
      final run = await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
      );
      await _launch(tester);
      await tester.tap(_card('Heute'));
      await _frames(tester, 900);
      expect(find.byType(TopicsScreen), findsOneWidget);
      expect(find.byType(LiveTutorScreen), findsNothing);
      final page = _topicsPage(tester);
      expect(page.course, isTrue);
      expect(page.openTopic, 'baecker');
      expect(page.level, CefrLevel.a1);
      // The cards first, then the unit's card grows into its training.
      expect(find.byType(TrainingView), findsNothing);
      await _frames(tester, 1000);
      expect(find.byType(TrainingView), findsOneWidget);
      final training = tester.widget<TrainingView>(find.byType(TrainingView));
      expect(training.detail.topic.id, 'baecker');
      expect(training.course, isTrue);
      expect(find.byType(WordsStepView).hitTestable(), findsOneWidget);
      expect(run.topicStores, hasLength(1), reason: 'the store Heute read');

      // Back closes the training, and it doesn't open again by itself.
      await tester.binding.handlePopRoute();
      await _frames(tester, 3000);
      expect(find.byType(TrainingView), findsNothing);
      expect(find.byType(TopicsScreen), findsOneWidget);
      expect(_topicsShown(tester), _ids('A1'));
      // Leaving it left its words: the unit's first mark is filled, and
      // the backend heard.
      expect(run.topics.stationsSent, [('baecker', Station.words)]);

      // Back again: the tutor page, its menu open as the learner left it,
      // and Heute a station on.
      await tester.binding.handlePopRoute();
      await _frames(tester, 2500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_menuOpen(tester), isTrue);
      expect(_tutorPage(tester).menuOnOpen, isFalse);
      expect(find.text('Beim Bäcker · Dialog'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Themen from the same menu opens the list alone, as the '
        'course', (tester) async {
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
      );
      await _launch(tester);
      await tester.tap(_card('Themen'));
      await _frames(tester, 3500);
      expect(find.byType(TopicsScreen), findsOneWidget);
      expect(_topicsPage(tester).course, isTrue);
      expect(_topicsPage(tester).openTopic, isNull);
      expect(find.byType(TrainingView), findsNothing);
      expect(find.text(TopicCard.upNextLabel), findsOneWidget);
      expect(find.byType(StationMarks), findsNWidgets(unitsOf('A1').length));
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('after Heute, Themen opens the list alone: today\'s unit is '
        'for the visit Heute started', (tester) async {
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
      );
      await _launch(tester);
      await tester.tap(_card('Heute'));
      await _frames(tester, 3500);
      expect(find.byType(TrainingView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _frames(tester, 1500);
      await tester.binding.handlePopRoute();
      await _frames(tester, 2500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      await _fromMenu(tester, 'Themen');
      await _frames(tester, 3500);
      expect(find.byType(TopicsScreen), findsOneWidget);
      expect(_topicsPage(tester).openTopic, isNull);
      expect(find.byType(TrainingView), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('the menu opens by itself once: back from the settings the '
        'page is as the learner left it, and closed it stays closed', (
      tester,
    ) async {
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
      );
      await _launch(tester);
      expect(_menuOpen(tester), isTrue);
      // Closed by the learner: it stays closed.
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await _frames(tester, 1600);
      expect(_menuOpen(tester), isFalse);
      await tester.pump(const Duration(seconds: 6));
      await _frames(tester, 1000);
      expect(_menuOpen(tester), isFalse);
      // To the settings and back: a new tutor page, with no such wish.
      await _fromMenu(tester, 'Einstellungen');
      await _frames(tester, 1500);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Zurück'));
      await _frames(tester, 2500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_tutorPage(tester).menuOnOpen, isFalse);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('after signing in (the entrance): the welcome\'s smile '
        'first, then the menu by itself', (tester) async {
      final run = await _start(
        tester,
        signedIn: null,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
      );
      run.auth.next = 'mia';
      await tester.pump(const Duration(seconds: 7)); // the intro
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(SignInButton).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: Welcome.end + 550));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_tutorPage(tester).menuOnOpen, isTrue);
      expect(_menuOpen(tester), isFalse);
      await _frames(tester, 3200);
      expect(_menuOpen(tester), isTrue);
      expect(_menu(tester).first, 'Heute');
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('without the course', () {
    testWidgets('a B1 learner: no Heute, the menu stays shut, the page '
        'exactly as before', (tester) async {
      // (The grammar cards on the phone make no difference: Grammatik's
      // card is the course's.)
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      await _start(
        tester,
        learners: _Learners(level: 'B1'),
        course: _a0a2,
      );
      await _launch(tester);
      await tester.pump(const Duration(seconds: 4));
      await _frames(tester, 1000);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_menuOpen(tester), isFalse);
      final page = _tutorPage(tester);
      expect(page.today, isNull);
      expect(page.onToday, isNull);
      expect(page.onGrammar, isNull);
      expect(page.menuOnOpen, isFalse);
      expect(page.help, isFalse);
      // Its menu, opened by hand, is the old one.
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      expect(_menu(tester), ['Themen', 'Notizbuch', 'Einstellungen']);
      // And Themen is the page as it was, at their level.
      await tester.tap(_card('Themen'));
      await _frames(tester, 3500);
      expect(_topicsPage(tester).course, isFalse);
      expect(_topicsPage(tester).openTopic, isNull);
      expect(_topicsShown(tester), _ids('B1'));
      expect(find.byType(StationMarks), findsNothing);
      expect(find.text(TopicCard.upNextLabel), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('switches empty (the hook says nobody): an A1 learner gets '
        'neither', (tester) async {
      final run = await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: CourseSwitches.none,
      );
      await _launch(tester);
      await tester.pump(const Duration(seconds: 4));
      await _frames(tester, 1000);
      expect(_menuOpen(tester), isFalse);
      final page = _tutorPage(tester);
      expect((page.today, page.onToday, page.menuOnOpen), (null, null, false));
      // The topics aren't even read for a plan nobody sees.
      expect(run.topicStores, isEmpty);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      expect(_menu(tester), ['Themen', 'Notizbuch', 'Einstellungen']);
      await tester.tap(_card('Themen'));
      await _frames(tester, 3500);
      expect(_topicsPage(tester).course, isFalse);
      expect(find.byType(StationMarks), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a backend that says nothing of a course (no hook): the same', (
      tester,
    ) async {
      await _start(tester, learners: _Learners(level: 'A0'));
      await _launch(tester);
      await tester.pump(const Duration(seconds: 4));
      await _frames(tester, 1000);
      expect(_menuOpen(tester), isFalse);
      final page = _tutorPage(tester);
      expect((page.today, page.onToday, page.menuOnOpen), (null, null, false));
      // (An A0 learner still gets their English.)
      expect(page.help, isTrue);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a level outside the backend\'s switch: A2 with only A0 and '
        'A1 on', (tester) async {
      await _start(
        tester,
        learners: _Learners(level: 'A2'),
        course: const CourseSwitches(levels: {'A0', 'A1'}),
      );
      await _launch(tester);
      expect(_menuOpen(tester), isFalse);
      expect(_tutorPage(tester).today, isNull);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('the switches as the backend says them', () {
    testWidgets('known on the phone at launch: Heute and the menu, with no '
        'hook', (tester) async {
      await _start(
        tester,
        learners: _Learners(level: 'A2', switches: _a0a2),
      );
      await _launch(tester);
      expect(_menuOpen(tester), isTrue);
      expect(_menu(tester).first, 'Heute');
      expect(find.text('Beim Arzt · Wörter'), findsOneWidget);
      // A2: no English under it.
      expect(find.text('At the doctor\'s · Words'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('said only after the page is in: Heute joins the menu', (
      tester,
    ) async {
      final learners = _Learners(level: 'A1');
      await _start(tester, learners: learners);
      await _launch(tester);
      expect(_tutorPage(tester).today, isNull);
      learners.say(_a0a2);
      await _frames(tester, 600);
      expect(_tutorPage(tester).today, isNotNull);
      expect(_tutorPage(tester).onToday, isNotNull);
      if (!_menuOpen(tester)) {
        await tester.tap(find.byTooltip(HubButton.openLabel));
        await _frames(tester, 1600);
      }
      expect(_menu(tester).first, 'Heute');
      expect(find.text('Beim Bäcker · Wörter'), findsOneWidget);
      // Taken back (the way back needs no release): Heute goes.
      learners.say(CourseSwitches.none);
      await _frames(tester, 600);
      expect(_tutorPage(tester).today, isNull);
      expect(_menu(tester), ['Themen', 'Notizbuch', 'Einstellungen']);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('a level changed on the phone', () {
    testWidgets('A1 to B1: the course goes with it, and the topics page '
        'shows B1', (tester) async {
      final learners = _Learners(level: 'A1');
      await _start(tester, learners: learners, course: _a0a2);
      await _launch(tester);
      expect(_menu(tester).first, 'Heute');
      expect(_tutorPage(tester).help, isTrue);

      learners.setLevel('B1');
      await _frames(tester, 600);
      expect(_tutorPage(tester).today, isNull);
      expect(_tutorPage(tester).help, isFalse);
      expect(_menu(tester), ['Themen', 'Notizbuch', 'Einstellungen']);
      await tester.tap(_card('Themen'));
      await _frames(tester, 3500);
      final page = _topicsPage(tester);
      expect(page.level, CefrLevel.b1);
      expect(page.course, isFalse);
      expect(_topicsShown(tester), _ids('B1'));
      expect(find.text(TopicsScreen.ownLevel(TopicLevel.b1)), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('B1 to A2: the course comes with it: Heute for A2\'s first '
        'unit, the topics page as the course', (tester) async {
      final learners = _Learners(level: 'B1');
      await _start(tester, learners: learners, course: _a0a2);
      await _launch(tester);
      expect(_menuOpen(tester), isFalse);
      learners.setLevel('A2');
      await _frames(tester, 800);
      expect(_tutorPage(tester).today, isNotNull);
      await _fromMenu(tester, 'Heute');
      await _frames(tester, 900);
      final page = _topicsPage(tester);
      expect(
        (page.level, page.course, page.openTopic),
        (CefrLevel.a2, true, 'arzt'),
      );
      await _frames(tester, 2600);
      expect(_topicsShown(tester), containsAll(_ids('A2')));
      expect(
        tester.widget<TrainingView>(find.byType(TrainingView)).detail.topic.id,
        'arzt',
      );
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('while the topics page shows: it shows the new level at once', (
      tester,
    ) async {
      final learners = _Learners(level: 'A1');
      await _start(tester, learners: learners, course: _a0a2);
      await _launch(tester);
      await tester.tap(_card('Themen'));
      await _frames(tester, 3500);
      expect(_topicsShown(tester), _ids('A1'));
      learners.setLevel('A0');
      await _frames(tester, 1200);
      expect(_topicsPage(tester).level, CefrLevel.a0);
      expect(_topicsShown(tester), _ids('A0'));
      expect(_topicsPage(tester).course, isTrue);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a copy that isn\'t a learner\'s yet (not onboarded) changes '
        'nothing', (tester) async {
      final learners = _Learners(level: 'A1');
      await _start(tester, learners: learners, course: _a0a2);
      await _launch(tester);
      learners.profile = {
        ...learners.profile,
        'onboarded': false,
        'level': 'B2',
      };
      learners.say(_a0a2);
      await _frames(tester, 600);
      expect(_tutorPage(tester).today, isNotNull);
      expect(_tutorPage(tester).help, isTrue);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('set in the settings\' level row: saved once, and the menu '
        'and the topics follow', (tester) async {
      final learners = _Learners(level: 'A1');
      await _start(tester, learners: learners, course: _a0a2);
      await _launch(tester);
      await tester.tap(_card('Einstellungen'));
      await _frames(tester, 2000);
      expect(find.byType(SettingsScreen), findsOneWidget);
      final row = find.byWidgetPredicate(
        (w) => w is SettingRow && w.label == SettingsScreen.levelLabel,
      );
      final list = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last;
      await tester.scrollUntilVisible(row, 80, scrollable: list);
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: row,
          matching: find.text(SettingsScreen.levelLabel),
        ),
      );
      await _frames(tester, 900);
      Future<void> touch(CefrLevel level) async {
        final option = find.descendant(
          of: row,
          matching: find.byWidgetPredicate(
            (w) => w is SettingOption && w.text == level.label,
          ),
        );
        await tester.scrollUntilVisible(option, 80, scrollable: list);
        await tester.pump();
        await tester.tap(option);
        await _frames(tester, 900);
      }

      // Asked first. The course ends at A2: B1 says so, A2 has nothing to
      // say about it.
      final ends = find.textContaining('Den Kurs gibt es bisher nur bis A2.');
      await touch(CefrLevel.b1);
      expect(find.text('Von A1 zu B1'), findsOneWidget);
      expect(ends, findsOneWidget);
      await touch(CefrLevel.a2);
      expect(find.text('Von A1 zu A2'), findsOneWidget);
      expect(ends, findsNothing);
      expect(learners.patches, isEmpty);
      await tester.tap(find.text('Zu A2 wechseln'));
      await _frames(tester, 1500);
      expect(learners.patches, [
        {'level': 'A2'},
      ]);

      await tester.tap(find.byTooltip('Zurück'));
      await _frames(tester, 2500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_tutorPage(tester).help, isFalse);
      expect(find.text('Beim Arzt · Wörter'), findsOneWidget);
      await _fromMenu(tester, 'Themen');
      await _frames(tester, 3500);
      expect(_topicsPage(tester).level, CefrLevel.a2);
      expect(_topicsShown(tester), _ids('A2'));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  });

  group('with the phone\'s data (the backend\'s start-up call)', () {
    late FakeBackend backend;
    late AppDatabase db;

    setUp(() {
      backend = FakeBackend();
      db = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });
    tearDown(() => db.close());

    AppData Function(_Auth) appData() =>
        (auth) => memoryAppData(
          api: backend.api(token: () => auth.session?.user.id),
          currentUser: () => auth.session?.user.id,
          database: db,
        );

    Future<void> real(WidgetTester tester, [int ms = 60]) =>
        tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));

    /// The gate through its launch with the real repository: the database
    /// and the backend answer in real time, the pages on the test's clock.
    Future<void> launch(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await real(tester);
        await tester.pump(const Duration(milliseconds: 200));
      }
      await _frames(tester, 2500);
      for (var i = 0; i < 4; i++) {
        await real(tester);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await _frames(tester, 2500);
    }

    testWidgets('an A1 learner on a backend with the course on for A0–A2: '
        'Heute with the unit from the phone\'s topics', (tester) async {
      backend.profile('mia', level: 'A1');
      await _start(tester, data: appData());
      await launch(tester);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(backend.calls, contains('GET /v1/bootstrap'));
      expect(_tutorPage(tester).today, isNotNull);
      // The page that came by a fade (a saved session) opened its menu by
      // itself.
      expect(_menuOpen(tester), isTrue);
      expect(_menu(tester).first, 'Heute');
      expect(find.text('Beim Bäcker · Wörter'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('the same learner on a backend with the course off: no '
        'Heute', (tester) async {
      backend
        ..courseLevels = []
        ..limitLevels = []
        ..profile('mia', level: 'A1');
      await _start(tester, data: appData());
      await launch(tester);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      final page = _tutorPage(tester);
      expect((page.today, page.onToday, page.menuOnOpen), (null, null, false));
      expect(_menuOpen(tester), isFalse);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a B1 learner on a backend with the course on for A0–A2: no '
        'Heute', (tester) async {
      backend.profile('mia', level: 'B1');
      await _start(tester, data: appData());
      await launch(tester);
      expect(_tutorPage(tester).today, isNull);
      expect(_menuOpen(tester), isFalse);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('after a call (ten minutes a week)', () {
    late FakeBackend backend;
    late AppDatabase db;
    setUp(() {
      backend = FakeBackend()..profile('mia', level: 'A1');
      db = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });
    tearDown(() => db.close());

    // (The gate's clock: Thursday, 17 December.)
    for (final (what, day, live) in [
      ('today\'s live seconds join its practice', '2026-12-17', 120),
      ('another day\'s don\'t', '2026-12-16', 0),
    ]) {
      testWidgets(what, (tester) async {
        final state = FakeCourseState();
        await _start(
          tester,
          state: state,
          data: (auth) => memoryAppData(
            api: backend.api(token: () => auth.session?.user.id),
            currentUser: () => auth.session?.user.id,
            database: db,
          ),
        );
        Future<void> pass() async {
          for (var i = 0; i < 8; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
            await tester.pump(const Duration(milliseconds: 200));
          }
        }

        await pass();
        await _frames(tester, 2500);
        // Seven of the week's ten minutes are gone, two of them today.
        backend.allowance = allowanceJson(left: 180, used: 120, today: day);
        _tutorPage(tester).onCallEnded!();
        await pass();
        expect(_tutorPage(tester).allowance!.leftSeconds, 180);
        expect(state.days['2026-12-17']?.live ?? 0, live);
        await tester.pump(const Duration(seconds: 3));
      });
    }
  });

  group('Fertig as the bridge to the tutor (phase 3)', () {
    /// Bäcker with every station of its steps done: Probe is next, and the
    /// unit opens at Fertig, where its two cards are.
    Future<_Run> atFertig(WidgetTester tester) async {
      useSound(clips: FakeUnitClips(tutors: {'nico', 'emma'}));
      final steps = TopicList.fromJson(listJson()).topics
          .firstWhere((t) => t.id == 'baecker')
          .stations
          .toSet();
      final run = await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        topics: (source) => source.stations['baecker'] = steps,
      );
      await _launch(tester);
      expect(find.text('Beim Bäcker · Probe'), findsOneWidget);
      await tester.tap(_card('Heute'));
      await _frames(tester, 2200);
      expect(find.byType(FinishView).hitTestable(), findsOneWidget);
      return run;
    }

    testWidgets('its Sprechzeit: the tutor page comes and starts the unit\'s '
        'Sprechzeit by itself', (tester) async {
      final run = await atFertig(tester);
      final card = find.byKey(const ValueKey('sprechzeit-card'));
      await tester.ensureVisible(card);
      await tester.pump();
      expect(find.text('Sprechzeit · 4 Min.'), findsOneWidget);
      await tester.tap(card);
      await _frames(tester, 2500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_tutorPage(tester).request?.mission, isTrue);
      expect(run.talks.last.startedWith, [('baecker', true)]);
      await tester.pump(const Duration(seconds: 3));
    });

    /// From Fertig into the unit's Probe.
    Future<void> intoProbe(WidgetTester tester) async {
      final card = find.byKey(const ValueKey('probe-card'));
      await tester.ensureVisible(card);
      await tester.pump();
      expect(find.text('Probe mit Nico'), findsOneWidget);
      await tester.tap(card);
      await _frames(tester, 1500);
      expect(find.byType(ProbeScreen), findsOneWidget);
      expect(find.text('Nico als Verkäufer'), findsOneWidget);
      expect(find.byType(TopicsScreen), findsNothing);
    }

    /// Back on the Themen list (2026-12-18): no training opens by itself,
    /// the unit's card is on the page.
    Future<void> expectTheList(WidgetTester tester) async {
      expect(find.byType(ProbeScreen), findsNothing);
      expect(find.byType(TopicsScreen), findsOneWidget);
      expect(_topicsPage(tester).openTopic, isNull);
      expect(_topicsPage(tester).showTopic, 'baecker');
      await _frames(tester, 2500);
      expect(find.byType(TrainingView), findsNothing);
      expect(find.byType(FinishView), findsNothing);
      final unit = find.ancestor(
        of: find.text('Beim Bäcker'),
        matching: find.byType(TopicCard),
      );
      expect(unit.hitTestable(), findsOneWidget);
    }

    testWidgets('its Probe: the scene with the tutor; "×" lands on the '
        'Themen list, the unit\'s card on the page, nothing opened', (
      tester,
    ) async {
      await atFertig(tester);
      await intoProbe(tester);
      await tester.tap(find.byTooltip('Schließen'));
      await _frames(tester, 1500);
      await expectTheList(tester);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('back leaves it the same way', (tester) async {
      await atFertig(tester);
      await intoProbe(tester);
      await tester.binding.handlePopRoute();
      await _frames(tester, 1500);
      await expectTheList(tester);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('and so does its "Fertig" at the end: the rehearsal is done, '
        'its mark on the card', (tester) async {
      final takes = _Takes();
      useSound(clips: FakeUnitClips(tutors: {'nico', 'emma'}));
      final steps = TopicList.fromJson(listJson()).topics
          .firstWhere((t) => t.id == 'baecker')
          .stations
          .toSet();
      final run = await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        topics: (source) => source.stations['baecker'] = steps,
        takes: () => takes,
      );
      await _launch(tester);
      await tester.tap(_card('Heute'));
      await _frames(tester, 2200);
      await intoProbe(tester);
      for (
        var i = 0;
        i < 30 && find.text(ProbeScreen.done).evaluate().isEmpty;
        i++
      ) {
        await _frames(tester, 3000);
        if (find.text(ProbeScreen.done).evaluate().isNotEmpty) break;
        if (find.byType(TutorOrb).evaluate().isEmpty) continue;
        await tester.tap(find.byType(TutorOrb));
        await _frames(tester, 100);
        takes.speak();
        await _frames(tester, 300);
        await tester.tap(find.text(ProbeScreen.fits));
        await tester.pump();
      }
      expect(find.text(ProbeScreen.done), findsOneWidget);
      await tester.tap(find.text(ProbeScreen.finish));
      await _frames(tester, 1500);
      await expectTheList(tester);
      final unit = run.topicStores.single.topicOf('baecker')!;
      expect(unit.done, contains(Station.probe));
      final card = tester.widget<TopicCard>(
        find.ancestor(
          of: find.text('Beim Bäcker'),
          matching: find.byType(TopicCard),
        ),
      );
      expect(card.topic.done, contains(Station.probe));
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('the course\'s other pages (phase 4)', () {
    final spoken = {...allThree, Station.sprechzeit};

    testWidgets('Heute\'s review: its page, each answer kept, the time '
        'counted, and a nod back in the menu', (tester) async {
      // (Heute shows one suggestion since 2026-12-18: every unit done and
      // the check tried today, it is the new cards.)
      final state = FakeCourseState(cards: {'check:a1': _triedToday});
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        state: state,
        topics: (source) => source.stations.addAll({
          for (final id in unitsOf('A1')) id: {...spoken},
        }),
      );
      await _launch(tester);
      expect(state.refreshed, 1);
      expect(find.text('Stufen-Check A1'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(TodayCard),
          matching: find.textContaining('Wiederholen · '),
        ),
      );
      await _frames(tester, 2200);
      expect(find.byType(ReviewScreen), findsOneWidget);
      expect(find.byType(LiveTutorScreen), findsNothing);
      final plan = tester.widget<ReviewScreen>(find.byType(ReviewScreen)).plan;
      expect(plan.fresh, 6);
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.text('Zeigen'));
        await _frames(tester, 700);
        await tester.tap(find.text('Gewusst'));
        await _frames(tester, 900);
      }
      expect(find.text(ReviewScreen.finished), findsOneWidget);
      expect(state.cards.keys.where((k) => k != 'check:a1'), hasLength(6));
      expect(state.sent, greaterThan(0));
      await tester.tap(find.text('Fertig'));
      await _frames(tester, 900);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_menuOpen(tester), isTrue);
      expect(_tutorPage(tester).moment, anyOf(isNull, MenuMoment.nod));
      // The day's new cards are done: not offered again today (the next
      // suggestion rises in where they were, once the menu's cards are in).
      await _frames(tester, 3000);
      expect(find.textContaining('Wiederholen · '), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Stufen-Check from Themen: passed another day, the next '
        'level is taken: saved as the course\'s, the tutor proud', (
      tester,
    ) async {
      final learners = _Learners(level: 'A1');
      final state = FakeCourseState(
        cards: {
          'check:a1': KeptCard(const {'passed': true}, DateTime(2026, 12, 10)),
        },
      );
      await _start(
        tester,
        learners: learners,
        course: _a0a2,
        state: state,
        topics: (source) => source.stations.addAll({
          for (final id in unitsOf('A1')) id: {...spoken},
        }),
      );
      await _launch(tester);
      await _fromMenu(tester, 'Themen');
      await _frames(tester, 2500);
      final card = find.byType(LevelCheckCard);
      await tester.ensureVisible(card);
      await tester.pump();
      await tester.tap(card);
      await _frames(tester, 1800);
      expect(find.byType(LevelCheckScreen), findsOneWidget);
      await tester.tap(find.text('Weiter mit A2'));
      await _frames(tester, 400);
      expect(learners.patches.single, {
        'level': 'A2',
        'level_source': 'course',
      });
      await _frames(tester, 2200);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(find.text('Beim Arzt · Wörter'), findsOneWidget);
      final face = tester.widget<TutorCharacter>(find.byType(TutorCharacter));
      expect(face.mood, TutorMood.proud);
      await _frames(tester, 4000);
      expect(
        tester.widget<TutorCharacter>(find.byType(TutorCharacter)).mood,
        isNot(TutorMood.proud),
      );
    });

    testWidgets('no check while a unit is open', (tester) async {
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        state: FakeCourseState(),
        topics: (source) => source.stations.addAll({
          for (final id in unitsOf('A1').take(3)) id: {...spoken},
        }),
      );
      await _launch(tester);
      await _fromMenu(tester, 'Themen');
      await _frames(tester, 2500);
      expect(find.byType(LevelCheckCard), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a grammar card from Heute, practised, and back', (
      tester,
    ) async {
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      // (Heute's one suggestion: every unit done, its Grammatik too, and the
      // check tried today: the grammar card of the last conversations.)
      final state = FakeCourseState(
        cards: {'check:a1': _triedToday},
        patterns: [
          PracticePattern(
            key: 'case.accusative',
            labelDe: 'Akkusativ',
            lastSeenAt: DateTime(2026, 12, 16),
          ),
        ],
      );
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        state: state,
        topics: (source) => source.stations.addAll({
          for (final id in unitsOf('A1')) id: {...spoken, Station.grammar},
        }),
      );
      await _launch(tester);
      await tester.tap(find.text('Grammatik · Akkusativ'));
      await _frames(tester, 2200);
      expect(find.byType(GrammarScreen), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await _frames(tester, 1800);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_menuOpen(tester), isTrue);
      expect(find.text('Grammatik · Akkusativ'), findsOneWidget);
      // Once practised, it has had its day (the next suggestion rises in
      // where it was).
      state.practisedNow('case.accusative');
      await _frames(tester, 700);
      expect(find.text('Grammatik · Akkusativ'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    // Grammatik has its own card in the menu, beside Themen (the piece
    // catalog, 2026-12-18): for who has the course, once the cards are on
    // the phone. It opens the list and closes back to the menu.
    testWidgets('Grammatik from the menu: the list of rules, grown from its '
        'card, and back to the menu', (tester) async {
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        state: FakeCourseState(),
      );
      await _launch(tester);
      expect(_menu(tester), [
        'Heute',
        'Themen',
        'Grammatik',
        'Notizbuch',
        'Einstellungen',
      ]);
      await tester.tap(_card('Grammatik'));
      await _frames(tester, 2500);
      final page = tester.widget<GrammarScreen>(find.byType(GrammarScreen));
      expect(page.openAt, isNull, reason: 'the list, no card opened');
      expect(page.fromCard, isTrue, reason: 'it takes over from its card');
      expect(page.cards.cards, isNotEmpty);
      expect(find.byType(LiveTutorScreen), findsNothing);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await _frames(tester, 1800);
      expect(find.byType(GrammarScreen), findsNothing);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(_menuOpen(tester), isTrue);
      expect(_card('Grammatik'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('no Grammatik card while the cards aren\'t on the phone', (
      tester,
    ) async {
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        state: FakeCourseState(),
      );
      await _launch(tester);
      expect(_menu(tester), ['Heute', 'Themen', 'Notizbuch', 'Einstellungen']);
      await tester.pump(const Duration(seconds: 3));
    });

    // (Until 2026-12-18 Heute's Sprechzeit started the call here. Heute
    // shows one suggestion now, never a Sprechzeit: that is offered under the
    // orb, on the tutor's own page.)
    testWidgets('Heute never starts a call: with a Sprechzeit in the plan it '
        'suggests the next station, and its tap opens Themen', (tester) async {
      final run = await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: _a0a2,
        state: FakeCourseState(),
        topics: (source) => source.stations['baecker'] = {...allThree},
      );
      await _launch(tester);
      final heute = find.byType(TodayCard);
      expect(
        find.descendant(of: heute, matching: find.textContaining('Sprechzeit')),
        findsNothing,
      );
      await tester.tap(heute);
      await _frames(tester, 2500);
      expect(find.byType(TopicsScreen), findsOneWidget);
      expect(run.talks.expand((t) => t.startedWith), isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('the switch off: no Heute, no course state, no review', (
      tester,
    ) async {
      final state = FakeCourseState();
      await _start(
        tester,
        learners: _Learners(level: 'A1'),
        course: CourseSwitches.none,
        state: state,
      );
      await _launch(tester);
      expect(state.refreshed, 0);
      expect(find.byType(TodayCard), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
