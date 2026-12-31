import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_gate.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/say_again.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/outbox.dart' show OpKind;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/mic_lines.dart';
import 'package:german_tutor_mobile/screens/mic_screen.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/screens/onboarding_screen.dart';
import 'package:german_tutor_mobile/screens/placement_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/screens/say_again_screen.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/talk_page.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/voice_consent_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState, Session, User;

import '../course/course_harness.dart' show answer, onFrom, toStep;
import '../data/fake_backend.dart';
import '../topics/fake_topics.dart';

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

/// A session of [user], whose account is [newAccount] (made by this very
/// sign-in) or from days before.
Session _session(String user, {bool newAccount = false}) => Session(
  accessToken: 'token-$user',
  tokenType: 'bearer',
  user: User(
    id: user,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: newAccount
        ? '2026-12-09T13:59:59.980Z'
        : '2026-12-05T08:00:00.000Z',
    lastSignInAt: '2026-12-09T14:00:00.000Z',
  ),
);

/// Sign-in as a test drives it: who signs in next, and a session that ends
/// by itself (a refresh the server refused).
class _Auth implements GateAuth {
  _Auth({String? signedIn})
    : session = signedIn == null ? null : _session(signedIn);

  @override
  Session? session;

  /// Who the next sign-in signs in as, and whether that makes their account.
  String? next;
  bool newAccount = false;

  final _changes = StreamController<AuthState>.broadcast();

  @override
  Stream<AuthState> get changes => _changes.stream;

  @override
  Future<bool> signIn(SignInProvider provider) async {
    session = _session(next!, newAccount: newAccount);
    _changes.add(AuthState(AuthChangeEvent.signedIn, session));
    return true;
  }

  /// Whether the last sign-out was for good (the account is deleted).
  bool? forGood;

  @override
  Future<void> signOut({bool forGood = false}) async {
    this.forGood = forGood;
    end();
  }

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
  Future<WordPage> words({String? before}) async => const WordPage();

  @override
  Future<Practice> practice() async => const Practice();

  @override
  Future<ConversationPage> conversations({String? before}) async =>
      const ConversationPage();

  @override
  Future<ConversationDetail> conversation(String id) => id != 'talk-$owner'
      ? Future.error(const ApiException(ApiFailure.notFound))
      : Future.value(
          ConversationDetail.fromJson({
            'id': id,
            'started_at': '2026-12-09T10:00:00Z',
            'minutes': 5,
            'status': 'done',
            'recap_de': 'Gespräch von $owner.',
            'turns': [
              for (final (seq, text) in const [
                (1, 'Hallo!'),
                (3, 'Gut, danke.'),
              ])
                {'seq': seq, 'speaker': 'learner', 'text': text},
            ],
          }),
        );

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

  /// The topic each start was about (from Themen), or null.
  final startedWith = <String?>[];

  @override
  Future<void> start() async {
    starts++;
    startedWith.add(request?.topic);
  }

  /// A conversation that just ended.
  void talked(String id) {
    for (final now in const [LiveStatus.live, LiveStatus.offline]) {
      limits = LiveLimits(sessionId: id, limitSeconds: 600);
      status = now;
      notifyListeners();
    }
  }
}

/// A learner's sentence to say again, read by the tutor (a tenth of a second).
class _SayAgain implements SayAgainSource {
  _SayAgain(this.owner, this.asked);

  final String owner;
  final List<String> asked;

  @override
  Future<List<SentenceToSay>> ask(String talk) async {
    asked.add('$owner asks for $talk');
    return [
      SentenceToSay(
        ord: 0,
        sentence: 'Satz von $owner.',
        voice: SentenceVoice.ready,
        clip: PackedClip(rate: 24000, samples: 2400, data: Uint8List(1200)),
      ),
    ];
  }

  @override
  Future<List<SentenceToSay>> read(String talk) => ask(talk);

  @override
  Future<void> practised(String talk, int ord) async =>
      asked.add('$owner said $talk $ord');
}

/// The phone's one reminder: when it comes, if one is set.
class _Reminders implements Reminders {
  DateTime? pending;

  @override
  Future<bool> ask() async => true;

  @override
  Future<void> set({
    required DateTime at,
    required String title,
    required String body,
  }) async => pending = at;

  @override
  Future<void> cancel() async => pending = null;
}

/// The phone's own store of a few short strings.
class _Phone implements ChoiceStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

class _Run {
  _Run(this.auth);

  final _Auth auth;
  final mic = _Mic();
  final listener = _Listener();
  final talks = <_Talk>[];
  final reminders = _Reminders();
  final callAlerts = MemoryCallAlerts();
  final appointmentAlerts = MemoryAppointmentAlerts();
  final invitation = MemoryReminders();

  /// What was asked about sentences to say again.
  final sayAgain = <String>[];
  final phone = _Phone();

  /// The notebooks the gate made, in order, and their data.
  final stores = <NotebookStore>[];
  final sources = <_Notebook>[];

