import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/mic_lines.dart';
import 'package:german_tutor_mobile/screens/mic_screen.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// Nico's recorded voice, silent: notes what it's asked, and runs the cues
/// it's given on the clock as if the clip played. It loads at once, or when
/// [loading] completes.
class _FakeVoice extends VoiceClip {
  _FakeVoice(super.asset, super.lipSync, {super.track, this.loading});

  final Future<bool>? loading;
  final calls = <String>[];
  final _playing = <Timer>[];

  @override
  Future<bool> load() async {
    calls.add('load');
    return await loading ?? true;
  }

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    calls.add('play');
    for (final cue in cues) {
      _playing.add(Timer(cue.at, cue.run));
    }
  }

  void _quiet() {
    for (final timer in _playing) {
      timer.cancel();
    }
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _quiet();
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    _quiet();
  }
}

/// The mic's permission, as the test sets it: [now] is what it reads,
/// [allows] what asking gets (or [asking], when it completes).
class _Access implements MicAccess {
  _Access(this.now, {this.allows = true, this.denied = false});

  MicPermission now;
  bool allows;
  bool denied;
  Completer<bool>? asking;
  int requests = 0, settings = 0, reads = 0;

  @override
  bool get deniedThisRun => denied;

  @override
  Future<MicPermission> status() async {
    reads++;
    return now;
  }

  @override
  Future<bool> request() async {
    requests++;
    final allowed = await (asking?.future ?? Future.value(allows));
    denied = !allowed;
    if (allowed) now = MicPermission.granted;
    return allowed;
  }

  @override
  Future<bool> openSettings() async {
    settings++;
    return true;
  }
}

/// The mic, as the test feeds it: [say] adds a chunk; it notes each open and
/// close, and its close can be held ([closing]).
class _Listener implements MicListener {
  StreamController<MicChunk>? _out;
  int opens = 0, closes = 0;
  bool fails = false;
  Completer<void>? closing;
  final log = <String>[];

  bool get isOpen => _out != null;

  @override
  Future<Stream<MicChunk>> open() async {
    opens++;
    log.add('open');
    if (fails) throw StateError('no mic');
    final out = _out = StreamController<MicChunk>();
    return out.stream;
  }

  @override
  Future<void> close() async {
    final out = _out;
    _out = null;
    if (out == null) return;
    closes++;
    log.add('close');
    unawaited(out.close());
    await closing?.future;
    log.add('closed');
  }

  void say(double rms, {int ms = 20}) =>
      _out?.add((rms: rms, length: Duration(milliseconds: ms)));

  /// The mic stopping by itself.
  void end() {
    final out = _out;
    _out = null;
    unawaited(out?.close());
  }
}

// The page's timeline (see _MicScreenState).
const _breathMs = 600;
const _speakMs = 300;
const _buttonsLeadMs = 100;
const _buttonsInMs = 410;
const _micAfterMs = 250;
const _clearMs = 400;
const _takeInMs = 420;
const _listenMs = 7000;
const _overtimeMs = 1200;
const _afterLastMs = 650;
const _nextAfterMs = 600;

const _room = 0.003;
const _voice = 0.06;

class _Page {
  _Page(this.presence, this.voices, this.access, this.listener, this.done);

  final TutorPresence presence;
  final Map<String, _FakeVoice> voices;
  final _Access access;
  final _Listener listener;
  final List<MicOutcome> done;

  _FakeVoice voice(OnboardingLine line) => voices[line.clip]!;
  bool played(OnboardingLine line) => voice(line).calls.contains('play');
}

