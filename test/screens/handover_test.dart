import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/notebook/demo_notebook.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/lesson_screen.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/onboarding_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_view.dart';
import 'package:german_tutor_mobile/widgets/orb_waves.dart';
import 'package:german_tutor_mobile/widgets/page_switch.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../topics/fake_topics.dart';

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

/// Nico's recorded voice, silent: loads, and runs its cues on the clock as
/// if the clip played from the moment it's asked to.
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

/// The tutor page's conversation, as a test sets it: its status, captions
/// and errors, and the starts asked for.
class _Session extends LiveTutorSession {
  _Session(TutorLipSync lipSync, ExpressionDirector director)
    : super(
        lipSync: lipSync,
        director: director,
        accessToken: () async => null,
      );

  int starts = 0;

  @override
  Future<void> start() async => starts++;

  void show({
    LiveStatus? status,
    String? tutor,
    String? student,
    String? error,
  }) {
    if (status != null) this.status = status;
    if (tutor != null) tutorCaption = tutor;
    if (student != null) studentCaption = student;
    this.error = error;
    notifyListeners();
  }
}

/// The learner's settings on a backend that answers at once.
class _SettingsBackend implements SettingsSource {
  final saved = <Map<String, Object?>>[];

  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson(const {'level': 'B1', 'topics': <String>[]});

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async {
    saved.add(patch);
    return readSettings();
  }
}

/// Stands in for the auth gate: the sign-in page until its welcome is over,
/// then onboarding if [onboard], then the tutor page, all showing one Nico
/// ([presence]), through a [PageSwitch] that hands over after the welcome
/// and after onboarding, and fades otherwise. The tutor page opens the
/// notebook and the settings, each handed over both ways, as `AuthGate`
/// does.
class _Gate extends StatefulWidget {
  const _Gate({
    required this.presence,
    this.signedIn = false,
    this.onboard = false,
    this.sessions,
  });

  final TutorPresence presence;
  final bool signedIn;
  final bool onboard;

  /// Gets each tutor page's conversation, when a test sets it.
  final List<_Session>? sessions;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  late bool _signedIn = widget.signedIn;
  late bool _onboarding = false;
  bool _handOver = false;
  final answers = <LearnerProfile>[];
  bool _notebook = false;
  NotebookStore? store;
  bool _settings = false;
  SettingsStore? settingsStore;
  bool _topics = false;
  TopicStore? topicsStore;
  final settingsBackend = _SettingsBackend();

  @override
  void dispose() {
    store?.dispose();
    settingsStore?.dispose();
    topicsStore?.dispose();
    super.dispose();
  }

  void signOut() => setState(() {
    _signedIn = false;
    _handOver = false;
  });

