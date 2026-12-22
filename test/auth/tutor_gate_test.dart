import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_gate.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/screens/tutor_choice_screen.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState, Session, User;

/// The real AuthGate with a tutor choice: the carousel first, choosing, the
/// way back, a saved session, "Tutor wechseln". The fakes are the gate tests'
/// own (auth_gate_test.dart).

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

/// Nico's recorded voice, silent: its cues run on the clock as if it played.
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

/// Sign-in as a test drives it: who signs in next, and a session that ends
/// by itself (a refresh the server refused).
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
  Future<void> signOut({bool forGood = false}) async => end();

  /// The session is gone, as the auth stream reports it.
  void end() {
    session = null;
    _changes.add(const AuthState(AuthChangeEvent.signedOut, null));
  }
}

/// One learner's notebook; its recap names them, so the page shows whose it
/// is.
class _Notebook implements NotebookSource {
  _Notebook(this.owner);

  final String owner;
  bool closed = false;

  @override
  Future<NotebookOverview> overview() async => NotebookOverview.fromJson({
    'name': owner,
    'level': 'B1',
    'help': false,
    'stats': {'conversations': 1, 'minutes': 5},
    'latest': {
      'id': 'talk-$owner',
      'started_at': '2026-12-09T10:00:00Z',
      'minutes': 5,
      'status': 'done',
      'recap_de': 'Notizen von $owner.',
    },
  });

  @override
  Future<WordPage> words({String? before, bool savedOnly = false}) async =>
      const WordPage();

  @override
  Future<Practice> practice() async => const Practice();

  @override
  Future<ConversationPage> conversations({String? before}) async =>
      const ConversationPage();

  @override
  Future<ConversationDetail> conversation(String id) =>
      Future.error(const ApiException(ApiFailure.notFound));

  @override
  void close() => closed = true;
}

/// The mic's permission, as the test sets it.
class _Mic implements MicAccess {
  MicPermission now = MicPermission.undetermined;

  @override
  bool get deniedThisRun => false;

  @override
  Future<MicPermission> status() async => now;

  @override
  Future<bool> request() async => true;

  @override
  Future<bool> openSettings() async => true;
}

/// The mic page's mic: opens, and hears nothing.
class _Listener implements MicListener {
  StreamController<MicChunk>? out;
  int closes = 0;

  @override
  Future<Stream<MicChunk>> open() async =>
      (out = StreamController<MicChunk>()).stream;

  @override
  Future<void> close() async {
    if (out == null) return;
    closes++;
    unawaited(out?.close());
    out = null;
  }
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

  @override
  Future<void> start() async => starts++;
}

class _Run {
  _Run(this.auth);

  final _Auth auth;
  final mic = _Mic();
  final listener = _Listener();
  final talks = <_Talk>[];

  /// The notebooks the gate made, in order, and their data.
  final stores = <NotebookStore>[];
  final sources = <_Notebook>[];

  /// Whom the backend was asked about onboarding, in order.
  final asked = <String>[];

  /// What was sent to `PATCH /v1/me`, in order.
  final patches = <Map<String, dynamic>>[];
}