Future<_Page> _open(
  WidgetTester tester, {
  MicPermission permission = MicPermission.undetermined,
  bool allows = true,
  bool deniedThisRun = false,
  CefrLevel? level = CefrLevel.a2,
  MicVisit visit = MicVisit.afterOnboarding,
  bool reduceMotion = false,
  Future<bool>? Function(String asset)? loading,
  Size size = const Size(440, 956),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence();
  addTearDown(presence.dispose);
  presence.handedOverMood = TutorMood.attentive;
  final voices = <String, _FakeVoice>{};
  final access = _Access(permission, allows: allows, denied: deniedThisRun);
  final listener = _Listener();
  final done = <MicOutcome>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: MicScreen(
        presence: presence,
        visit: visit,
        level: level,
        onDone: done.add,
        access: access,
        listener: () => listener,
        voice: (asset, lipSync, {VisemeTrack? track}) =>
            voices[asset] = _FakeVoice(
              asset,
              lipSync,
              track: track,
              loading: loading?.call(asset),
            ),
      ),
    ),
  );
  await tester.pump();
  return _Page(presence, voices, access, listener, done);
}

Future<int> _until(WidgetTester tester, int now, int ms) async {
  var t = now;
  while (t < ms) {
    final step = math.min(16, ms - t);
    await tester.pump(Duration(milliseconds: step));
    t += step;
  }
  return math.max(now, ms);
}

Future<int> _untilShown(WidgetTester tester, int now, String text) async {
  var t = now;
  while (find.text(text).evaluate().isEmpty) {
    await tester.pump(const Duration(milliseconds: 16));
    t += 16;
    if (t - now > 15000) fail('"$text" never came');
  }
  return t;
}

/// Feeds the mic [ms] of [rms] in 20 ms chunks, a frame each.
Future<int> _feed(
  WidgetTester tester,
  _Page page,
  int now,
  int ms,
  double rms,
) async {
  var t = now;
  for (var i = 0; i < ms; i += 20) {
    page.listener.say(rms);
    await tester.pump(const Duration(milliseconds: 20));
    t += 20;
  }
  return t;
}

/// Pumps frame by frame until the mic is open; returns the time it opened.
Future<int> _untilOpen(WidgetTester tester, _Page page, int now) async {
  var t = now;
  while (!page.listener.isOpen) {
    await tester.pump(const Duration(milliseconds: 16));
    t += 16;
    if (t - now > 15000) fail('the mic never opened');
  }
  return t;
}

/// "Hallo, Nico!", as the mic hears it, with the room around it.
Future<int> _hello(WidgetTester tester, _Page page, int now) async {
  var t = await _feed(tester, page, now, 400, _room);
  t = await _feed(tester, page, t, 250, _voice);
  t = await _feed(tester, page, t, 80, _room);
  t = await _feed(tester, page, t, 450, _voice);
  return _feed(tester, page, t, 600, _room);
}

/// Steps the app's lifecycle to [to] through the states between.
void _lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

const _toBackground = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _toForeground = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

/// The time the ask line's buttons are in and take taps.
int get _askButtonsIn =>
    _breathMs +
    _speakMs +
    MicLines.ask.chipsAt! -
    _buttonsLeadMs +
    _buttonsInMs;

/// Opens the page and allows the mic; the time the mic is open.
Future<int> _toListening(WidgetTester tester, _Page page) async {
  var t = await _until(tester, 0, _askButtonsIn);
  await tester.tap(find.text('Mikrofon erlauben'));
  t = await _untilShown(tester, t, MicLines.say.text);
  t = await _until(
    tester,
    t,
    t + _speakMs + MicLines.say.end + _micAfterMs + 50,
  );
  expect(page.listener.isOpen, isTrue, reason: 'the mic opens after his line');
  return t;
}

