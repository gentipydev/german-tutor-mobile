import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_gate.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/screens/onboarding_screen.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState, Session, User;

/// The real AuthGate, driven through signing out, a session that ends by
/// itself, and another account signing in (its test hooks, `GateHooks`):
/// one learner's notebook never shows to another.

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
  Future<void> signOut() async => end();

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
      Future.error(const NotebookException(NotebookFailure.notFound));

  @override
  void close() => closed = true;
}

class _Run {
  _Run(this.auth);

  final _Auth auth;

  /// The notebooks the gate made, in order, and their data.
  final stores = <NotebookStore>[];
  final sources = <_Notebook>[];

  /// Whom the backend was asked about onboarding, in order.
  final asked = <String>[];
}

/// The gate, signed in as [signedIn] (a saved session) or not. The backend
/// says every learner has done onboarding but the [newLearners]; its answer
/// about one in [holds] waits for that to complete.
Future<_Run> _start(
  WidgetTester tester, {
  String? signedIn,
  Set<String> newLearners = const {},
  Map<String, Completer<void>> holds = const {},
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
              return http.Response(
                jsonEncode({'onboarded': !newLearners.contains(who)}),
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

Future<void> _openNotebook(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Notizbuch'));
  await _frames(tester, 1500);
}

/// From the sign-in page as it opens: its intro, sign-in, the welcome, then
/// the hand-over to the tutor page.
Future<void> _signInAs(WidgetTester tester, _Run run, String user) async {
  run.auth.next = user;
  await tester.pump(const Duration(seconds: 7)); // the intro
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.byType(SignInButton).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: Welcome.end + 550));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump(const Duration(seconds: 2)); // the tutor page's entrance
}

Finder _notes(String owner) => find.text('Notizen von $owner.');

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

  testWidgets('signing out drops the notebook; the next account gets its own', (
    tester,
  ) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester); // the saved session: the tutor page
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    await _openNotebook(tester);
    expect(find.byType(NotebookScreen), findsOneWidget);
    expect(_notes('mia'), findsOneWidget);
    expect(run.stores.single.ownerId, 'mia');

    // Back to the tutor page, and sign out there.
    await tester.tap(find.byTooltip('Zurück'));
    await _frames(tester, 1500);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byTooltip('Sign out'));
    await _frames(tester, 2200); // held a second, then fades to sign-in
    expect(find.byType(SignInScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(run.sources.single.closed, isTrue); // mia's data is gone

    // Another learner signs in: the tutor page, not the notebook; theirs
    // only once they open it.
    await _signInAs(tester, run, 'jan');
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(NotebookScreen), findsNothing);
    await _openNotebook(tester);
    expect(_notes('jan'), findsOneWidget);
    expect(_notes('mia'), findsNothing);
    expect(run.stores.map((s) => s.ownerId), ['mia', 'jan']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a session that ends while the notebook shows fades to sign-in; '
      'the next account never sees that notebook', (tester) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester);
    await _openNotebook(tester);
    expect(_notes('mia'), findsOneWidget);

    // The server refused the session's refresh: gone, as the stream says.
    run.auth.end();
    await _frames(tester, 1000);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(NotebookScreen), findsNothing);
    expect(_notes('mia'), findsNothing);

    // Someone else signs in on this phone: mia's notebook is dropped as the
    // sign-in starts, and they land on the tutor page.
    await _signInAs(tester, run, 'jan');
    expect(run.sources.first.closed, isTrue);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(NotebookScreen), findsNothing);
    await _openNotebook(tester);
    expect(_notes('jan'), findsOneWidget);
    expect(_notes('mia'), findsNothing);
    expect(run.stores.map((s) => s.ownerId), ['mia', 'jan']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the same learner signing in again gets a fresh notebook too', (
    tester,
  ) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester);
    await _openNotebook(tester);
    await tester.tap(find.byTooltip('Zurück'));
    await _frames(tester, 1500);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byTooltip('Sign out'));
    await _frames(tester, 2200);
    await _signInAs(tester, run, 'mia');
    await _openNotebook(tester);
    expect(_notes('mia'), findsOneWidget);
    expect(run.stores, hasLength(2));
    expect(run.sources.first.closed, isTrue);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('after a session ends by itself, the next learner is asked about '
      'onboarding afresh', (tester) async {
    final run = await _start(tester, signedIn: 'mia', newLearners: {'jan'});
    await _launch(tester);
    expect(find.byType(LiveTutorScreen), findsOneWidget); // mia has done it

    run.auth.end(); // a refresh the server refused, not "Sign out"
    await _frames(tester, 1000);
    expect(find.byType(SignInScreen), findsOneWidget);

    // jan is new: the backend is asked about them, and they get onboarding.
    await _signInAs(tester, run, 'jan');
    expect(run.asked, ['mia', 'jan']);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(LiveTutorScreen), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('an answer about the last learner that comes late is ignored', (
    tester,
  ) async {
    final late = Completer<void>();
    final run = await _start(
      tester,
      signedIn: 'mia',
      newLearners: {'jan'},
      holds: {'mia': late},
    );
    await _launch(tester); // the gate stops waiting after 2 s: tutor page
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    run.auth.end();
    await _frames(tester, 1000);

    run.auth.next = 'jan';
    await tester.pump(const Duration(seconds: 7)); // the intro
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(SignInButton).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100)); // jan: not done yet
    late.complete(); // ...and now mia's answer ("done") finally comes
    await tester.pump(const Duration(milliseconds: Welcome.end + 450));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(seconds: 2));
    expect(run.asked, ['mia', 'jan']);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
