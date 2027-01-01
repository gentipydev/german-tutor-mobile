import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_gate.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/learner/voice_consent.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/places/places.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_view.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState, Session, User;

import '../data/fake_backend.dart';

/// The whole app around a feature's own page: the real gate, tutor page, menu
/// and settings, the phone's data in memory, the backend a [FakeBackend]. Only
/// the call itself, the voice and the microphone are stand-ins.
///
///     final app = await openApp(tester, places: const [WalkPlace()],
///         on: {'walk'});
///     await app.fromMenu('Spaziergang');
///
/// The feature's routes: `backend.also['GET /v1/me/walks'] = (request) => …`.
/// [env]: more lines of the `.env`.
/// [appointmentAlerts]: what the gate takes back when a learner goes, or their
/// appointments are switched off; and whose taps it answers.
Future<GateApp> openApp(
  WidgetTester tester, {
  required List<Place> places,
  Set<String> on = const {},
  String level = 'A1',
  FakeBackend? backend,
  List<String> env = const [],
  AppointmentAlerts? appointmentAlerts,
}) async {
  dotenv.loadFromString(
    envString: [
      'ONBOARDING_ALWAYS=false',
      'PLACEMENT_ALWAYS=false',
      ...env,
    ].join('\n'),
  );
  addTearDown(dotenv.clean);
  const recorder = MethodChannel('com.llfbandit.record/messages');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(recorder, (_) async => null);
  addTearDown(() => messenger.setMockMethodCallHandler(recorder, null));
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);

  final server = backend ?? FakeBackend();
  server.features ??= on;
  (server.profile('mia', level: level)['preferences'] as Map)['voice_consent'] =
      VoiceConsent.said(given: true);
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  addTearDown(db.close);
  final alerts = MemoryCallAlerts();
  addTearDown(alerts.tapped.close);
  final auth = _Auth();
  final data = memoryAppData(
    api: server.api(token: () => auth.session?.user.id),
    currentUser: () => auth.session?.user.id,
    database: db,
    can: featuresOf(places),
  );
  final app = GateApp._(tester, server, auth, alerts, data);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: AuthGate(
        data: data,
        hooks: GateHooks(
          places: places,
          auth: app.auth,
          voice: _SilentVoice.new,
          tiltEvents: const Stream.empty(),
          clock: () => DateTime(2026, 12, 17, 14),
          mic: _Mic(),
          callAlerts: alerts,
          appointmentAlerts: appointmentAlerts,
          tutorSession: (lipSync, director) =>
              app.talk = FakeTalk._(lipSync, director, app.calls),
        ),
      ),
    ),
  );
  await app.settle();
  return app;
}

class GateApp {
  GateApp._(this.tester, this.backend, this.auth, this.alerts, this.data);

  final WidgetTester tester;
  final FakeBackend backend;
  final GateAuth auth;

  /// The agreed call's notification: `alerts.tapped.add(null)` taps it.
  final MemoryCallAlerts alerts;
  final AppData data;

  /// What each conversation that was started was asked to be.
  final calls = <CallRequest?>[];

  /// The tutor page's conversation.
  late FakeTalk talk;

  /// Time passes: the database and the backend answer in real time, the pages
  /// move on the test's clock.
  Future<void> settle() async {
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await frames(2500);
    }
  }

  Future<void> frames(int ms) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// The start-up call once more, as at the next start.
  Future<void> refresh() async {
    unawaited(data.learners.refresh('mia'));
    await settle();
  }

  bool get menuOpen =>
      find.byTooltip(HubButton.closeLabel).evaluate().isNotEmpty;

  /// Mia signs out in the settings, and [user] signs in on her phone.
  Future<void> handOver(String user) async {
    await fromMenu('Einstellungen');
    final out = find.text(SettingsScreen.signOut);
    await tester.scrollUntilVisible(
      out,
      100,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    await tester.pump();
    await tester.tap(out);
    await settle();
    (auth as _Auth).next = user;
    await frames(8000); // the page's own greeting
    await tester.tap(find.byType(SignInButton).first);
    await settle();
    await frames(Welcome.end + 1000);
  }

  /// What the menu has, by title, in order.
  List<String> get menu => [
    for (final entry in tester.widget<HubView>(find.byType(HubView)).entries)
      entry.title,
  ];

  Future<void> openMenu() async {
    if (menuOpen) return;
    await tester.tap(find.byTooltip(HubButton.openLabel));
    await frames(1600);
  }

  /// The menu (opened if it isn't), then its card [title].
  Future<void> fromMenu(String title) async {
    await openMenu();
    final card = find.byWidgetPredicate(
      (w) => w is HubCard && w.entry.title == title,
    );
    await tester.ensureVisible(card);
    await tester.pump();
    await tester.tap(card);
    await frames(1500);
  }
}

/// The conversation: only that it was started, and as what. How it goes on, a
/// test says with [becomes].
class FakeTalk extends LiveTutorSession {
  FakeTalk._(TutorLipSync lipSync, ExpressionDirector director, this._calls)
    : super(
        lipSync: lipSync,
        director: director,
        accessToken: () async => null,
      );

  final List<CallRequest?> _calls;

  @override
  Future<void> start() async {
    _calls.add(request);
    request = null;
  }

  void becomes(
    LiveStatus status, {
    LiveRefused? refused,
    LiveLimits? limits,
    String? endedBy,
  }) {
    this
      ..status = status
      ..refused = refused
      ..limits = limits ?? this.limits
      ..endedBy = endedBy;
    notifyListeners();
  }
}

class _Auth implements GateAuth {
  final _changes = StreamController<AuthState>.broadcast();

  static Session _of(String user) => Session(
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

  @override
  Session? session = _of('mia');

  /// Who signs in next; null: nobody can.
  String? next;

  @override
  Stream<AuthState> get changes => _changes.stream;

  @override
  Future<bool> signIn(SignInProvider provider) async {
    final user = next;
    if (user == null) return false;
    session = _of(user);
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
  bool deniedThisRun = false;

  @override
  Future<MicPermission> status() async => MicPermission.granted;

  @override
  Future<bool> request() async => true;

  @override
  Future<bool> openSettings() async => true;
}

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