void main() {
  testWidgets('never asked: he asks, and the buttons come in on his word', (
    tester,
  ) async {
    final page = await _open(tester);
    expect(find.text(MicLines.ask.text), findsNothing, reason: 'the breath');
    var t = await _until(tester, 0, _breathMs + 20);
    expect(find.text(MicLines.ask.text), findsOneWidget);
    expect(page.played(MicLines.ask), isFalse);
    t = await _until(tester, t, _breathMs + _speakMs + 20);
    expect(page.played(MicLines.ask), isTrue);
    // Not before "Mikrofon": they're not tappable yet.
    await tester.tap(find.text('Mikrofon erlauben'), warnIfMissed: false);
    expect(page.access.requests, 0);
    t = await _until(tester, t, _askButtonsIn);
    await tester.tap(find.text('Mikrofon erlauben'));
    await tester.tap(find.text('Mikrofon erlauben'), warnIfMissed: false);
    await tester.pump();
    expect(page.access.requests, 1, reason: 'one question, however many taps');
    expect(page.voice(MicLines.ask).calls, contains('stop'));
    await _until(tester, t, t + 3000);
  });

  testWidgets('English under his words and on the buttons only for A0, A1 '
      'or an unknown level', (tester) async {
    for (final (level, english) in [
      (CefrLevel.a0, true),
      (CefrLevel.a1, true),
      (null, true),
      (CefrLevel.b1, false),
    ]) {
      final page = await _open(tester, level: level);
      await _until(tester, 0, _askButtonsIn);
      expect(
        find.text(MicLines.ask.hint!),
        english ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Allow the microphone'),
        english ? findsOneWidget : findsNothing,
      );
      expect(page.done, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('allowed: he asks for a hello, hears it, and hands Nico on', (
    tester,
  ) async {
    final page = await _open(tester);
    var t = await _toListening(tester, page);
    expect(page.access.requests, 1);
    expect(find.byType(TutorOrb), findsOneWidget);
    expect(
      tester.widget<TutorOrb>(find.byType(TutorOrb)).state,
      OrbState.listening,
    );
    expect(find.text('Ich höre zu…'), findsOneWidget);
    page.listener.closing = Completer<void>();
    t = await _hello(tester, page, t);
    expect(page.listener.closes, 1, reason: 'heard: the mic closes at once');
    t = await _until(tester, t, t + _takeInMs + 200);
    expect(
      page.played(MicLines.heard),
      isFalse,
      reason: 'never over the mic: his voice waits for it to close',
    );
    page.listener.closing!.complete();
    t = await _until(tester, t, t + 100);
    expect(page.played(MicLines.heard), isTrue);
    expect(find.text(MicLines.heard.text), findsOneWidget);
    t = await _until(
      tester,
      t,
      t + MicLines.heard.end + _afterLastMs + _clearMs + 100,
    );
    expect(page.done, [MicOutcome.heard]);
    expect(page.presence.handedOverMood, isNotNull);
  });

  testWidgets('the mic never opens while a line is still loading', (
    tester,
  ) async {
    final held = Completer<bool>();
    final page = await _open(
      tester,
      permission: MicPermission.granted,
      loading: (asset) => asset == MicLines.off.clip ? held.future : null,
    );
    var t = await _untilShown(tester, 0, MicLines.say.text);
    t = await _until(tester, t, t + _speakMs + MicLines.say.end + 1000);
    expect(page.listener.opens, 0);
    held.complete(true);
    t = await _until(tester, t, t + 100);
    expect(page.listener.opens, 1);
    await _until(tester, t, t + 500);
  });

  testWidgets('granted already: straight to the hello, no question', (
    tester,
  ) async {
    final page = await _open(tester, permission: MicPermission.granted);
    await _untilShown(tester, 0, MicLines.say.text);
    expect(find.text(MicLines.ask.text), findsNothing);
    expect(page.access.requests, 0);
    await _until(tester, 0, 4000);
  });

  testWidgets('Später: on without asking', (tester) async {
    final page = await _open(tester);
    final t = await _until(tester, 0, _askButtonsIn);
    await tester.tap(find.text('Später'));
    await _until(tester, t, t + _nextAfterMs + _clearMs + 100);
    expect(page.done, [MicOutcome.later]);
    expect(page.access.requests, 0);
  });

  testWidgets('turned down: he is fine with it, Settings, and back with the '
      'mic on, the hello', (tester) async {
    final page = await _open(tester, allows: false);
    var t = await _until(tester, 0, _askButtonsIn);
    await tester.tap(find.text('Mikrofon erlauben'));
    t = await _untilShown(tester, t, MicLines.denied.text);
    final buttonsAt = t + _speakMs + MicLines.denied.chipsAt! - _buttonsLeadMs;
    t = await _until(tester, t, buttonsAt + _buttonsInMs);
    expect(page.played(MicLines.denied), isTrue);
    await tester.tap(find.text('Einstellungen öffnen'));
    await tester.pump();
    expect(page.access.settings, 1);
    // Away to Settings, the mic switched on there, and back.
    _lifecycle(tester, _toBackground);
    page.access.now = MicPermission.granted;
    _lifecycle(tester, _toForeground);
    t = await _untilShown(tester, t, MicLines.say.text);
    await _until(tester, t, t + 3000);
    expect(page.listener.opens, 1);
    expect(page.done, isEmpty);
  });

  testWidgets('back without the mic: nothing changes', (tester) async {
    final page = await _open(tester, allows: false);
    var t = await _until(tester, 0, _askButtonsIn);
    await tester.tap(find.text('Mikrofon erlauben'));
    t = await _untilShown(tester, t, MicLines.denied.text);
    _lifecycle(tester, _toBackground);
    _lifecycle(tester, _toForeground);
    t = await _until(tester, t, t + 2000);
    expect(find.text(MicLines.denied.text), findsOneWidget);
    expect(page.listener.opens, 0);
    t = await _until(tester, t, t + MicLines.denied.end + 1000);
    await tester.tap(find.text('Weiter'));
    await _until(tester, t, t + _clearMs + 100);
    expect(page.done, [MicOutcome.denied]);
  });

  testWidgets('already off: "noch aus", not "später"', (tester) async {
    final page = await _open(tester, permission: MicPermission.denied);
    await _untilShown(tester, 0, MicLines.off.text);
    expect(find.text(MicLines.ask.text), findsNothing);
    await _until(tester, 0, 6000);
    expect(page.played(MicLines.off), isTrue);
    expect(page.played(MicLines.denied), isFalse);
  });

  testWidgets('Android, turned down earlier in this run: "noch aus" too', (
    tester,
  ) async {
    await _open(tester, permission: MicPermission.unknown, deniedThisRun: true);
    await _untilShown(tester, 0, MicLines.off.text);
    await _until(tester, 0, 6000);
  });

  testWidgets('not heard: he says so once; Nochmal listens again, silent; '
      'Weiter goes on', (tester) async {
    final page = await _open(tester);
    var t = await _toListening(tester, page);
    t = await _feed(tester, page, t, _listenMs, _room);
    t = await _untilShown(tester, t, MicLines.quiet.text);
    expect(page.listener.closes, 1);
    final buttonsAt = t + MicLines.quiet.chipsAt! - _buttonsLeadMs;
    t = await _until(tester, t, buttonsAt + _takeInMs + _buttonsInMs);
    expect(page.played(MicLines.quiet), isTrue);
    await tester.tap(find.text('Nochmal'));
    t = await _untilShown(tester, t, MicLines.say.text);
    t = await _until(tester, t, t + 200);
    expect(page.listener.opens, 2, reason: 'at once, no line first');
    expect(
      page.voice(MicLines.say).calls.where((c) => c == 'play'),
      hasLength(1),
    );
    t = await _feed(tester, page, t, _listenMs, _room);
    t = await _untilShown(tester, t, MicLines.quiet.text);
    t = await _until(tester, t, t + 1000);
    expect(
      page.voice(MicLines.quiet).calls.where((c) => c == 'play'),
      hasLength(1),
      reason: 'the second time the words are enough',
    );
    await tester.tap(find.text('Weiter'));
    await _until(tester, t, t + _clearMs + 100);
    expect(page.done, [MicOutcome.wentOn]);
  });

  testWidgets('speaking as the time runs out: he listens a little longer', (
    tester,
  ) async {
    final page = await _open(tester, permission: MicPermission.granted);
    var t = await _untilOpen(tester, page, 0);
    final opened = t;
    // Quiet until just before the end, then a long word that runs over.
    t = await _feed(tester, page, t, _listenMs - 300, _room);
    t = await _feed(tester, page, t, 700, _voice);
    expect(find.text(MicLines.quiet.text), findsNothing);
    t = await _feed(tester, page, t, 600, _room);
    expect(t - opened, lessThan(_listenMs + _overtimeMs + 100));
    t = await _until(tester, t, t + 1500);
    expect(find.text(MicLines.heard.text), findsOneWidget);
  });

  testWidgets('a mic that stops by itself counts as not heard', (tester) async {
    final page = await _open(tester, permission: MicPermission.granted);
    var t = await _until(tester, 0, 4000);
    page.listener.end();
    t = await _untilShown(tester, t, MicLines.quiet.text);
    await _until(tester, t, t + 4000);
  });

  testWidgets('a mic that cannot open, turned off meanwhile: "noch aus"', (
    tester,
  ) async {
    final page = await _open(tester, permission: MicPermission.granted);
    page.listener.fails = true;
    var t = await _untilShown(tester, 0, MicLines.say.text);
    page.access.now = MicPermission.denied;
    t = await _untilShown(tester, t, MicLines.off.text);
    await _until(tester, t, t + 5000);
  });

  testWidgets('hidden while listening: the mic closes, and opens again', (
    tester,
  ) async {
    final page = await _open(tester, permission: MicPermission.granted);
    final t = await _until(tester, 0, 4000);
    expect(page.listener.isOpen, isTrue);
    _lifecycle(tester, _toBackground);
    await tester.pump();
    expect(page.listener.isOpen, isFalse);
    // Away longer than the listening time: still listening when back.
    await _until(tester, t, t + _listenMs + 2000);
    expect(find.text(MicLines.quiet.text), findsNothing);
    _lifecycle(tester, _toForeground);
    await tester.pump();
    await tester.pump();
    expect(page.listener.isOpen, isTrue);
    expect(page.listener.opens, 2);
  });

  testWidgets('leaving mid-listen lets go of the mic and the voices', (
    tester,
  ) async {
    final page = await _open(tester, permission: MicPermission.granted);
    await _until(tester, 0, 4000);
    expect(page.listener.isOpen, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(page.listener.isOpen, isFalse);
    for (final voice in page.voices.values) {
      expect(voice.calls, contains('dispose'));
    }
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Android back goes on from where it is', (tester) async {
    final page = await _open(tester);
    final t = await _until(tester, 0, _askButtonsIn);
    await tester.binding.handlePopRoute();
    await _until(tester, t, t + _clearMs + 100);
    expect(page.done, [MicOutcome.later]);
  });

  testWidgets('reduce motion: in place at once, the pauses kept', (
    tester,
  ) async {
    final page = await _open(tester, reduceMotion: true);
    var t = await _until(tester, 0, _breathMs + 20);
    expect(find.text(MicLines.ask.text), findsOneWidget);
    expect(page.played(MicLines.ask), isTrue, reason: 'no wait to speak');
    t = await _until(tester, t, _breathMs + MicLines.ask.chipsAt! + 50);
    await tester.tap(find.text('Später'));
    await _until(tester, t, t + _nextAfterMs + 50);
    expect(page.done, [MicOutcome.later]);
  });

  testWidgets('screen readers hear his words in German and the buttons with '
      'their English', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, level: CefrLevel.a0);
    await _until(tester, 0, _askButtonsIn);
    final button = tester.getSemantics(find.text('Mikrofon erlauben'));
    expect(button.attributedLabel.string, 'Mikrofon erlauben');
    expect(button.attributedHint.string, 'Allow the microphone');
    expect(find.bySemanticsLabel(MicLines.ask.text), findsOneWidget);
    semantics.dispose();
  });

  for (final size in const [Size(440, 956), Size(390, 844), Size(375, 667)]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets('fits under him: ${size.width.round()}×'
          '${size.height.round()} at ×$scale', (tester) async {
        final page = await _open(
          tester,
          level: CefrLevel.a0,
          allows: false,
          size: size,
          textScale: scale,
        );
        var t = await _until(tester, 0, _askButtonsIn);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Mikrofon erlauben'));
        t = await _untilShown(tester, t, MicLines.denied.text);
        await _until(tester, t, t + MicLines.denied.end + 1500);
        expect(tester.takeException(), isNull);
        expect(page.done, isEmpty);
      });
    }
  }
}