  /// The topics' stores the gate made, in order, and their data.
  final topicStores = <TopicStore>[];
  final topicSources = <FakeTopics>[];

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
  bool byCall = false,
  AppData Function(_Auth auth)? data,
}) async {
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final run = _Run(_Auth(signedIn: signedIn))..callAlerts.opened = byCall;
  // With the phone's data, the gate's own profile, notebook and topics.
  final appData = data?.call(run.auth);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: AuthGate(
        data: appData,
        hooks: GateHooks(
          auth: run.auth,
          learners: appData != null
              ? null
              : LearnerApi(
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
                          // (Asked in an earlier run; the first time has
                          // its own test, with the phone's data.)
                          'voice_consent': {'given': true, 'version': 3},
                          if (offered.contains(who))
                            'placement': {'status': 'declined'},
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
          sayAgainFor: (owner) => _SayAgain(owner, run.sayAgain),
          notebookFor: appData != null
              ? null
              : (owner) {
                  final source = _Notebook(owner);
                  final store = NotebookStore(source, ownerId: owner);
                  run.sources.add(source);
                  run.stores.add(store);
                  return store;
                },
          topicsFor: appData != null
              ? null
              : (owner) {
                  final source = FakeTopics();
                  if (owner == 'mia') {
                    // (A topic of her own level, A1: the page shows no
                    // other level since 2026-12-17. It was 'arzt', A2.)
                    source.progress['baecker'] = progressJson(12, 12);
                  }
                  final store = TopicStore(source, ownerId: owner);
                  run.topicSources.add(source);
                  run.topicStores.add(store);
                  return store;
                },
          voice: _voice,
          tiltEvents: const Stream.empty(),
          clock: () => DateTime(2026, 12, 9, 14),
          mic: run.mic,
          micListener: () => run.listener,
          reminders: run.reminders,
          callAlerts: run.callAlerts,
          appointmentAlerts: run.appointmentAlerts,
          invitation: run.invitation,
          cheatSheetStore: run.phone,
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

/// The card after a call offers the sentences. (Their clips are unpacked beside
/// the app's own thread, so in real time.)
Future<void> _sentencesReady(WidgetTester tester) async {
  await _frames(tester, 1500);
  for (var i = 0; i < 300; i++) {
    if (find.text(RecapCard.sayAgain).hitTestable().evaluate().isNotEmpty) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await _frames(tester, 16);
  }
  fail('the sentences never came');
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

Future<void> _openNotebook(WidgetTester tester) async {
  await _fromMenu(tester, 'Notizbuch');
  await _frames(tester, 1500);
}

/// The notebook's ×: from its first page back to the tutor page.
Future<void> _closeNotebook(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.close_rounded));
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

/// The tutor page's gear, then the settings.
Future<void> _openSettings(WidgetTester tester) async {
  await _fromMenu(tester, 'Einstellungen');
  await _frames(tester, 1500);
}

/// From the tutor page: the settings, "Konto löschen", "Endgültig löschen".
Future<void> _deleteAccount(WidgetTester tester) async {
  await _openSettings(tester);
  for (final text in const [DeleteAccount.label, DeleteAccount.delete]) {
    await tester.scrollUntilVisible(
      find.text(text),
      100,
      scrollable: _settingsList.last,
    );
    await _frames(tester, 900);
    await tester.tap(find.text(text));
    await _frames(tester, 900);
  }
}

Finder get _settingsList => find.descendant(
  of: find.byType(SettingsScreen),
  matching: find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  ),
);

/// From the tutor page (or, [open] false, the settings): the settings, down
/// to "Abmelden", and a tap on it.
Future<void> _signOut(WidgetTester tester, {bool open = true}) async {
  if (open) await _openSettings(tester);
  await tester.scrollUntilVisible(
    find.text(SettingsScreen.signOut),
    100,
    scrollable: _settingsList.last,
  );
  await tester.pump();
  await tester.tap(find.text(SettingsScreen.signOut));
}

void main() {
  group('the agreed call\'s notification', () {
    testWidgets('opened the app: the conversation starts by itself', (
      tester,
    ) async {
      final run = await _start(tester, signedIn: 'mia', byCall: true);
      run.mic.now = MicPermission.granted;
      await _launch(tester);
      await _frames(tester, 1500);
      expect(run.talks.last.starts, 1);
    });

    testWidgets('tapped with the notebook open: the tutor page comes and '
        'starts it', (tester) async {
      final run = await _start(tester, signedIn: 'mia');
      run.mic.now = MicPermission.granted;
      await _launch(tester);
      await _fromMenu(tester, 'Notizbuch');
      await _frames(tester, 1500);
      expect(find.byType(NotebookScreen), findsOneWidget);
      run.callAlerts.tapped.add(null);
      await _frames(tester, 3000);
      expect(find.byType(NotebookScreen), findsNothing);
      expect(run.talks.last.starts, 1);
    });

    testWidgets('tapped with the sentences to say again open: they go, and it '
        'starts', (tester) async {
      final run = await _start(tester, signedIn: 'mia');
      run.mic.now = MicPermission.granted;
      await _launch(tester);
      run.talks.single.talked('talk-mia');
      await _sentencesReady(tester);
      await tester.tap(find.text(RecapCard.sayAgain));
      await _frames(tester, 2000);
      expect(find.byType(SayAgainScreen), findsOneWidget);
      run.callAlerts.tapped.add(null);
      await _frames(tester, 3000);
      expect(find.byType(SayAgainScreen), findsNothing);
      expect(run.talks.last.starts, 1);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('nobody signed in: nothing', (tester) async {
      final run = await _start(tester, byCall: true);
      await _launch(tester);
      run.callAlerts.tapped.add(null);
      await _frames(tester, 500);
      expect(run.talks, isEmpty);
    });
  });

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

  test('the topics show only to the learner they were opened for', () {
    expect(AuthGate.showsTopics(open: true, owner: 'mia', user: 'mia'), isTrue);
    expect(
      AuthGate.showsTopics(open: true, owner: 'mia', user: 'jan'),
      isFalse,
    );
    expect(AuthGate.showsTopics(open: true, owner: 'mia', user: null), isFalse);
    expect(
      AuthGate.showsTopics(open: false, owner: 'mia', user: 'mia'),
      isFalse,
    );
    expect(AuthGate.showsTopics(open: true, owner: null, user: 'mia'), isFalse);
  });

  testWidgets('"Themen": the topics page, without a tutor; back to the tutor '
      'page', (tester) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester);
    await _fromMenu(tester, 'Themen');
    await _frames(tester, 1500);
    expect(find.byType(TopicsScreen), findsOneWidget);
    expect(find.byType(TutorCharacter), findsNothing);
    expect(run.topicStores.single.ownerId, 'mia');
    // Her finished topic. (Its check: no "12/14" on a card since
    // 2026-12-17.)
    expect(find.byType(TopicCheck), findsOneWidget);
    await tester.tap(find.byTooltip('Zurück'));
    await _frames(tester, 1500);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(TopicsScreen), findsNothing);
    // Opened again: the same learner's, kept.
    await _fromMenu(tester, 'Themen');
    await _frames(tester, 1500);
    expect(run.topicStores, hasLength(1));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('"Diskutier es live mit Nico" on a preparation\'s Fertig: the '
      'tutor page comes back and starts the conversation about that topic, '
      'once', (tester) async {
    final run = await _start(
      tester,
      signedIn: 'mia',
      levels: const {'mia': 'B1'},
    );
    run.mic.now = MicPermission.granted;
    await _launch(tester);
    await _fromMenu(tester, 'Themen');
    await _frames(tester, 1500);
    final b1 = topicsAt('B1').first;
    await tester.tap(find.text(b1['title_de'] as String));
    await _frames(tester, 1600);
    // To its last step by the pill's dot, and through it to Fertig.
    final detail = TopicDetail.fromJson({
      ...b1,
      'help': false,
      'saved': <String>[],
    });
    final last = detail.steps.length - 1;
    await toStep(tester, last);
    await answer(tester, detail.steps[last]);
    await onFrom(tester, last);
    final discuss = find.text(FinishView.discussLabel('Nico'));
    await tester.scrollUntilVisible(
      discuss,
      200,
      scrollable: find.descendant(
        of: find.byType(FinishView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(discuss);
    await _frames(tester, 1500);
    expect(find.byType(TopicsScreen), findsNothing);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(run.talks.last.startedWith, [b1['id']]);
    // The go was sent as it ended (every step but the last skipped).
    expect(run.topicSources.single.finished.single.$1, b1['id']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('one learner\'s topics never show to another', (tester) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester);
    await _fromMenu(tester, 'Themen');
    await _frames(tester, 1500);
    // (Her finished topic's check, where "12/14" was until 2026-12-17.)
    expect(find.byType(TopicCheck), findsOneWidget);

    // The session ends while the topics show: the sign-in page, and hers
    // are dropped as the next sign-in starts.
    run.auth.end();
    await _frames(tester, 1000);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(TopicsScreen), findsNothing);
    await _signInAs(tester, run, 'jan');
    await tester.pump(const Duration(seconds: 1));
    expect(run.topicSources.first.closed, isTrue);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    await _fromMenu(tester, 'Themen');
    await _frames(tester, 1500);
    expect(run.topicStores.map((s) => s.ownerId), ['mia', 'jan']);
    expect(find.byType(TopicCard), findsNWidgets(topicsAt('A1').length));
    expect(find.byType(TopicCheck), findsNothing); // not hers
    await tester.pump(const Duration(seconds: 3));
  });

  group('with the phone\'s data', () {
    late FakeBackend backend;
    late AppDatabase db;

    Map<String, Map<String, dynamic>> notebookOf(String owner) => {
      '/v1/notebook': {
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
      },
    };

    setUp(() {
      backend = FakeBackend();
      for (final who in ['mia', 'jan']) {
        backend.profile(who, level: 'B1');
        backend.notebook[who] = notebookOf(who);
      }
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

    Future<int> personalRows(WidgetTester tester) async =>
        (await tester.runAsync(
          () async =>
              (await db.select(db.docs).get()).length +
              (await db.select(db.outboxEntries).get()).length,
        ))!;

    Future<Set<String>> owners(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => {for (final d in await db.select(db.docs).get()) d.owner},
        ))!;

    testWidgets('a saved session the phone knows opens at once, then asks '
        'the backend behind it', (tester) async {
      // The phone kept Mia from an earlier run (onboarded).
      await tester.runAsync(() async {
        final earlier = appData()(_Auth(signedIn: 'mia'));
        await earlier.learners.read('mia');
      });
      backend.requests.clear();
      backend.hold = Completer<void>(); // a sleeping backend
      await _start(tester, signedIn: 'mia', data: appData());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const ValueKey('waiting')),
        findsNothing,
        reason: 'no blank wait for the backend',
      );
      await _frames(tester, 2500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      backend.hold!.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(backend.calls, contains('GET /v1/bootstrap'));
      await tester.pump(const Duration(seconds: 3));
    });

    for (final on in [true, false]) {
      testWidgets('the invitation after a long break '
          '${on ? 'is set, and goes with the learner' : 'is off'}', (
        tester,
      ) async {
        backend.features = {if (on) 'invitation'};
        final run = await _start(
          tester,
          signedIn: 'mia',
          data: (auth) => memoryAppData(
            api: backend.api(token: () => auth.session?.user.id),
            currentUser: () => auth.session?.user.id,
            database: db,
            can: const {'invitation'},
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await _frames(tester, 500);
        }
        // (The app's clock: 9 December 2026, 14:00.)
        expect(
          run.invitation.pending?.at,
          on ? DateTime(2027, 1, 6, 14) : null,
        );
        expect(run.invitation.asked, 0);
        run.auth.end();
        await _frames(tester, 1000);
        expect(run.invitation.pending, isNull);
        await tester.pump(const Duration(seconds: 3));
      });
    }

    testWidgets('the first conversation asks whether their voice may go to '
        'OpenAI: a yes is kept, and the settings take it back', (tester) async {
      Object? kept() =>
          (backend.me['mia']!['preferences'] as Map)['voice_consent'];
      Future<void> settles() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();
      }

      Future<void> isKept({required bool given}) async {
        final expected = {'given': given, 'version': 3};
        for (var i = 0; i < 50 && '${kept()}' != '$expected'; i++) {
          await settles();
        }
        expect(kept(), expected);
      }

      Future<void> tapOrb() async {
        await tester.tap(find.byType(TutorOrb));
        await _frames(tester, 600);
      }

      final question = find.byType(VoiceConsentCard);
      final run = await _start(tester, signedIn: 'mia', data: appData());
      run.mic.now = MicPermission.granted;
      await settles();
      await _launch(tester);
      await settles();
      await tapOrb();
      expect(question, findsOneWidget);
      expect(run.talks.last.starts, 0);
      expect(kept(), isNull);
      await tester.tap(find.text(VoiceConsentCard.agree));
      await _frames(tester, 600);
      expect(run.talks.last.starts, 1, reason: 'nothing waits for the save');
      await isKept(given: true);

      // The next conversation starts without a question.
      await tapOrb();
      expect(question, findsNothing);
      expect(run.talks.last.starts, 2);

      // Taken back in the settings, it is asked again.
      await _openSettings(tester);
      await settles();
      for (final text in [
        SettingsScreen.voiceLabel,
        SettingsScreen.voiceDenied,
      ]) {
        await tester.scrollUntilVisible(
          find.text(text),
          100,
          scrollable: _settingsList.last,
        );
        await _frames(tester, 900);
        await tester.tap(find.text(text));
        await _frames(tester, 900);
      }
      await isKept(given: false);
      await tester.tap(find.byTooltip('Zurück')); // to the menu, still open
      await _frames(tester, 1500);
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await _frames(tester, 1200);
      await tapOrb();
      expect(question, findsOneWidget);
      expect(run.talks.last.starts, 0);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('signing out wipes the phone\'s data; the next account '
        'never sees it', (tester) async {
      final run = await _start(tester, signedIn: 'mia', data: appData());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await _launch(tester);
      await _openNotebook(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(_notes('mia'), findsOneWidget);
      expect(await owners(tester), {'mia'});

      await _closeNotebook(tester);
      await tester.pump(const Duration(seconds: 2));
      run.reminders.pending = DateTime(2026, 12, 10, 8);
      run.phone.values['warmup.mia.on'] = 'off';
      await _signOut(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await _frames(tester, 2200);
      // Nobody is reminded of the minutes of someone who has left; how they
      // like their Spickzettel is there when they are back.
      expect(run.reminders.pending, isNull);
      expect(run.phone.values, {'warmup.mia.on': 'off'});
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(
        await personalRows(tester),
        0,
        reason: 'Mia\'s data left with her',
      );

      await _signInAs(tester, run, 'jan');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await _openNotebook(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(_notes('jan'), findsOneWidget);
      expect(_notes('mia'), findsNothing);
      expect(await owners(tester), {'jan'});
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('deleting the account: the backend deletes it, the phone\'s '
        'data and the reminder go, and the sign-in page says so', (
      tester,
    ) async {
      final run = await _start(tester, signedIn: 'mia', data: appData());
      Future<void> settles() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();
      }

      await settles();
      await _launch(tester);
      await settles();
      expect(await personalRows(tester), greaterThan(0));
      run.reminders.pending = DateTime(2026, 12, 10, 8);
      run.phone.values.addAll({
        'warmup.mia.on': 'off',
        'warmup.mia.first.A1': '2',
        'warmup.jan.on': 'on',
      });
      // A change that waits for its next try: signing out sends it at once;
      // for a deleted account there is nobody to send it for.
      final now = DateTime.now();
      await tester.runAsync(
        () => db
            .into(db.outboxEntries)
            .insert(
              OutboxEntriesCompanion.insert(
                owner: 'mia',
                kind: OpKind.mePatch,
                method: 'PATCH',
                path: '/v1/me',
                body: '{"level":"B2"}',
                idemKey: 'waits',
                editedAt: now,
                createdAt: now,
                nextAt: now.add(const Duration(hours: 1)),
              ),
            ),
      );
      backend.requests.clear();

      await _deleteAccount(tester);
      await settles();
      await _frames(tester, 1500);
      await settles();
      await _frames(tester, 1200);
      expect(backend.writes, ['DELETE /v1/me']);
      expect(backend.requests.map((r) => r.method), isNot(contains('PATCH')));
      expect(backend.gone, {'mia'});
      expect(run.auth.forGood, isTrue);
      expect(run.reminders.pending, isNull);
      expect(run.phone.values, {'warmup.jan.on': 'on'});
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text(DeleteAccount.done), findsOneWidget);
      expect(await personalRows(tester), 0);
      await tester.pump(const Duration(seconds: 5)); // the toast goes
      await _frames(tester, 800);
      expect(find.text(DeleteAccount.done), findsNothing);
    });

    testWidgets('an account that could not be deleted stays, with all of it: '
        'signed in, on the settings, which say so', (tester) async {
      final run = await _start(tester, signedIn: 'mia', data: appData());
      Future<void> settles() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();
      }

      await settles();
      await _launch(tester);
      await settles();
      final kept = await personalRows(tester);
      run.reminders.pending = DateTime(2026, 12, 10, 8);
      backend.reachable = false;
      await _deleteAccount(tester);
      await settles();
      await _frames(tester, 2500);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(DeleteAccount.failedText), findsOneWidget);
      expect(find.text(DeleteAccount.done), findsNothing);
      expect(run.auth.session, isNotNull);
      expect(run.reminders.pending, isNotNull);
      expect(await personalRows(tester), kept);

      // The connection is back: now it works.
      backend.reachable = true;
      await tester.tap(find.text(DeleteAccount.delete));
      await _frames(tester, 200);
      await settles();
      await _frames(tester, 1500);
      await settles();
      await _frames(tester, 1200);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(backend.gone, {'mia'});
      expect(await personalRows(tester), 0);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('a session that ends by itself wipes the phone\'s data', (
      tester,
    ) async {
      final run = await _start(tester, signedIn: 'mia', data: appData());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await _launch(tester);
      await _openNotebook(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(await personalRows(tester), greaterThan(0));
      run.reminders.pending = DateTime(2026, 12, 10, 8);
      run.auth.end();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await _frames(tester, 1000);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(await personalRows(tester), 0);
      expect(run.reminders.pending, isNull);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('another account signing in wipes the last learner\'s data '
        'first (a phone left signed out, as with SIGN_IN_ALWAYS)', (
      tester,
    ) async {
      // Mia's data from an earlier run; nobody signed in now.
      await tester.runAsync(() async {
        final earlier = appData()(_Auth(signedIn: 'mia'));
        await earlier.learners.read('mia');
        final docs = await earlier.claim('mia');
        await docs.write(
          'notebook.overview',
          notebookOf('mia')['/v1/notebook']!,
        );
      });
      expect(await owners(tester), {'mia'});
      final run = await _start(tester, data: appData());
      await _signInAs(tester, run, 'jan');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect((await owners(tester)).contains('mia'), isFalse);
      await _openNotebook(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(_notes('jan'), findsOneWidget);
      expect(_notes('mia'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });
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
    await _closeNotebook(tester);
    await tester.pump(const Duration(seconds: 2));
    await _signOut(tester);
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

  group('the notebook', () {
    testWidgets('from the menu, and back with its ×', (tester) async {
      final run = await _start(tester, signedIn: 'mia');
      await _launch(tester);
      final tutor = find.byType(TutorCharacter);
      final face = tester.state(tutor);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      final place = tester.getRect(tutor);

      /// The same face stays where it is, both ways.
      Future<void> stays(int ms) async {
        for (var t = 0; t < ms; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.state(tutor), same(face));
          expect(tester.getRect(tutor), place);
        }
      }

      await _fromMenu(tester, 'Notizbuch');
      await stays(1500);
      expect(find.byType(NotebookScreen), findsOneWidget);
      expect(_notes('mia'), findsOneWidget);
      expect(run.stores.single.ownerId, 'mia');

      await tester.tap(find.byIcon(Icons.close_rounded));
      await stays(1500);
      expect(find.byType(NotebookScreen), findsNothing);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('the card after a conversation leads to that conversation; '
        'the tutor goes there in one motion; × one page at a time', (
      tester,
    ) async {
      final run = await _start(tester, signedIn: 'mia');
      await _launch(tester);
      run.talks.single.talked('talk-mia');
      await _frames(tester, 1500);

      final tutor = find.byType(TutorCharacter);
      final face = tester.state(tutor);
      var was = tester.getRect(tutor);
      final stage = was;
      await tester.tap(find.text(TalkRecap.more));
      for (var t = 0; t < 2500; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.state(tutor), same(face));
        final now = tester.getRect(tutor);
        expect(now.width, lessThanOrEqualTo(was.width + 0.01)); // never back
        expect((now.center - was.center).distance, lessThan(stage.width / 15));
        was = now;
      }
      expect(was.width, lessThan(stage.width / 2)); // in his portrait
      expect(find.byType(TalkPage), findsOneWidget);
      expect(find.text('Gut, danke.'), findsOneWidget);
      expect(run.stores, hasLength(1)); // the card read it there, too

      await tester.tap(find.byIcon(Icons.close_rounded));
      await _frames(tester, 1500);
      expect(find.byType(TalkPage), findsNothing);
      expect(_notes('mia'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await _frames(tester, 1500);
      expect(find.byType(LiveTutorScreen), findsOneWidget);

      // From the menu it opens with its first page again.
      await _openNotebook(tester);
      expect(find.byType(TalkPage), findsNothing);
      expect(_notes('mia'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  testWidgets('"Noch einmal sagen" on that card: the sentences, with the same '
      'tutor in the same place, and back', (tester) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester);
    run.talks.single.talked('talk-mia');
    await _sentencesReady(tester);
    expect(run.sayAgain, ['mia asks for talk-mia']);
    final tutor = find.byType(TutorCharacter);
    final face = tester.state(tutor);
    final stage = tester.getRect(tutor);

    await tester.tap(find.text(RecapCard.sayAgain));
    for (var t = 0; t < 2500; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.state(tutor), same(face));
      expect(tester.getRect(tutor), stage);
    }
    expect(find.byType(SayAgainScreen), findsOneWidget);
    expect(find.text('Satz von mia.'), findsOneWidget);

    await tester.tap(find.byTooltip('Schließen'));
    for (var t = 0; t < 1500; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.state(tutor), same(face));
      expect(tester.getRect(tutor), stage);
    }
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(RecapCard), findsNothing);
    expect(run.sayAgain, hasLength(1)); // nothing was said
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a session that ends while the sentences show: they go', (
    tester,
  ) async {
    final run = await _start(tester, signedIn: 'mia');
    await _launch(tester);
    run.talks.single.talked('talk-mia');
    await _sentencesReady(tester);
    await tester.tap(find.text(RecapCard.sayAgain));
    await _frames(tester, 2000);
    expect(find.byType(SayAgainScreen), findsOneWidget);
    run.auth.end();
    await _frames(tester, 1000);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Satz von mia.'), findsNothing);
    await _signInAs(tester, run, 'jan');
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(SayAgainScreen), findsNothing);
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
    await _closeNotebook(tester);
    await tester.pump(const Duration(seconds: 2));
    await run.appointmentAlerts.set(
      at: DateTime(2026, 12, 28, 10),
      title: 'Nico',
      body: 'Wie war der Termin?',
    );
    await _signOut(tester);
    await _frames(tester, 2200);
    // (The question how their appointment was goes with them.)
    expect(run.appointmentAlerts.pending, isNull);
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

  group('the backend still asleep when the welcome is over', () {
    testWidgets('who signed up before isn\'t asked again: the tutor page, and '
        'what they told once stays', (tester) async {
      final asleep = Completer<void>();
      final run = await _start(
        tester,
        holds: {'mia': asleep},
        levels: {'mia': 'B1'},
      );
      await _signInAs(tester, run, 'mia');
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(LiveTutorScreen), findsOneWidget);

      asleep.complete(); // it wakes, and says that she has answered
      await _frames(tester, 1000);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(run.patches, isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a brand-new account is asked at once', (tester) async {
      final asleep = Completer<void>();
      final run = await _start(
        tester,
        newLearners: {'jan'},
        holds: {'jan': asleep},
      );
      run.auth.newAccount = true;
      await _signInAs(tester, run, 'jan');
      expect(find.byType(OnboardingScreen), findsOneWidget);

      asleep.complete();
      await _frames(tester, 1000);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('who signed up before and never answered is asked the next '
        'time', (tester) async {
      final asleep = Completer<void>();
      final run = await _start(
        tester,
        newLearners: {'jan'},
        holds: {'jan': asleep},
      );
      await _signInAs(tester, run, 'jan');
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      asleep.complete();
      await _frames(tester, 1000);
      run.auth.end();
      await _frames(tester, 1000);
      await _signInAs(tester, run, 'jan');
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  test('an account is new if this sign-in made it', () {
    bool isNew(String made, String? signedIn) => AuthGate.isNewAccount(
      User(
        id: 'mia',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: made,
        lastSignInAt: signedIn,
      ),
    );
    // As Supabase says them: 20 ms apart (Google); Facebook's way back to the
    // app lies between them, some seconds.
    const made = '2026-12-09T14:00:00.000000Z';
    expect(isNew(made, '2026-12-09T14:00:00.020000Z'), isTrue);
    expect(isNew(made, '2026-12-09T14:00:18Z'), isTrue);
    expect(isNew(made, '2026-12-09T14:05:00Z'), isFalse);
    expect(isNew(made, '2027-02-01T09:00:00Z'), isFalse);
    // Not said: nobody is asked twice for that.
    expect(isNew(made, null), isFalse);
    expect(isNew('', '2026-12-09T14:00:00Z'), isFalse);
    expect(AuthGate.isNewAccount(null), isFalse);
  });

  group('the mic page', () {
    testWidgets('the orb without the mic: the mic page, in English too for an '
        'A0 learner (their level from the backend); back with the mic, the '
        'conversation starts', (tester) async {
      final run = await _start(tester, signedIn: 'mia', levels: {'mia': 'A0'});
      await _launch(tester);
      await tester.tap(find.byType(TutorOrb));
      await _frames(tester, 1500);
      expect(find.byType(MicScreen), findsOneWidget);
      expect(run.talks.single.starts, 0);
      await _frames(tester, 600 + 300 + 200);
      expect(find.text(MicLines.ask.text), findsOneWidget);
      expect(find.text(MicLines.ask.hint!), findsOneWidget);
      await _frames(tester, MicLines.ask.chipsAt! + 500);
      await tester.tap(find.text('Mikrofon erlauben'));
      run.mic.now = MicPermission.granted;
      // He listens, hears nothing; the learner goes on anyway.
      await _frames(tester, 1000 + 300 + MicLines.say.end + 250 + 7000);
      await _frames(tester, 420 + MicLines.quiet.end + 600);
      expect(find.text(MicLines.quiet.text), findsOneWidget);
      await tester.tap(find.text('Weiter'));
      await _frames(tester, 1000);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      await _frames(tester, 1200);
      // (From 2026-12-16 to 2026-12-17 a warm-up rose here first; it went,
      // and the conversation starts by itself again.)
      expect(run.talks.last.starts, 1);
    });

    testWidgets('a session that ends on the mic page fades to sign-in; the '
        'next learner lands on the tutor page', (tester) async {
      final run = await _start(tester, signedIn: 'mia');
      await _launch(tester);
      await tester.tap(find.byType(TutorOrb));
      await _frames(tester, 1500);
      expect(find.byType(MicScreen), findsOneWidget);
      run.auth.end();
      await _frames(tester, 1000);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(MicScreen), findsNothing);
      await _signInAs(tester, run, 'jan');
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(find.byType(MicScreen), findsNothing);
    });

    testWidgets('after onboarding, the mic page, with the level just given', (
      tester,
    ) async {
      // Offered the placement check before: straight on.
      final run = await _start(tester, newLearners: {'jan'}, offered: {'jan'});
      await _signInAs(tester, run, 'jan');
      expect(find.byType(OnboardingScreen), findsOneWidget);
      Finder chip(String label) =>
          find.byWidgetPredicate((w) => w is AnswerChip && w.label == label);
      await _frames(tester, 1500);
      await tester.tap(chip('Nur kurz mein Niveau'));
      await _frames(tester, 1800);
      await tester.tap(chip('A1 · Grundlagen'));
      for (var t = 0; t < 12000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(MicScreen).evaluate().isNotEmpty) break;
      }
      expect(find.byType(MicScreen), findsOneWidget);
      expect(
        tester.widget<MicScreen>(find.byType(MicScreen)).level,
        CefrLevel.a1,
      );
      expect(
        tester.widget<MicScreen>(find.byType(MicScreen)).visit,
        MicVisit.afterOnboarding,
      );
      await _frames(tester, 2000);
      expect(find.text(MicLines.ask.text), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('the placement check', () {
    Finder chip(String label) =>
        find.byWidgetPredicate((w) => w is AnswerChip && w.label == label);
    Finder tappable(String text) => find
        .byWidgetPredicate((w) => w is AnswerChip && w.text == text)
        .hitTestable();

    /// Onboarding's short path to [level], until the next page shows.
    Future<void> onboard(WidgetTester tester, String level) async {
      await _frames(tester, 1500);
      await tester.tap(chip('Nur kurz mein Niveau'));
      await _frames(tester, 1800);
      await tester.tap(chip(level));
      for (var t = 0; t < 12000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(OnboardingScreen).evaluate().isEmpty) break;
      }
    }

    testWidgets('after onboarding at A0–B1: offered, declined, then the mic '
        'page; its record is saved after the answers', (tester) async {
      final run = await _start(tester, newLearners: {'jan'});
      await _signInAs(tester, run, 'jan');
      await onboard(tester, 'A1 · Grundlagen');
      expect(find.byType(PlacementScreen), findsOneWidget);
      expect(
        tester.widget<PlacementScreen>(find.byType(PlacementScreen)).level,
        CefrLevel.a1,
      );
      for (var t = 0; t < 10000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (tappable('Lieber nicht').evaluate().isNotEmpty) break;
      }
      tester.widget<AnswerChip>(tappable('Lieber nicht')).onPressed!();
      for (var t = 0; t < 10000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(MicScreen).evaluate().isNotEmpty) break;
      }
      expect(find.byType(MicScreen), findsOneWidget);
      expect(run.patches, hasLength(2));
      expect(run.patches.first['level'], 'A1');
      expect(run.patches.first['onboarded'], isTrue);
      expect(run.patches.last.keys, ['preferences']);
      expect(
        run.patches.last['preferences']['placement']['status'],
        'declined',
      );
      expect(run.patches.last['preferences']['placement']['self_level'], 'A1');
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('B2: no check, the mic page', (tester) async {
      final run = await _start(tester, newLearners: {'jan'});
      await _signInAs(tester, run, 'jan');
      await onboard(tester, 'B2 · Fließend & sicher');
      expect(find.byType(PlacementScreen), findsNothing);
      expect(find.byType(MicScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('if the backend couldn\'t say whether it was offered: no '
        'check', (tester) async {
      final run = await _start(tester, newLearners: {'jan'}, backendDown: true);
      run.auth.newAccount = true;
      await _signInAs(tester, run, 'jan');
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await onboard(tester, 'A2 · Einfache Sätze');
      expect(find.byType(PlacementScreen), findsNothing);
      expect(find.byType(MicScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('PLACEMENT_ALWAYS offers it again', (tester) async {
      dotenv.loadFromString(
        envString: 'ONBOARDING_ALWAYS=false\nPLACEMENT_ALWAYS=true',
      );
      final run = await _start(tester, newLearners: {'jan'}, offered: {'jan'});
      await _signInAs(tester, run, 'jan');
      await onboard(tester, 'A0 · Ganz neu');
      expect(find.byType(PlacementScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
    });
  });

  group('the settings', () {
    testWidgets('read for the signed-in learner, a change saved to their '
        'profile; signing out shows there until it is done', (tester) async {
      final run = await _start(tester, signedIn: 'mia', levels: {'mia': 'A1'});
      await _launch(tester);
      await _openSettings(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      final store = tester
          .widget<SettingsScreen>(find.byType(SettingsScreen))
          .store;
      expect(store.ownerId, 'mia');
      expect(run.asked.last, 'mia');
      // A1: the English help.
      expect(find.text('Changes apply from the next conversation.'), findsOne);

      // Its row opened, then the pick.
      final speedRow = find.byWidgetPredicate(
        (w) => w is SettingRow && w.label == 'Sprechtempo',
      );
      await tester.ensureVisible(speedRow);
      await tester.pump();
      await tester.tap(
        find.descendant(of: speedRow, matching: find.text('Sprechtempo')),
      );
      await _frames(tester, 900);
      final speed = find.descendant(
        of: speedRow,
        matching: find.byWidgetPredicate(
          (w) => w is SettingOption && w.text == 'Normal',
        ),
      );
      await tester.ensureVisible(speed);
      await tester.pump();
      await tester.tap(speed);
      await _frames(tester, 500);
      expect(run.patches.last, {
        'preferences': {'speaking_pace': 'normal'},
      });

      await tester.pump(const Duration(seconds: 3));
      await _signOut(tester, open: false);
      await _frames(tester, 500);
      // Held on the settings, saying so.
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(SettingsScreen.signingOut), findsOneWidget);
      expect(find.byType(SignInScreen), findsNothing);
      await _frames(tester, 1700);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      await tester.pump(const Duration(seconds: 2));

      // The next learner gets their own.
      await _signInAs(tester, run, 'jan');
      await _openSettings(tester);
      expect(
        tester
            .widget<SettingsScreen>(find.byType(SettingsScreen))
            .store
            .ownerId,
        'jan',
      );
      expect(run.asked.last, 'jan');
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a session that ends while the settings show fades to '
        'sign-in; the next account never sees them', (tester) async {
      final run = await _start(tester, signedIn: 'mia');
      await _launch(tester);
      await _openSettings(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      run.auth.end();
      await _frames(tester, 1000);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      await _signInAs(tester, run, 'jan');
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      await _openSettings(tester);
      expect(
        tester
            .widget<SettingsScreen>(find.byType(SettingsScreen))
            .store
            .ownerId,
        'jan',
      );
      await tester.pump(const Duration(seconds: 3));
    });

    test('they show only to their owner, or while that owner signs out', () {
      bool shows(bool open, String? owner, String? user, bool leaving) =>
          AuthGate.showsSettings(
            open: open,
            owner: owner,
            user: user,
            leaving: leaving,
          );
      expect(shows(true, 'mia', 'mia', false), isTrue);
      expect(shows(true, 'mia', 'jan', false), isFalse);
      expect(shows(true, 'mia', 'jan', true), isFalse);
      expect(shows(true, 'mia', null, true), isTrue);
      expect(shows(true, 'mia', null, false), isFalse);
      expect(shows(false, 'mia', 'mia', false), isFalse);
      expect(shows(true, null, 'mia', false), isFalse);
    });
  });
}