/// The gate, signed in as [signedIn] (a saved session) or not. The backend
/// says every learner has done onboarding but the [newLearners]; its answer
/// about one in [holds] waits for that to complete.
Future<_Run> _start(
  WidgetTester tester, {
  String? signedIn,
  Set<String> newLearners = const {},
  Map<String, Completer<void>> holds = const {},
  Map<String, String> levels = const {},
  Set<String> offered = const {},
  bool backendDown = false,
  TutorChoice? choice,
  Map<String, String> tutors = const {},
}) async {
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final run = _Run(_Auth(signedIn: signedIn));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: AuthGate(
        choice: choice,
        hooks: GateHooks(
          auth: run.auth,
          learners: LearnerApi(
            client: MockClient((request) async {
              final who = request.headers['Authorization']!.replaceFirst(
                'Bearer token-',
                '',
              );
              run.asked.add(who);
              await holds[who]?.future;
              if (request.method == 'PATCH') {
                run.patches.add(
                  jsonDecode(request.body) as Map<String, dynamic>,
                );
              } else if (backendDown) {
                return http.Response('down', 503);
              }
              return http.Response(
                jsonEncode({
                  'onboarded': !newLearners.contains(who),
                  'level': levels[who],
                  'preferences': {
                    'voice_consent': {'given': true, 'version': 1},
                    if (offered.contains(who))
                      'placement': {'status': 'declined'},
                    'tutor': ?tutors[who],
                  },
                }),
                200,
              );
            }),
            baseUrl: 'http://localhost:8000',
            // The signed-in learner's token, as the real API sends it.
            accessToken: () async => run.auth.session?.accessToken,
            // A held answer stays on its way (a slow backend), rather than
            // failing after the real 5 s.
            timeout: const Duration(minutes: 1),
          ),
          notebookFor: (owner) {
            final source = _Notebook(owner);
            final store = NotebookStore(source, ownerId: owner);
            run.sources.add(source);
            run.stores.add(store);
            return store;
          },
          voice: _voice,
          tiltEvents: const Stream.empty(),
          clock: () => DateTime(2026, 12, 9, 14),
          mic: run.mic,
          micListener: () => run.listener,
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

/// A saved session opening: the backend's answer, then the fade to the
/// tutor page and its entrance.
Future<void> _launch(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await _frames(tester, 2500);
}

/// [ms] of 16 ms frames.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// From the tutor page: its menu (unless it's open already, back from a page
/// it led to), then the card [title].
Future<void> _fromMenu(WidgetTester tester, String title) async {
  final menu = find.byTooltip(HubButton.openLabel);
  if (menu.evaluate().isNotEmpty) {
    await tester.tap(menu);
    await _frames(tester, 1600);
  }
  final card = find.byWidgetPredicate(
    (w) => w is HubCard && w.entry.title == title,
  );
  await tester.ensureVisible(card);
  await tester.pump();
  await tester.tap(card);
}

/// The device's store, in memory.
class _Store implements ChoiceStore {
  _Store([Map<String, String>? values]) : values = values ?? {};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

/// A device where [first] leads the carousel, and [chosen] was chosen.
Future<TutorChoice> _device({Tutor? first, Tutor? chosen}) => TutorChoice.load(
  store: _Store({
    'tutors.first': (first ?? Tutors.nico).id,
    if (chosen != null) 'tutors.chosen': chosen.id,
  }),
);

/// Who the page shows now (the face in the middle).
Tutor _onScreen(WidgetTester tester) {
  final faces = tester.widgetList<TutorCharacter>(find.byType(TutorCharacter));
  final figure = faces.last.figure;
  return Tutors.all.firstWhere((t) => t.figure == figure);
}

/// The carousel through its first greeting.
Future<void> _carousel(WidgetTester tester) => _frames(tester, 6000);

/// The tutor page's gear, then the settings.
Future<void> _openSettings(WidgetTester tester) async {
  await _fromMenu(tester, 'Einstellungen');
  await _frames(tester, 1500);
}

/// From the tutor page: the settings, down to "Abmelden", and a tap on it.
Future<void> _signOut(WidgetTester tester) async {
  await _openSettings(tester);
  final list = find.descendant(
    of: find.byType(SettingsScreen),
    matching: find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    ),
  );
  await tester.scrollUntilVisible(
    find.text(SettingsScreen.signOut),
    100,
    scrollable: list.last,
  );
  await tester.pump();
  await tester.tap(find.text(SettingsScreen.signOut));
}

/// Brings the next tutor to the middle.
Future<void> _swipe(WidgetTester tester) async {
  await tester.dragFrom(const Offset(380, 400), const Offset(-260, 0));
  await _frames(tester, 1500);
}

Future<void> _choose(WidgetTester tester, Tutor tutor) async {
  await tester.tap(find.text('Mit ${tutor.name} lernen'));
  await _frames(tester, 700);
}

/// From the sign-in page, the tutor going on from the carousel: the
/// invitation, a sign-in, the welcome, the tutor page.
Future<void> _signIn(WidgetTester tester, _Run run, String user) async {
  run.auth.next = user;
  await _frames(tester, 5000);
  await tester.tap(find.byType(SignInButton).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2500));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'ONBOARDING_ALWAYS=false');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    dotenv.clean();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  test('a device draws who leads once, and keeps it and the choice', () async {
    final store = _Store();
    final drawn = <String>{};
    for (var seed = 0; seed < 12; seed++) {
      final fresh = _Store();
      final device = await TutorChoice.load(
        store: fresh,
        random: math.Random(seed),
      );
      drawn.add(device.order.first.id);
      expect(device.order.toSet(), Tutors.all.toSet());
      expect(fresh.values['tutors.first'], device.order.first.id);
    }
    expect(drawn, {'nico', 'emma'}, reason: 'neither is everyone\'s default');
    final first = await TutorChoice.load(store: store, random: math.Random(1));
    expect(first.chosen, isNull);
    await first.choose(Tutors.emma);
    for (var seed = 0; seed < 5; seed++) {
      final again = await TutorChoice.load(
        store: store,
        random: math.Random(seed),
      );
      expect(again.order, first.order);
      expect(again.chosen, Tutors.emma);
    }
  });

  testWidgets('a store that fails leaves the choice to this run', (
    tester,
  ) async {
    final device = await TutorChoice.load(store: _Broken());
    expect(device.order, hasLength(Tutors.all.length));
    expect(device.chosen, isNull);
    await device.choose(Tutors.emma);
    expect(device.chosen, Tutors.emma);
  });

  testWidgets('a new device: the carousel, then Emma goes on to the sign-in '
      'page as she is, signs the learner in and teaches them; her voice '
      'is asked for from the backend', (tester) async {
    final device = await _device();
    final run = await _start(tester, newLearners: {}, choice: device);
    await _carousel(tester);
    expect(find.byType(TutorChoiceScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.nico);
    await _swipe(tester);
    expect(_onScreen(tester), Tutors.emma);
    final face = tester.getRect(find.byType(TutorCharacter).last);
    await _choose(tester, Tutors.emma);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(TutorChoiceScreen), findsNothing);
    expect(_onScreen(tester), Tutors.emma);
    expect(tester.getRect(find.byType(TutorCharacter)), face);
    expect(
      tester.widget<SignInScreen>(find.byType(SignInScreen)).entry,
      SignInEntry.greeted,
    );
    expect(device.chosen, Tutors.emma);
    await _signIn(tester, run, 'mia');
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.emma);
    expect(run.patches, [
      {
        'preferences': {'tutor': 'emma'},
      },
    ]);
    expect(find.byTooltip(HubButton.openLabel), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('back from the sign-in page to the carousel, the tutor as they '
      'are; then the other one', (tester) async {
    final device = await _device();
    await _start(tester, choice: device);
    await _carousel(tester);
    await _choose(tester, Tutors.nico);
    expect(find.byType(SignInScreen), findsOneWidget);
    await _frames(tester, 1500);
    // Android's back.
    await tester.binding.handlePopRoute();
    await _frames(tester, 600);
    expect(find.byType(TutorChoiceScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.nico);
    expect(
      tester.widget<TutorChoiceScreen>(find.byType(TutorChoiceScreen)).arrival,
      ChoiceArrival.back,
    );
    await _frames(tester, 1500);
    await _swipe(tester);
    await _choose(tester, Tutors.emma);
    expect(_onScreen(tester), Tutors.emma);
    expect(device.chosen, Tutors.emma);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a saved session on a device that hasn\'t chosen: the '
      'backend\'s choice, remembered on the device', (tester) async {
    final device = await _device();
    await _start(
      tester,
      signedIn: 'mia',
      choice: device,
      tutors: {'mia': 'emma'},
    );
    await _launch(tester);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.emma);
    expect(device.chosen, Tutors.emma);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a saved session on a device that has: the device\'s', (
    tester,
  ) async {
    final device = await _device(chosen: Tutors.nico);
    await _start(
      tester,
      signedIn: 'mia',
      choice: device,
      tutors: {'mia': 'emma'},
    );
    await _launch(tester);
    expect(_onScreen(tester), Tutors.nico);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('signed out with a choice: the carousel opens on that tutor, '
      'without the nudge', (tester) async {
    final device = await _device(chosen: Tutors.emma);
    final run = await _start(tester, signedIn: 'mia', choice: device);
    await _launch(tester);
    expect(_onScreen(tester), Tutors.emma);
    await _signOut(tester);
    await _frames(tester, 2200);
    expect(find.byType(TutorChoiceScreen), findsOneWidget);
    final carousel = tester.widget<TutorChoiceScreen>(
      find.byType(TutorChoiceScreen),
    );
    expect(carousel.nudges, isFalse);
    expect(carousel.tutors[carousel.first].tutor, Tutors.emma);
    await _carousel(tester);
    expect(_onScreen(tester), Tutors.emma);
    expect(run.patches, isEmpty);
  });

  testWidgets('"Tutor wechseln": the carousel with whoever teaches in the '
      'middle; Emma welcomes the learner and teaches from then on; the '
      'notebook stays theirs', (tester) async {
    final device = await _device(chosen: Tutors.nico);
    final run = await _start(tester, signedIn: 'mia', choice: device);
    await _launch(tester);
    expect(_onScreen(tester), Tutors.nico);
    await _openSettings(tester);
    await tester.tap(find.text(SettingsScreen.switchTutor));
    await _frames(tester, 1500);
    expect(find.byType(TutorChoiceScreen), findsOneWidget);
    expect(find.text('Bei Nico bleiben'), findsOneWidget);
    await _swipe(tester);
    await _choose(tester, Tutors.emma);
    final welcome = tester.widget<SignInScreen>(find.byType(SignInScreen));
    expect(welcome.entry, SignInEntry.welcoming);
    await _frames(tester, 600);
    expect(find.text('Herzlich willkommen!'), findsOneWidget);
    await _frames(tester, 3000);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.emma);
    expect(device.chosen, Tutors.emma);
    expect(run.patches, [
      {
        'preferences': {'tutor': 'emma'},
      },
    ]);
    await _fromMenu(tester, 'Notizbuch');
    await _frames(tester, 1500);
    expect(find.text('Notizen von mia.'), findsOneWidget);
    expect(_onScreen(tester), Tutors.emma);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('"Bei Nico bleiben": back to the settings, nothing changed; '
      'and from there to the tutor page', (tester) async {
    final device = await _device(chosen: Tutors.nico);
    final run = await _start(tester, signedIn: 'mia', choice: device);
    await _launch(tester);
    await _openSettings(tester);
    await tester.tap(find.text(SettingsScreen.switchTutor));
    await _frames(tester, 1500);
    await tester.tap(find.text('Bei Nico bleiben'));
    await _frames(tester, 1500);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.nico);
    await tester.tap(find.byTooltip('Zurück'));
    await _frames(tester, 1500);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(_onScreen(tester), Tutors.nico);
    expect(run.patches, isEmpty);
    expect(device.chosen, Tutors.nico);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('without a choice the gate is as it was: Nico, no carousel, no '
      'button to switch', (tester) async {
    final run = await _start(tester);
    await _frames(tester, 1000);
    expect(find.byType(TutorChoiceScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    run.auth.next = 'mia';
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(SignInButton).first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    await _openSettings(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(SettingsScreen.switchTutor), findsNothing);
    expect(run.patches, isEmpty);
    await tester.pump(const Duration(seconds: 3));
  });
}

/// A store that can't.
class _Broken implements ChoiceStore {
  @override
  Future<String?> read(String key) => Future.error(StateError('no disk'));

  @override
  Future<void> write(String key, String value) =>
      Future.error(StateError('no disk'));

  @override
  Future<void> remove(String key) => Future.error(StateError('no disk'));
}
