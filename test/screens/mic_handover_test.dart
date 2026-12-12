import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/mic_lines.dart';
import 'package:german_tutor_mobile/screens/mic_screen.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/onboarding_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/page_switch.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// Until the bridge's answers are all in and take taps, after the hand-over
/// (3100 on the first takes): its breath and lead-in (1200 ms), then 100 ms
/// before "Darf" they start, taking 410 ms, and a little more.
final _bridgeAnswersIn = OnboardingLine.bridge.chipsAt! + 1630;

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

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

/// The tutor page's conversation: the starts asked for.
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
}

/// The mic's permission, as the test sets it; its reads can be held
/// ([reading]).
class _Access implements MicAccess {
  _Access(this.now);

  MicPermission now;
  Completer<void>? reading;
  int reads = 0, requests = 0;

  @override
  bool deniedThisRun = false;

  @override
  Future<MicPermission> status() async {
    reads++;
    await reading?.future;
    return now;
  }

  @override
  Future<bool> request() async {
    requests++;
    now = MicPermission.granted;
    return true;
  }

  @override
  Future<bool> openSettings() async => true;
}

class _Listener implements MicListener {
  StreamController<MicChunk>? _out;
  int opens = 0;

  @override
  Future<Stream<MicChunk>> open() async {
    opens++;
    return (_out = StreamController<MicChunk>()).stream;
  }

  @override
  Future<void> close() async {
    final out = _out;
    _out = null;
    unawaited(out?.close());
  }

  bool get isOpen => _out != null;

  void say(double rms) =>
      _out?.add((rms: rms, length: const Duration(milliseconds: 20)));
}

/// Stands in for the auth gate's last pages: onboarding (if [onboard]),
/// the mic page and the tutor page, wired as `AuthGate` wires them, all
/// showing one Nico through a [PageSwitch].
class _Gate extends StatefulWidget {
  const _Gate({
    required this.presence,
    required this.access,
    required this.listener,
    required this.sessions,
    this.onboard = false,
  });

  final TutorPresence presence;
  final _Access access;
  final _Listener listener;
  final List<_Session> sessions;
  final bool onboard;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  late bool _onboarding = widget.onboard;
  MicVisit? _mic;
  bool _startOnOpen = false;
  bool _handOver = false;
  final outcomes = <MicOutcome>[];

  void _handOn(VoidCallback change) {
    setState(() {
      change();
      _handOver = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handOver = false;
      _startOnOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) => PageSwitch(
    handOver: _handOver,
    child: _onboarding
        ? OnboardingScreen(
            key: const ValueKey('onboarding'),
            presence: widget.presence,
            onDone: (_) => _handOn(() {
              _onboarding = false;
              _mic = MicVisit.afterOnboarding;
            }),
            voice: _voice,
          )
        : _mic != null
        ? MicScreen(
            key: const ValueKey('mic'),
            presence: widget.presence,
            visit: _mic!,
            access: widget.access,
            listener: () => widget.listener,
            voice: _voice,
            onDone: (outcome) => _handOn(() {
              outcomes.add(outcome);
              _startOnOpen = _mic == MicVisit.fromOrb && outcome.allowed;
              _mic = null;
            }),
          )
        : LiveTutorScreen(
            key: const ValueKey('tutor'),
            presence: widget.presence,
            micAccess: widget.access,
            startOnOpen: _startOnOpen,
            onMicNeeded: () {
              _handOn(() => _mic = MicVisit.fromOrb);
              return true;
            },
            session: (lipSync, director) =>
                _Session(lipSync, director)..let(widget.sessions.add),
          ),
  );
}

extension<T> on T {
  T let(void Function(T) use) {
    use(this);
    return this;
  }
}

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

/// The gate on the tutor page, its entrance over; the gate's state.
Future<
  ({
    _GateState gate,
    _Access access,
    _Listener listener,
    List<_Session> sessions,
  })
>
_tutor(
  WidgetTester tester,
  TutorPresence presence, {
  MicPermission permission = MicPermission.undetermined,
}) async {
  final access = _Access(permission);
  final listener = _Listener();
  final sessions = <_Session>[];
  await _show(
    tester,
    _Gate(
      presence: presence,
      access: access,
      listener: listener,
      sessions: sessions,
    ),
  );
  await tester.pump(const Duration(seconds: 2));
  return (
    gate: tester.state<_GateState>(find.byType(_Gate)),
    access: access,
    listener: listener,
    sessions: sessions,
  );
}

/// Frames of 16 ms for [ms], or until [until]; on every one, one Nico, the
/// same face, at [place].
Future<void> _frames(
  WidgetTester tester,
  int ms, {
  required State face,
  required Rect place,
  bool Function()? until,
}) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
    expect(_nico, findsOneWidget);
    expect(tester.state(_nico), same(face));
    expect(tester.getRect(_nico), place);
    if (until?.call() ?? false) return;
  }
}