  void _handOn(VoidCallback change) {
    setState(() {
      change();
      _handOver = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _handOver = false);
  }

  @override
  Widget build(BuildContext context) => PageSwitch(
    handOver: _handOver,
    child: !_signedIn
        ? SignInScreen(
            key: const ValueKey('sign-in'),
            presence: widget.presence,
            onSignIn: (_) async => true,
            onWelcomed: () => _handOn(() {
              _signedIn = true;
              _onboarding = widget.onboard;
            }),
            clock: () => DateTime(2026, 11, 29, 14),
            tiltEvents: const Stream.empty(),
            voice: _voice,
          )
        : _onboarding
        ? OnboardingScreen(
            key: const ValueKey('onboarding'),
            presence: widget.presence,
            onDone: (profile) => _handOn(() {
              answers.add(profile);
              _onboarding = false;
            }),
            voice: _voice,
          )
        : _notebook
        ? NotebookScreen(
            key: const ValueKey('notebook'),
            presence: widget.presence,
            store: store!,
            onClose: () => _handOn(() => _notebook = false),
          )
        : _topics
        // No tutor there: in at once under the menu card's cover; back with a
        // fade, into the menu.
        ? TopicsScreen(
            key: const ValueKey('topics'),
            store: topicsStore!,
            arrival: TopicsArrival.fromCard,
            onClose: () => setState(() {
              widget.presence.handedOverPlace = TutorPlace.portrait;
              _topics = false;
            }),
          )
        : _settings
        ? SettingsScreen(
            key: const ValueKey('settings'),
            presence: widget.presence,
            store: settingsStore!,
            onClose: () => _handOn(() => _settings = false),
          )
        : LiveTutorScreen(
            key: const ValueKey('tutor'),
            presence: widget.presence,
            onNotebook: () {
              store ??= NotebookStore(
                DemoNotebook(reviewPolls: 0, delay: Duration.zero),
                ownerId: 'mia',
              );
              _handOn(() => _notebook = true);
              return true;
            },
            onSettings: () {
              settingsStore ??= SettingsStore(settingsBackend, ownerId: 'mia');
              _handOn(() => _settings = true);
              return true;
            },
            onTopics: () {
              topicsStore ??= TopicStore(FakeTopics(), ownerId: 'mia');
              _handOn(() => _topics = true);
              return true;
            },
            session: widget.sessions == null
                ? null
                : (lipSync, director) =>
                      _Session(lipSync, director)..let(widget.sessions!.add),
          ),
  );
}

extension<T> on T {
  T let(void Function(T) use) {
    use(this);
    return this;
  }
}

Finder _chip(String label) =>
    find.byWidgetPredicate((w) => w is AnswerChip && w.label == label);

/// The tutor page's menu button, while the menu is closed, and while open.
Finder get _menu => find.byTooltip(HubButton.openLabel);
Finder get _closeMenu => find.byTooltip(HubButton.closeLabel);

/// The menu's card for [title].
Finder _card(String title) =>
    find.byWidgetPredicate((w) => w is HubCard && w.entry.title == title);

/// Opens the tutor page's menu, all the way.
Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(_menu);
  for (var t = 0; t < 1600; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Closes the tutor page's menu, all the way.
Future<void> _shutMenu(WidgetTester tester) async {
  await tester.tap(_closeMenu);
  for (var t = 0; t < 1600; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// [home] on a phone-sized view (iPhone 17 Pro Max), with the learner's
/// text at [textScale].
Future<void> _show(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(440, 956),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

Finder get _nico => find.byType(TutorCharacter);

TutorCharacter _face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(_nico);

TutorOrb _orb(WidgetTester tester) =>
    tester.widget<TutorOrb>(find.byType(TutorOrb));

/// The words that used to ask for the tap that starts a conversation.
Finder get _askForTap => find.textContaining('Tap the mic');

/// What glows around the orb now.
OrbLight _light(WidgetTester tester) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(TutorOrb),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((w) => w.painter)
    .whereType<OrbWavesPainter>()
    .single
    .light();

/// Whether an answer's wave, brighter than any of the orb's own, is out.
bool _answering(WidgetTester tester) =>
    _light(tester).waves.any((w) => w.strength > 1);

/// How far [finder] has faded in (its least faded-in ancestor).
double _opacity(WidgetTester tester, Finder finder) => tester
    .widgetList<FadeTransition>(
      find.ancestor(of: finder, matching: find.byType(FadeTransition)),
    )
    .map((f) => f.opacity.value)
    .fold(1.0, (a, b) => a < b ? a : b);

/// The page switch's own fade.
double _pageOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find
          .descendant(
            of: find.byType(PageSwitch),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  testWidgets('after the welcome the tutor page takes Nico over as he is: '
      'the same face, in the same place and mood', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    await _show(tester, _Gate(presence: presence));
    await tester.pump(const Duration(seconds: 7)); // the intro
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(SignInButton).first);
    await tester.pump();

    // He has said it; a beat later his words leave. Nearly gone:
    await tester.pump(const Duration(milliseconds: Welcome.end + 550));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SignInScreen), findsOneWidget);
    final face = tester.state(_nico);
    final place = tester.getRect(_nico);
    // The welcome has settled into a friendly, encouraging face.
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_face(tester).calm, isTrue);
    expect(presence.look.natural, isTrue);

    // Gone: the tutor page takes over in the same frame. One Nico, the very
    // same face (not a new one that would start from rest), in the same
    // place and the same mood; the page itself doesn't fade.
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(_nico, findsOneWidget);
    expect(tester.state(_nico), same(face));
    expect(tester.getRect(_nico), place);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_face(tester).look, same(presence.look));
    expect(_pageOpacity(tester), 1);
    expect(presence.handedOverMood, isNull);
    // The tutor page's own manner: the lesson's blinks and look.
    expect(_face(tester).calm, isFalse);
    expect(presence.look.natural, isFalse);

    // Only the tutor's controls come in: the orb, then the toolbar. The orb
    // asks for the tap by itself, with no words.
    final orb = find.byType(TutorOrb);
    final toolbar = _menu;
    expect(toolbar, findsOneWidget);
    expect(_opacity(tester, orb), 0);
    expect(_opacity(tester, toolbar), 0);
    expect(_orb(tester).state, OrbState.inviting);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_opacity(tester, orb), greaterThan(_opacity(tester, toolbar)));
    expect(_askForTap, findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester, orb), 1);
    expect(_opacity(tester, toolbar), 1);
    expect(_askForTap, findsNothing);
    expect(tester.getRect(_nico), place);

    // He keeps that face, eyes on the learner, past the controls' entrance...
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(presence.look.autoGlances, isFalse);
    // ...then the smile relaxes on its own, and idle life begins.
    await tester.pump(const Duration(milliseconds: 400));
    expect(_face(tester).mood, TutorMood.neutral);
    expect(presence.look.autoGlances, isTrue);
    expect(tester.state(_nico), same(face));
  });

  for (final brief in const [false, true]) {
    testWidgets('a learner new to onboarding '
        '(${brief ? 'only their level' : 'all three questions'}): it takes '
        'Nico over after the welcome, as he is, with no mic under him; after '
        'it the tutor page takes him over, attentive, and brings the mic in', (
      tester,
    ) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      await _show(tester, _Gate(presence: presence, onboard: true));
      await tester.pump(const Duration(seconds: 7)); // the intro
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(SignInButton).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: Welcome.end + 550));
      await tester.pump(const Duration(milliseconds: 300));
      final face = tester.state(_nico);
      final place = tester.getRect(_nico);
      final gate = tester.state<_GateState>(find.byType(_Gate));
      final orb = find.byType(TutorOrb);

      // The welcome's words are gone: onboarding takes over in the same
      // frame.
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(SignInScreen), findsNothing);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(_nico, findsOneWidget);
      expect(tester.state(_nico), same(face));
      expect(tester.getRect(_nico), place);
      expect(_face(tester).mood, TutorMood.encouraging);
      expect(_pageOpacity(tester), 1);

      // A frame at a time (the page moves on as its words leave). On every
      // one: the same Nico in the same place, no words asking for a tap, and
      // no mic until the answers are handed over.
      Future<void> frames(int ms) async {
        for (var t = 0; t < ms; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.state(_nico), same(face));
          expect(tester.getRect(_nico), place);
          expect(_askForTap, findsNothing);
          if (gate.answers.isEmpty) expect(orb, findsNothing);
        }
      }

      // A breath, in the friendly face the welcome settled into; then the
      // bridge.
      await frames(880);
      expect(_opacity(tester, find.text(OnboardingLine.bridge.text)), 0);
      expect(_face(tester).mood, TutorMood.encouraging);
      // Until the bridge's answers are all in: they start 100 ms before
      // "Darf" and take 410 ms (2200 on the first takes).
      await frames(OnboardingLine.bridge.chipsAt! + 730);
      expect(_opacity(tester, find.text(OnboardingLine.bridge.text)), 1);
      await tester.tap(_chip(brief ? 'Nur kurz mein Niveau' : 'Klar, gerne!'));
      await frames(1800);
      expect(find.text(OnboardingLine.level.text), findsOneWidget);
      // He replies to each answer, wrapping up with the last: the same Nico
      // all the while, and still no mic.
      Future<void> replies(OnboardingLine line) async {
        await frames(420 + line.end + 550 + 400);
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(gate.answers, isEmpty);
      }

      await tester.tap(_chip('B1 · Alltag & Gespräche'));
      if (!brief) {
        await replies(OnboardingLine.levelB1);
        await frames(1800);
        await tester.tap(_chip('Leben & Alltag'));
        await frames(500);
        await tester.tap(find.text('Weiter'));
        await replies(OnboardingLine.goalsReplyB);
        await frames(1800);
        await tester.tap(_chip('Klare Erklärungen'));
        await frames(500);
        await tester.tap(find.text('Weiter'));
      }
      // His reply to the last answer is the closing line; a beat, then his
      // words leave...
      final closing = brief ? OnboardingLine.closingB1 : OnboardingLine.closing;
      await frames(420 + closing.end + 650 + 250);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      // He has settled back to attentive.
      expect(_face(tester).mood, TutorMood.attentive);
      expect(gate.answers, isEmpty);

      // ...and the tutor page takes him over, in the same frame, as he is;
      // only then does the mic come in, inviting.
      for (var t = 0; gate.answers.isEmpty && t < 400; t += 16) {
        await frames(16);
      }
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(gate.answers, [
        LearnerProfile(
          cefrLevel: CefrLevel.b1,
          goals: [if (!brief) LearningGoal.dailyLife],
          learningStyles: [if (!brief) LearningStyle.clearExplanations],
        ),
      ]);
      expect(_face(tester).mood, TutorMood.attentive);
      expect(_face(tester).calm, isFalse);
      expect(_pageOpacity(tester), 1);
      expect(_opacity(tester, orb), lessThan(0.2)); // not there yet
      await tester.pump(const Duration(milliseconds: 150));
      expect(_opacity(tester, orb), inExclusiveRange(0.0, 1.0));
      expect(_orb(tester).state, OrbState.inviting);
      await tester.pump(const Duration(milliseconds: 700));
      expect(_opacity(tester, orb), 1);
      expect(_askForTap, findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_face(tester).mood, TutorMood.neutral);
      expect(tester.getRect(_nico), place);
    });
  }

  testWidgets('signing out fades the tutor page out, then the sign-in page '
      'in: never both, never two Nicos', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    await _show(tester, _Gate(presence: presence, signedIn: true));
    await tester.pump(const Duration(seconds: 2));
    expect(_face(tester).mood, TutorMood.neutral);

    tester.state<_GateState>(find.byType(_Gate)).signOut();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    expect(_pageOpacity(tester), inExclusiveRange(0.0, 1.0));
    expect(_nico, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(LiveTutorScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(_nico, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_pageOpacity(tester), 1);
    // The intro starts afresh: busy, looking up and aside, glances off.
    expect(presence.look.autoGlances, isFalse);
    expect(presence.look.target.dx, greaterThan(0.3));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('opened on its own (a saved session), the tutor page shows '
      'Nico at rest and brings its controls in', (tester) async {
    await _show(tester, const LiveTutorScreen());
    expect(_face(tester).mood, TutorMood.neutral);
    expect(_face(tester).look!.autoGlances, isTrue);
    expect(_opacity(tester, find.byType(TutorOrb)), 0);
    await tester.pump(const Duration(milliseconds: 700));
    expect(_opacity(tester, find.byType(TutorOrb)), 1);
    expect(_opacity(tester, _menu), 1);
  });

  testWidgets('with reduce motion the tutor page is in place at once', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _show(tester, const LiveTutorScreen());
    expect(_opacity(tester, find.byType(TutorOrb)), 1);
    expect(_opacity(tester, _menu), 1);
  });

  testWidgets('"Themen": no tutor there. Its card in the menu grows into '
      'the page, solid, and the topics take over from it at once, under its '
      'cover, which dissolves; back, the tutor page fades in with the menu '
      'open', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    await _show(tester, _Gate(presence: presence, signedIn: true));
    await tester.pump(const Duration(seconds: 2));
    double shown() => tester
        .widget<FadeTransition>(
          find
              .descendant(
                of: find.byType(PageSwitch),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    await _openMenu(tester);
    final portrait = tester.getRect(_nico);
    final card = tester.getRect(_card('Themen'));
    await tester.tap(_card('Themen'));
    await tester.pump();
    // The tutor page is still there and takes no taps (the orb mustn't
    // start a call on its way out); the card grows from where it was.
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(
      tester
          .widgetList<IgnorePointer>(
            find.descendant(
              of: find.byType(LiveTutorScreen),
              matching: find.byType(IgnorePointer),
            ),
          )
          .any((i) => i.ignoring),
      isTrue,
    );
    await tester.pump(const Duration(milliseconds: 16));
    final growing = find.descendant(
      of: find.byType(LiveTutorScreen),
      matching: find.byType(ClipRRect),
    );
    expect(growing, findsWidgets);
    var last = card.width;
    for (var t = 0; t < 1000; t += 16) {
      if (find.byType(TopicsScreen).evaluate().isNotEmpty) break;
      // Nothing fades while it grows.
      expect(shown(), 1);
      await tester.pump(const Duration(milliseconds: 16));
      if (find.byType(LiveTutorScreen).evaluate().isEmpty) break;
      final now = tester
          .widgetList<Positioned>(
            find.descendant(
              of: find.byType(LiveTutorScreen),
              matching: find.byType(Positioned),
            ),
          )
          .map((p) => p.width ?? 0)
          .fold(0.0, (a, b) => a > b ? a : b);
      expect(now, greaterThanOrEqualTo(last - 0.001));
      last = now;
    }
    // The topics, at once, no fade: no tutor on them, the cover dissolving.
    expect(find.byType(TopicsScreen), findsOneWidget);
    expect(find.byType(LiveTutorScreen), findsNothing);
    expect(find.byType(TutorCharacter), findsNothing);
    expect(shown(), 1);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(shown(), 1);

    await tester.tap(find.byTooltip('Zurück'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(TopicsScreen), findsOneWidget); // fading out
    expect(shown(), inExclusiveRange(0, 1));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Back where the learner came from: the menu, Nico in his portrait.
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(find.byType(TopicsScreen), findsNothing);
    expect(find.byType(TutorCharacter), findsOneWidget);
    expect(tester.getRect(_nico), portrait);
    expect(_closeMenu, findsOneWidget);
    expect(_opacity(tester, _card('Themen')), 1);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('the toolbar: one button, the menu; in it the topics, the '
      'notebook, the settings and the tour; signing out, the theme and '
      '"Tutor wechseln" are in the settings; during a call, only the mic and '
      'the way to end it', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final sessions = <_Session>[];
    await _show(
      tester,
      _Gate(presence: presence, signedIn: true, sessions: sessions),
    );
    await tester.pump(const Duration(seconds: 2));
    Iterable<String?> tooltips() => tester
        .widgetList<IconButton>(find.byType(IconButton))
        .map((b) => b.tooltip);
    expect(tooltips(), isEmpty);
    expect(_menu, findsOneWidget);
    for (final gone in [
      'Expression tour',
      'Themen',
      'Notizbuch',
      'Einstellungen',
      'Sign out',
      'Tutor wechseln',
    ]) {
      expect(find.byTooltip(gone), findsNothing);
    }
    expect(find.byIcon(Icons.dark_mode_outlined), findsNothing);
    expect(find.byIcon(Icons.light_mode_outlined), findsNothing);

    await _openMenu(tester);
    expect(
      tester.widget<HubView>(find.byType(HubView)).entries.map((e) => e.title),
      ['Themen', 'Notizbuch', 'Einstellungen'],
    );
    expect(find.byType(HubCard), findsNWidgets(3));
    expect(find.text(HubView.tour), findsOneWidget);
    await _shutMenu(tester);

    for (final (status, offered) in const [
      (LiveStatus.connecting, false),
      (LiveStatus.live, false),
      (LiveStatus.error, true),
      (LiveStatus.offline, true),
    ]) {
      sessions.last.show(status: status);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_menu, offered ? findsOneWidget : findsNothing, reason: '$status');
      if (status == LiveStatus.live) {
        expect(tooltips(), ['Mute microphone', 'End the conversation']);
      }
    }
  });

  group('the invitation to talk', () {
    /// Answers the microphone's permission question when told to.
    Completer<bool> askPermission() {
      final answer = Completer<bool>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            _recorder,
            (call) async =>
                call.method == 'hasPermission' ? answer.future : null,
          );
      return answer;
    }

    /// [ms] of time, also on Nico's own clock (his face, which keeps it,
    /// never loads in tests).
    Future<void> pass(WidgetTester tester, TutorLook look, int ms) async {
      for (var t = 0; t < ms; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        look.advance(const Duration(milliseconds: 50));
      }
    }

    /// A Nico who never glances about by himself, so any look is the page's.
    Future<TutorLook> open(WidgetTester tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      await _show(tester, LiveTutorScreen(presence: presence));
      presence.look.autoGlances = false;
      return presence.look;
    }

    bool glancing(TutorLook look) => look.target.dy < -0.5;

    /// Whether he glances at the orb at some point in the next [ms].
    Future<bool> glances(WidgetTester tester, TutorLook look, int ms) async {
      var seen = false;
      for (var t = 0; t < ms; t += 50) {
        await pass(tester, look, 50);
        seen |= glancing(look);
      }
      return seen;
    }

    testWidgets('neither the orb nor Nico moves as it gives way to words and '
        'comes back', (tester) async {
      final permission = askPermission();
      await open(tester);
      await tester.pump(const Duration(seconds: 1));
      final orb = tester.getRect(find.byType(TutorOrb));
      final nico = tester.getRect(_nico);
      expect(_askForTap, findsNothing);
      expect(_orb(tester).glow, 1);

      await tester.tap(find.byType(TutorOrb));
      for (var t = 0; t < 600; t += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.getRect(_nico), nico);
        expect(
          tester.getCenter(find.byType(TutorOrb)),
          offsetMoreOrLessEquals(orb.center, epsilon: 0.01),
        );
      }
      expect(_orb(tester).state, OrbState.thinking);
      expect(find.text('Connecting…'), findsOneWidget);
      expect(_opacity(tester, find.text('Connecting…')), 1);

      // It fails: a toast says why, Nico looks reassuring, the line under
      // the orb empties, and the orb invites again, by itself.
      permission.complete(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Microphone needed'), findsOneWidget);
      expect(find.textContaining('Microphone permission'), findsNothing);
      expect(find.text('Connecting…'), findsNothing);
      expect(_face(tester).mood, TutorMood.reassuring);
      expect(_orb(tester).state, OrbState.inviting);
      expect(_orb(tester).glow, 1);
      expect(_askForTap, findsNothing);
      expect(tester.getRect(_nico), nico);

      // His look relaxes on its own; another try sends the toast away.
      await tester.pump(const Duration(seconds: 3));
      expect(_face(tester).mood, isNot(TutorMood.reassuring));
      askPermission();
      await tester.tap(find.byType(TutorOrb));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Microphone needed'), findsNothing);
      expect(find.text('Connecting…'), findsOneWidget);
    });

    testWidgets('its light passes behind the words around it', (tester) async {
      askPermission();
      await open(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(TutorOrb));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Painted in this order: the orb, the words under it, then (the next
      // blocks up, in a column that runs upwards) the captions over it.
      final band = find.byWidgetPredicate(
        (w) => w is Column && w.verticalDirection == VerticalDirection.up,
      );
      final column = tester.widget<Column>(band);
      expect('${column.children.last.runtimeType}', '_Captions');
      final order = find
          .descendant(
            of: find.byWidget(column.children.first),
            matching: find.byWidgetPredicate((w) => w is TutorOrb || w is Text),
          )
          .evaluate()
          .map((e) => e.widget)
          .toList();
      expect(order.first, isA<TutorOrb>());
      expect(order.whereType<Text>().single.data, 'Connecting…');
      // And it's still at the bottom, the captions' room over it.
      expect(
        tester.getBottomLeft(find.byWidget(column.children.first)).dy,
        tester.getBottomLeft(band).dy,
      );
      expect(
        tester.getBottomLeft(find.byWidget(column.children.last)).dy,
        tester.getTopLeft(find.byWidget(column.children.first)).dy,
      );
    });

    testWidgets('untapped, Nico glances down at the orb and it answers: '
        'after 5 s, 12 s and 25 s, then no more', (tester) async {
      final look = await open(tester);
      var now = 0;
      Future<void> until(int ms) async {
        await pass(tester, look, ms - now);
        now = ms;
      }

      for (final glance in [5000, 17000, 42000]) {
        await until(glance - 50);
        expect(glancing(look), isFalse, reason: '$glance');
        expect(_answering(tester), isFalse);
        await until(glance + 50);
        expect(glancing(look), isTrue, reason: '$glance');
        expect(look.target.dx.abs(), lessThan(0.05));
        await until(glance + 300);
        expect(_answering(tester), isFalse); // his eyes are still on the way
        await until(glance + 600);
        expect(_answering(tester), isTrue);
        expect(glancing(look), isTrue);
        // His eyes come back to the learner first, then his head.
        await until(glance + 1500);
        expect(look.target, Offset.zero);
        expect(look.headTarget.dy, lessThan(-0.5));
        await until(glance + 1800);
        expect(look.headTarget, Offset.zero);
      }
      for (var i = 0; i < 60; i++) {
        await pass(tester, look, 1000);
        expect(glancing(look), isFalse);
      }
      expect(_orb(tester).state, OrbState.inviting); // it still invites
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('a touch ends a glance, and starts the wait for the next '
        'one over', (tester) async {
      final look = await open(tester);
      await pass(tester, look, 4000);
      await tester.tapAt(const Offset(220, 620)); // under him, over the orb
      await pass(tester, look, 4000);
      expect(glancing(look), isFalse);
      await pass(tester, look, 1200);
      expect(glancing(look), isTrue);

      await tester.tapAt(const Offset(220, 620));
      expect(glancing(look), isFalse);
      await pass(tester, look, 600);
      expect(_answering(tester), isFalse); // nothing left to answer
    });

    testWidgets('a conversation starting ends a glance and the waits; its '
        'end starts them afresh', (tester) async {
      final permission = askPermission();
      final look = await open(tester);
      await pass(tester, look, 5100);
      expect(glancing(look), isTrue);
      await tester.tap(find.byType(TutorOrb));
      await tester.pump();
      expect(_orb(tester).state, OrbState.thinking);
      expect(glancing(look), isFalse);
      expect(await glances(tester, look, 30000), isFalse);
      permission.complete(false);
      await pass(tester, look, 50);
      expect(_orb(tester).state, OrbState.inviting);
      expect(await glances(tester, look, 4800), isFalse);
      expect(await glances(tester, look, 300), isTrue);
    });

    testWidgets('a conversation started without a touch (a screen reader) '
        'ends a glance too', (tester) async {
      askPermission();
      final look = await open(tester);
      await pass(tester, look, 5100);
      expect(glancing(look), isTrue);
      _orb(tester).onTap!();
      await tester.pump();
      expect(_orb(tester).state, OrbState.thinking);
      expect(glancing(look), isFalse);
      await pass(tester, look, 600);
      expect(_answering(tester), isFalse);
    });

    testWidgets('a glance lifts no brows: they lower on a look down', (
      tester,
    ) async {
      final look = await open(tester);
      var lifts = 0;
      final cues = look.cues.listen((_) => lifts++);
      addTearDown(cues.cancel);
      await pass(tester, look, 5500);
      expect(glancing(look), isTrue);
      expect(lifts, 0);
    });

    testWidgets('the orb hears the learner', (tester) async {
      await open(tester);
      expect(_orb(tester).level, isNotNull);
    });

    testWidgets('no glance while another page covers this one', (tester) async {
      final look = await open(tester);
      await tester.pump(const Duration(seconds: 1));
      Navigator.of(tester.element(find.byType(LiveTutorScreen)))
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pump();
      expect(await glances(tester, look, 12000), isFalse);
      Navigator.of(
        tester.element(find.byType(Scaffold, skipOffstage: false).last),
      ).pop();
      expect(await glances(tester, look, 5400), isTrue);
    });

    testWidgets('no glance while the app is in the background', (tester) async {
      final look = await open(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      expect(await glances(tester, look, 12000), isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await glances(tester, look, 5200), isTrue);
    });

    testWidgets('no glances and no waves with reduce motion', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final look = await open(tester);
      for (var i = 0; i < 60; i++) {
        await pass(tester, look, 1000);
        expect(glancing(look), isFalse);
        expect(_light(tester).waves, isEmpty);
      }
      expect(_orb(tester).state, OrbState.inviting);
      expect(_light(tester).haloStrength, greaterThan(0));
    });

    testWidgets('the page going away in the middle of a glance leaves '
        'nothing behind', (tester) async {
      final look = await open(tester);
      await pass(tester, look, 5100);
      expect(glancing(look), isTrue);
      // A timer left running would fail the test.
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
    for (final textScale in const [1.0, 1.3, 2.0]) {
      testWidgets('Nico stands in the same place on all three pages '
          '(${size.width.toInt()}×${size.height.toInt()}, text ×$textScale)', (
        tester,
      ) async {
        await _show(
          tester,
          SignInScreen(
            onSignIn: (_) async => false,
            clock: () => DateTime(2026, 11, 29, 14),
            tiltEvents: const Stream.empty(),
            voice: _voice,
          ),
          size: size,
          textScale: textScale,
        );
        await tester.pump(const Duration(seconds: 7));
        await tester.pump(const Duration(seconds: 1));
        final signIn = tester.getRect(_nico);

        await _show(
          tester,
          OnboardingScreen(onDone: (_) {}, voice: _voice),
          size: size,
          textScale: textScale,
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.getRect(_nico), signIn);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 8));

        await _show(
          tester,
          const LiveTutorScreen(),
          size: size,
          textScale: textScale,
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.getRect(_nico), signIn);
        expect(tester.takeException(), isNull);
      });
    }
  }

  /// The tutor page, signed in, its entrance over.
  Future<_GateState> tutor(
    WidgetTester tester,
    TutorPresence presence, {
    List<_Session>? sessions,
    Size size = const Size(440, 956),
    double textScale = 1,
  }) async {
    await _show(
      tester,
      _Gate(presence: presence, signedIn: true, sessions: sessions),
      size: size,
      textScale: textScale,
    );
    await tester.pump(const Duration(seconds: 2));
    return tester.state<_GateState>(find.byType(_Gate));
  }

  /// Frames of 16 ms until [page] shows (at most [ms]); on every one, one
  /// Nico, the same face, at [place] when given.
  Future<int> until(
    WidgetTester tester,
    Type page, {
    required State face,
    Rect? place,
    int ms = 2000,
  }) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(_nico, findsOneWidget);
      expect(tester.state(_nico), same(face));
      if (place != null) expect(tester.getRect(_nico), place);
      if (find.byType(page).evaluate().isNotEmpty) return t;
    }
    fail('$page never showed');
  }

  group('the menu', () {
    for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets('Nico makes room: he goes up into his portrait in one '
            'continuous motion, the same face, and comes back down to his '
            'place (${size.width.round()}×${size.height.round()}, text '
            '×$textScale)', (tester) async {
          final presence = TutorPresence();
          addTearDown(presence.dispose);
          await tutor(tester, presence, size: size, textScale: textScale);
          final face = tester.state(_nico);
          final home = tester.getRect(_nico);
          expect(_opacity(tester, find.byType(TutorOrb)), 1);

          // Where his face is in a drawn box: he shrinks about it.
          final faceAt = TutorPlacement.faceIn(home.size).center;
          Offset faceOf(Rect r) => r.topLeft + faceAt * (r.width / home.width);
          await tester.tap(_menu);
          await tester.pump();
          var last = home;
          for (var t = 0; t < 1600; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.state(_nico), same(face));
            final now = tester.getRect(_nico);
            // Smaller, his face higher, all the way; never a jump.
            expect(now.width, lessThanOrEqualTo(last.width + 0.001));
            expect(faceOf(now).dy, lessThanOrEqualTo(faceOf(last).dy + 0.001));
            expect((faceOf(now) - faceOf(last)).distance, lessThan(40));
            last = now;
          }
          // In the portrait: the circle about his face, exactly in its slot
          // under the bar (the view's safe area starts 62 down).
          final portrait = tester.getRect(_nico);
          final circle = Rect.fromCenter(
            center: faceOf(portrait),
            width:
                TutorPlacement.faceIn(home.size).width *
                (portrait.width / home.width),
            height:
                TutorPlacement.faceIn(home.size).height *
                (portrait.width / home.width),
          );
          final slot = PortraitGeometry.of(
            Size(size.width, size.height - 62 - 34),
          ).slot.shift(const Offset(0, 62));
          expect(circle.left, closeTo(slot.left, 0.01));
          expect(circle.top, closeTo(slot.top, 0.01));
          expect(circle.width, closeTo(slot.width, 0.01));
          // The orb is gone and takes no tap; the menu's things are in.
          expect(_opacity(tester, find.byType(TutorOrb)), 0);
          expect(_opacity(tester, _card('Einstellungen')), 1);
          expect(_closeMenu, findsOneWidget);
          // The menu's calm manner.
          expect(_face(tester).calm, isTrue);
          expect(presence.look.natural, isTrue);
          expect(presence.look.autoGlances, isFalse);
          expect(tester.takeException(), isNull);

          await tester.tap(_closeMenu);
          await tester.pump();
          last = portrait;
          for (var t = 0; t < 1600; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            final now = tester.getRect(_nico);
            expect(now.width, greaterThanOrEqualTo(last.width - 0.001));
            expect((faceOf(now) - faceOf(last)).distance, lessThan(40));
            last = now;
          }
          expect(tester.getRect(_nico), home);
          expect(_opacity(tester, find.byType(TutorOrb)), 1);
          expect(_face(tester).calm, isFalse);
          expect(presence.look.natural, isFalse);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('a swipe up opens it, following the finger; a swipe down '
        'closes it', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      await tutor(tester, presence);
      final home = tester.getRect(_nico);
      final gesture = await tester.startGesture(const Offset(220, 560));
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -80));
      await tester.pump();
      // Part of the way, under the finger.
      final partway = tester.getRect(_nico);
      expect(partway.width, lessThan(home.width));
      expect(partway.width, greaterThan(home.width / 2));
      await gesture.moveBy(const Offset(0, -200));
      await tester.pump();
      await gesture.up();
      await tester.pump(const Duration(seconds: 2));
      expect(_closeMenu, findsOneWidget);
      final portrait = tester.getRect(_nico);
      expect(portrait.width, lessThan(home.width * 0.6));

      await tester.flingFrom(
        const Offset(220, 400),
        const Offset(0, 300),
        1500,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(_menu, findsOneWidget);
      expect(tester.getRect(_nico), home);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Android\'s back closes the menu, not the app', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final left = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          left.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tutor(tester, presence);
      final home = tester.getRect(_nico);
      await _openMenu(tester);
      await tester.binding.handlePopRoute();
      for (var t = 0; t < 1600; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(left, isNot(contains('SystemNavigator.pop')));
      expect(_menu, findsOneWidget);
      expect(tester.getRect(_nico), home);
    });

    testWidgets('while it is open the orb takes no tap; closed, it does '
        'again', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final sessions = <_Session>[];
      await tutor(tester, presence, sessions: sessions);
      await _openMenu(tester);
      await tester.tap(find.byType(TutorOrb), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(sessions.last.starts, 0);
      await _shutMenu(tester);
      expect(_orb(tester).onTap, isNotNull);
    });

    testWidgets('a finished call\'s captions and its error clear first: the '
        'room they took closes, he is back in his place, and only then goes '
        'up; a new conversation has its words again', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final sessions = <_Session>[];
      await tutor(tester, presence, sessions: sessions);
      final home = tester.getRect(_nico);
      sessions.last.show(
        tutor:
            'Super, dann bis morgen! Wir sprechen dann über deine Reise nach '
            'Hamburg und über das Wetter dort, das klingt schön.',
        student: 'Ja, bis morgen, Nico! Ich freue mich schon sehr darauf.',
        error:
            'Session ended: the connection was closed by the server while '
            'the tutor was still speaking, so the last words may be missing.',
      );
      await tester.pump(const Duration(milliseconds: 400));
      final smaller = tester.getRect(_nico);
      expect(smaller.height, lessThan(home.height)); // the words took his room

      await tester.tap(_menu);
      // The words fade, then their room closes: he grows back, smoothly, to
      // his place; then he goes up.
      var last = smaller.height;
      var wasHome = false;
      for (var t = 0; t < 2400; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = tester.getRect(_nico);
        if (now == home) wasHome = true;
        if (!wasHome) {
          expect(now.height, greaterThanOrEqualTo(last - 0.001));
          expect(now.height - last, lessThan(home.height * 0.08));
        }
        last = now.height;
      }
      expect(wasHome, isTrue);
      expect(tester.getRect(_nico).width, lessThan(home.width * 0.6));
      expect(find.textContaining('Hamburg'), findsNothing);

      await _shutMenu(tester);
      expect(tester.getRect(_nico), home);
      expect(find.textContaining('Hamburg'), findsNothing);
      sessions.last.show(status: LiveStatus.connecting);
      await tester.pump(const Duration(milliseconds: 50));
      sessions.last.show(status: LiveStatus.live, tutor: 'Hallo! Wie geht es?');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Wie geht es'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('the notebook', () {
    for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets('from the menu, Nico keeps his face, portrait and mood '
            'into the notebook and back into the menu '
            '(${size.width.round()}×${size.height.round()}, text '
            '×$textScale)', (tester) async {
          final presence = TutorPresence();
          addTearDown(presence.dispose);
          await tutor(tester, presence, size: size, textScale: textScale);
          final face = tester.state(_nico);
          final home = tester.getRect(_nico);
          await _openMenu(tester);
          final place = tester.getRect(_nico);
          final mood = _face(tester).mood;

          await tester.tap(_card('Notizbuch'));
          await tester.pump();
          // Leaving: calm, its blinks held for the switch; the menu's own
          // things go.
          expect(_face(tester).calm, isTrue);
          expect(_face(tester).handingOver, isTrue);
          final took = await until(
            tester,
            NotebookScreen,
            face: face,
            place: place,
          );
          expect(took, lessThan(900));
          expect(find.byType(LiveTutorScreen), findsNothing);
          expect(_pageOpacity(tester), 1);
          // The same mood, carried; calm, and no blink on the switch.
          expect(_face(tester).mood, mood);
          expect(_face(tester).calm, isTrue);
          expect(_face(tester).handingOver, isTrue);
          expect(presence.handedOverMood, isNull);
          expect(presence.handedOverPlace, isNull);
          expect(presence.look.natural, isTrue);
          for (var t = 0; t < 1200; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.state(_nico), same(face));
            expect(tester.getRect(_nico), place);
          }
          expect(_face(tester).handingOver, isFalse);
          expect(_face(tester).mood, TutorMood.neutral);
          expect(tester.takeException(), isNull);

          // And back, into the menu, the same way.
          await tester.tap(find.byTooltip('Zurück'));
          await tester.pump();
          expect(_face(tester).handingOver, isTrue);
          await until(tester, LiveTutorScreen, face: face, place: place);
          expect(find.byType(NotebookScreen), findsNothing);
          expect(_face(tester).mood, TutorMood.neutral);
          expect(_face(tester).calm, isTrue);
          expect(presence.look.natural, isTrue);
          for (var t = 0; t < 800; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.getRect(_nico), place);
          }
          expect(_opacity(tester, _card('Notizbuch')), 1);
          expect(tester.takeException(), isNull);

          // The menu closes: he is back in his place.
          await _shutMenu(tester);
          expect(tester.getRect(_nico), home);
          expect(_face(tester).calm, isFalse);
          expect(presence.look.natural, isFalse);
        });
      }
    }

    testWidgets('"talk" from an empty notebook: back to the tutor page with '
        'the orb, Nico coming down to his place on the way', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final notebook = NotebookStore(
        DemoNotebook(level: 'EMPTY', reviewPolls: 0, delay: Duration.zero),
        ownerId: 'mia',
      );
      addTearDown(notebook.dispose);
      final closed = <bool>[];
      await _show(
        tester,
        NotebookScreen(
          presence: presence..handedOverPlace = TutorPlace.portrait,
          store: notebook,
          onClose: () => closed.add(true),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      final portrait = tester.getRect(_nico);
      await tester.tap(find.text(Tutors.nico.talk));
      for (var t = 0; t < 1200; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(closed, [true]);
      expect(presence.handedOverPlace, TutorPlace.stage);
      expect(tester.getRect(_nico).width, greaterThan(portrait.width * 2));
    });

    testWidgets('the menu button shows only while no conversation runs or '
        'starts', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final sessions = <_Session>[];
      await tutor(tester, presence, sessions: sessions);
      expect(_menu, findsOneWidget);
      for (final (status, shown) in const [
        (LiveStatus.connecting, false),
        (LiveStatus.live, false),
        (LiveStatus.error, true),
        (LiveStatus.offline, true),
      ]) {
        sessions.last.show(status: status);
        await tester.pump(const Duration(milliseconds: 50));
        expect(_menu, shown ? findsOneWidget : findsNothing, reason: '$status');
      }
    });

    testWidgets('while the tutor page leaves, nothing on it takes a tap', (
      tester,
    ) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final sessions = <_Session>[];
      await tutor(tester, presence, sessions: sessions);
      await _openMenu(tester);
      await tester.tap(_card('Notizbuch'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byType(TutorOrb), warnIfMissed: false);
      await tester.tap(find.text(HubView.tour), warnIfMissed: false);
      await tester.tap(_card('Einstellungen'), warnIfMissed: false);
      // The screen reader's way to the orb, too.
      _orb(tester).onTap?.call();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sessions.last.starts, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(NotebookScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(LessonScreen), findsNothing);
    });

    testWidgets('Android\'s back closes the notebook, not the app; an open '
        'conversation closes first', (tester) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final left = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          left.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tutor(tester, presence);
      final face = tester.state(_nico);
      await _openMenu(tester);
      await tester.tap(_card('Notizbuch'));
      await until(tester, NotebookScreen, face: face);
      await tester.pump(const Duration(seconds: 1));

      // A conversation, opened from the list.
      await tester.tap(
        find.byWidgetPredicate((w) => w is AnswerChip && w.text == 'Gespräche'),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.textContaining('Min.').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('‹ Zurück'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump(); // builds the list; the cross-fade starts here
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(); // and its old part leaves on the next frame
      expect(find.text('‹ Zurück'), findsNothing);
      expect(find.byType(NotebookScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await until(tester, LiveTutorScreen, face: face);
      await tester.pump(const Duration(seconds: 1));
      // The menu, then the tutor page as it was.
      await tester.binding.handlePopRoute();
      for (var t = 0; t < 1600; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_menu, findsOneWidget);
      expect(left, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('a notebook that can\'t open leaves the menu as it was', (
      tester,
    ) async {
      var asked = 0;
      await _show(
        tester,
        LiveTutorScreen(
          onNotebook: () {
            asked++;
            return false;
          },
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await _openMenu(tester);
      final place = tester.getRect(_nico);
      await tester.tap(_card('Notizbuch'));
      for (var t = 0; t < 600; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(asked, 1);
      for (var t = 0; t < 900; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_opacity(tester, _closeMenu), 1);
      expect(_opacity(tester, _card('Notizbuch')), 1);
      expect(_face(tester).handingOver, isFalse);
      expect(tester.getRect(_nico), place);
      await _shutMenu(tester);
      expect(_orb(tester).onTap, isNotNull);
      expect(_face(tester).calm, isFalse);
    });

    testWidgets('on iOS a swipe from the left edge goes back', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final presence = TutorPresence();
        addTearDown(presence.dispose);
        await tutor(tester, presence);
        final face = tester.state(_nico);
        await _openMenu(tester);
        await tester.tap(_card('Notizbuch'));
        await until(tester, NotebookScreen, face: face);
        await tester.pump(const Duration(seconds: 1));
        await tester.dragFrom(const Offset(6, 600), const Offset(140, 0));
        await until(tester, LiveTutorScreen, face: face);
        await tester.pump(const Duration(seconds: 2));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('the settings', () {
    for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets('from the menu, the tutor keeps face, portrait and mood '
            'into the settings and back into the menu '
            '(${size.width.round()}×${size.height.round()}, text '
            '×$textScale)', (tester) async {
          final presence = TutorPresence();
          addTearDown(presence.dispose);
          await tutor(tester, presence, size: size, textScale: textScale);
          final face = tester.state(_nico);
          final home = tester.getRect(_nico);
          await _openMenu(tester);
          final place = tester.getRect(_nico);
          final mood = _face(tester).mood;

          await tester.ensureVisible(_card('Einstellungen'));
          await tester.pump();
          await tester.tap(_card('Einstellungen'));
          await tester.pump();
          // Leaving: calm, its blinks held for the switch.
          expect(_face(tester).calm, isTrue);
          expect(_face(tester).handingOver, isTrue);
          final took = await until(
            tester,
            SettingsScreen,
            face: face,
            place: place,
          );
          expect(took, lessThan(900));
          expect(find.byType(LiveTutorScreen), findsNothing);
          expect(_pageOpacity(tester), 1);
          expect(_face(tester).mood, mood);
          expect(_face(tester).calm, isTrue);
          expect(_face(tester).handingOver, isTrue);
          expect(presence.handedOverMood, isNull);
          expect(presence.look.natural, isTrue);
          for (var t = 0; t < 1200; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.state(_nico), same(face));
            expect(tester.getRect(_nico), place);
          }
          expect(_face(tester).handingOver, isFalse);
          expect(_face(tester).mood, TutorMood.neutral);

          // A change: he nods, and stays where he is. Its row opens first,
          // in its place.
          final speedRow = find.byWidgetPredicate(
            (w) => w is SettingRow && w.label == 'Sprechtempo',
          );
          await tester.scrollUntilVisible(
            speedRow,
            80,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .last,
          );
          await tester.pump();
          await tester.tap(
            find.descendant(of: speedRow, matching: find.text('Sprechtempo')),
          );
          for (var t = 0; t < 900; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          final speed = find.descendant(
            of: speedRow,
            matching: find.byWidgetPredicate(
              (w) => w is SettingOption && w.text == 'Normal',
            ),
          );
          await tester.ensureVisible(speed);
          // Scrolled, the portrait has gone up into the bar: small, still
          // him.
          await tester.pump(const Duration(milliseconds: 16));
          final inBar = tester.getRect(_nico);
          expect(inBar.width, lessThan(place.width));
          expect(inBar.top, lessThan(place.top));
          await tester.tap(speed);
          // The pick, and its row closing after it.
          for (var t = 0; t < 1000; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.getRect(_nico), inBar);
          }
          expect(tester.takeException(), isNull);

          // And back: the portrait comes down from the bar as the page
          // clears, and the menu has him where it left him.
          await tester.tap(find.byTooltip('Zurück'));
          await tester.pump();
          expect(_face(tester).handingOver, isTrue);
          await until(tester, LiveTutorScreen, face: face);
          expect(tester.getRect(_nico), place);
          expect(find.byType(SettingsScreen), findsNothing);
          expect(_face(tester).calm, isTrue);
          for (var t = 0; t < 800; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.getRect(_nico), place);
          }
          expect(tester.takeException(), isNull);
          await _shutMenu(tester);
          expect(tester.getRect(_nico), home);
          expect(presence.look.natural, isFalse);
        });
      }
    }

    testWidgets('while the tutor page leaves, nothing on it takes a tap', (
      tester,
    ) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final sessions = <_Session>[];
      await tutor(tester, presence, sessions: sessions);
      await _openMenu(tester);
      await tester.tap(_card('Einstellungen'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byType(TutorOrb), warnIfMissed: false);
      await tester.tap(_card('Notizbuch'), warnIfMissed: false);
      _orb(tester).onTap?.call();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sessions.last.starts, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(NotebookScreen), findsNothing);
    });

    testWidgets('Android\'s back closes the settings, not the app', (
      tester,
    ) async {
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      final left = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          left.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tutor(tester, presence);
      final face = tester.state(_nico);
      await _openMenu(tester);
      final place = tester.getRect(_nico);
      await tester.tap(_card('Einstellungen'));
      await until(tester, SettingsScreen, face: face, place: place);
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await until(tester, LiveTutorScreen, face: face, place: place);
      expect(left, isNot(contains('SystemNavigator.pop')));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('on iOS a swipe from the left edge goes back', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final presence = TutorPresence();
        addTearDown(presence.dispose);
        await tutor(tester, presence);
        final face = tester.state(_nico);
        await _openMenu(tester);
        await tester.tap(_card('Einstellungen'));
        await until(tester, SettingsScreen, face: face);
        await tester.pump(const Duration(seconds: 1));
        await tester.dragFrom(const Offset(6, 600), const Offset(140, 0));
        await until(tester, LiveTutorScreen, face: face);
        await tester.pump(const Duration(seconds: 2));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('settings that can\'t open leave the menu as it was', (
      tester,
    ) async {
      var asked = 0;
      await _show(
        tester,
        LiveTutorScreen(
          onSettings: () {
            asked++;
            return false;
          },
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await _openMenu(tester);
      final place = tester.getRect(_nico);
      await tester.tap(_card('Einstellungen'));
      for (var t = 0; t < 1500; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(asked, 1);
      expect(_opacity(tester, _closeMenu), 1);
      expect(_opacity(tester, _card('Einstellungen')), 1);
      expect(_face(tester).handingOver, isFalse);
      expect(tester.getRect(_nico), place);
    });
  });
}