/// "Hallo, Nico!" into the mic, with the room around it.
Future<void> _hello(WidgetTester tester, _Listener listener) async {
  for (final (rms, ms) in const [
    (0.003, 400),
    (0.06, 250),
    (0.003, 80),
    (0.06, 450),
    (0.003, 600),
  ]) {
    for (var t = 0; t < ms; t += 20) {
      listener.say(rms);
      await tester.pump(const Duration(milliseconds: 20));
    }
  }
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  testWidgets('after onboarding the mic page takes Nico over as he is; once '
      'he has heard the learner the tutor page takes him back, and no '
      'conversation starts by itself', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    presence.handedOverMood = TutorMood.encouraging;
    final access = _Access(MicPermission.granted);
    final listener = _Listener();
    final sessions = <_Session>[];
    await _show(
      tester,
      _Gate(
        presence: presence,
        access: access,
        listener: listener,
        sessions: sessions,
        onboard: true,
      ),
    );
    final face = tester.state(_nico);
    final place = tester.getRect(_nico);
    final gate = tester.state<_GateState>(find.byType(_Gate));
    // Onboarding, only the level.
    await _frames(tester, _bridgeAnswersIn, face: face, place: place);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AnswerChip && w.label == 'Nur kurz mein Niveau',
      ),
    );
    await _frames(tester, 1800, face: face, place: place);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AnswerChip && w.label == 'B1 · Alltag & Gespräche',
      ),
    );
    await _frames(
      tester,
      420 + OnboardingLine.closingB1.end + 2000,
      face: face,
      place: place,
      until: () => find.byType(MicScreen).evaluate().isNotEmpty,
    );
    // In the same frame, as he was: no fade.
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(MicScreen), findsOneWidget);
    expect(_pageOpacity(tester), 1);
    expect(tester.widget<TutorCharacter>(_nico).mood, TutorMood.attentive);
    expect(find.byType(TutorOrb), findsNothing);

    // The mic was allowed already: straight to the hello.
    await _frames(
      tester,
      6000,
      face: face,
      place: place,
      until: () => listener.isOpen,
    );
    expect(find.text(MicLines.say.text), findsOneWidget);
    await _hello(tester, listener);
    await _frames(
      tester,
      420 + MicLines.heard.end + 2000,
      face: face,
      place: place,
      until: () => find.byType(LiveTutorScreen).evaluate().isNotEmpty,
    );
    expect(gate.outcomes, [MicOutcome.heard]);
    expect(find.byType(MicScreen), findsNothing);
    expect(_pageOpacity(tester), 1);
    await _frames(tester, 2000, face: face, place: place);
    expect(sessions.single.starts, 0);
  });

  testWidgets('the orb without the mic: the tutor page clears itself away for '
      'the mic page; heard, it takes Nico back and starts the conversation '
      'once his face has let go', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final (:gate, :access, :listener, :sessions) = await _tutor(
      tester,
      presence,
    );
    final face = tester.state(_nico);
    final place = tester.getRect(_nico);
    await tester.tap(find.byType(TutorOrb));
    await _frames(
      tester,
      2000,
      face: face,
      place: place,
      until: () => find.byType(MicScreen).evaluate().isNotEmpty,
    );
    expect(sessions.single.starts, 0, reason: 'no cold system question');
    expect(_pageOpacity(tester), 1);
    // A breath, he asks, and the buttons come in on "Mikrofon"; then the
    // hello.
    await _frames(
      tester,
      600 + 300 + MicLines.ask.chipsAt! + 500,
      face: face,
      place: place,
    );
    await tester.tap(find.text('Mikrofon erlauben'));
    await _frames(
      tester,
      6000,
      face: face,
      place: place,
      until: () => listener.isOpen,
    );
    expect(access.requests, 1);
    await _hello(tester, listener);
    await _frames(
      tester,
      420 + MicLines.heard.end + 2000,
      face: face,
      place: place,
      until: () => find.byType(LiveTutorScreen).evaluate().isNotEmpty,
    );
    expect(gate.outcomes, [MicOutcome.heard]);
    final session = sessions.last;
    expect(session.starts, 0);
    await _frames(tester, 900, face: face, place: place);
    expect(session.starts, 0, reason: 'not while the page comes in');
    await _frames(tester, 200, face: face, place: place);
    expect(session.starts, 1);
  });

  testWidgets('the orb with the mic allowed starts at once, no mic page', (
    tester,
  ) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final (:gate, :access, :listener, :sessions) = await _tutor(
      tester,
      presence,
      permission: MicPermission.granted,
    );
    await tester.tap(find.byType(TutorOrb));
    await tester.pump();
    await tester.pump();
    expect(sessions.single.starts, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MicScreen), findsNothing);
    expect(gate.outcomes, isEmpty);
    expect(listener.opens, 0);
    expect(access.reads, 1);
  });

  testWidgets('taps while the permission is read wait for it: one mic page', (
    tester,
  ) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final (:gate, :access, :listener, :sessions) = await _tutor(
      tester,
      presence,
    );
    access.reading = Completer<void>();
    await tester.tap(find.byType(TutorOrb));
    await tester.pump();
    await tester.tap(find.byType(TutorOrb));
    await tester.pump();
    expect(access.reads, 1);
    access.reading!.complete();
    access.reading = null;
    for (var t = 0; t < 2000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(MicScreen), findsOneWidget);
    expect(sessions.single.starts, 0);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Später: back to the tutor page, no start; the next tap asks '
      'again', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final (:gate, :access, :listener, :sessions) = await _tutor(
      tester,
      presence,
    );
    await tester.tap(find.byType(TutorOrb));
    final until = 1000 + 600 + 300 + MicLines.ask.chipsAt! + 500;
    for (var t = 0; t < until; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tap(find.text('Später'));
    for (var t = 0; t < 3000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(gate.outcomes, [MicOutcome.later]);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(sessions.every((s) => s.starts == 0), isTrue);
    await tester.tap(find.byType(TutorOrb));
    for (var t = 0; t < 2000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(MicScreen), findsOneWidget);
    expect(access.requests, 0);
    await tester.pump(const Duration(seconds: 10));
  });

  for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
    for (final textScale in const [1.0, 1.3, 2.0]) {
      testWidgets('Nico stands where the tutor page has him on the mic page '
          '(${size.width.round()}×${size.height.round()}, text ×$textScale)', (
        tester,
      ) async {
        await _show(
          tester,
          const LiveTutorScreen(),
          size: size,
          textScale: textScale,
        );
        await tester.pump(const Duration(seconds: 1));
        final tutor = tester.getRect(_nico);
        await _show(
          tester,
          MicScreen(
            visit: MicVisit.fromOrb,
            onDone: (_) {},
            access: _Access(MicPermission.denied),
            listener: _Listener.new,
            voice: _voice,
          ),
          size: size,
          textScale: textScale,
        );
        for (var t = 0; t < 7000; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.getRect(_nico), tutor);
        }
        expect(find.text('Einstellungen öffnen'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
