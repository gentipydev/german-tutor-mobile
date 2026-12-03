import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// Stands in for Nico's recorded voice: silent, it notes what it's asked,
/// and runs the cues it's given on the clock, as if the clip played from
/// the moment it's asked to (unless it [stalls]).
class _FakeVoice extends VoiceClip {
  _FakeVoice(
    super.asset,
    super.lipSync, {
    super.track,
    this.loads = true,
    this.stalls = false,
  });

  final bool loads;
  final bool stalls;
  final calls = <String>[];
  final _playing = <Timer>[];

  @override
  Future<bool> load() async {
    calls.add('load');
    return loads;
  }

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    calls.add('play');
    if (stalls) return;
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

/// When Nico starts talking, in ms after the screen opens.
const _speakMs = 1970;

/// Where [ms] into the invitation falls on the screen's clock, for
/// [greeting].
int _invitation(Greeting greeting, int ms) => _speakMs + greeting.inviteAt + ms;

/// Opens the sign-in screen at [hour] o'clock on a phone-sized view, without
/// the accelerometer, and plays the intro through unless [playIntro] is off.
/// Nico's voice is [voice], else a silent one.
Future<void> _open(
  WidgetTester tester, {
  required Future<bool> Function(SignInProvider provider) onSignIn,
  int hour = 14,
  VoidCallback? onWelcomed,
  TutorPresence? presence,
  bool reduceMotion = false,
  bool playIntro = true,
  VoiceClip Function(String asset, TutorLipSync lipSync, {VisemeTrack? track})?
  voice,
}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: SignInScreen(
        onSignIn: onSignIn,
        onWelcomed: onWelcomed,
        presence: presence,
        clock: () => DateTime(2026, 11, 28, hour),
        tiltEvents: const Stream.empty(),
        voice: voice ?? _FakeVoice.new,
      ),
    ),
  );
  // Long enough for any greeting: everything is in place by then (the
  // second pump lets what started in the first one run).
  if (playIntro) {
    await tester.pump(const Duration(milliseconds: 7000));
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Opens the screen with a greeting voice that [loads] (or not) and
/// [stalls] (or not); returns it once the screen has made it.
Future<_FakeVoice> _openWithVoice(
  WidgetTester tester, {
  int hour = 14,
  bool loads = true,
  bool stalls = false,
  bool reduceMotion = false,
  Future<bool> Function(SignInProvider provider)? onSignIn,
}) async => (await _openWithVoices(
  tester,
  hour: hour,
  loads: loads,
  stalls: stalls,
  reduceMotion: reduceMotion,
  onSignIn: onSignIn,
)).greeting;

/// Opens the screen with Nico's two clips, the greeting (which [loads] and
/// [stalls], or not) and the welcome (which [welcomeLoads] and
/// [welcomeStalls], or not); returns them once the screen has made them.
Future<({_FakeVoice greeting, _FakeVoice welcome})> _openWithVoices(
  WidgetTester tester, {
  int hour = 14,
  bool loads = true,
  bool stalls = false,
  bool welcomeLoads = true,
  bool welcomeStalls = false,
  bool reduceMotion = false,
  bool playIntro = false,
  Future<bool> Function(SignInProvider provider)? onSignIn,
  VoidCallback? onWelcomed,
  TutorPresence? presence,
}) async {
  final made = <String, _FakeVoice>{};
  await _open(
    tester,
    onSignIn: onSignIn ?? (_) async => false,
    onWelcomed: onWelcomed,
    presence: presence,
    hour: hour,
    reduceMotion: reduceMotion,
    playIntro: playIntro,
    voice: (asset, lipSync, {track}) {
      final welcome = asset == Welcome.clip;
      return made[asset] = _FakeVoice(
        asset,
        lipSync,
        track: track,
        loads: welcome ? welcomeLoads : loads,
        stalls: welcome ? welcomeStalls : stalls,
      );
    },
  );
  expect(made, hasLength(2));
  return (
    greeting: made.values.singleWhere((voice) => voice.asset != Welcome.clip),
    welcome: made[Welcome.clip]!,
  );
}

/// Pumps until [ms] after the screen opened, given it's been [now] ms.
Future<int> _until(WidgetTester tester, int now, int ms) async {
  await tester.pump(Duration(milliseconds: ms - now));
  return ms;
}

/// How far [finder] has faded in (its least faded-in ancestor).
double _opacity(WidgetTester tester, Finder finder) => tester
    .widgetList<FadeTransition>(
      find.ancestor(of: finder, matching: find.byType(FadeTransition)),
    )
    .map((f) => f.opacity.value)
    .fold(1.0, (a, b) => a < b ? a : b);

double _shown(WidgetTester tester, String text) =>
    _opacity(tester, find.text(text));

/// The Google button (the first), and the Facebook one.
Finder _buttonFor(SignInProvider provider) =>
    find.byWidgetPredicate((w) => w is SignInButton && w.provider == provider);

final _button = _buttonFor(SignInProvider.google);
final _facebook = _buttonFor(SignInProvider.facebook);

TutorCharacter _face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(find.byType(TutorCharacter));

/// The target opacity of the "Ich bin Nico." line.
double _introductionOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find
          .ancestor(
            of: find.text('Nico.'),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    )
    .opacity;

/// Lets a cross-fade or a rolling word finish and leave the tree.
Future<void> _settleSwitch(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

void main() {
  testWidgets('the button signs in, and is disabled while it runs', (
    tester,
  ) async {
    final done = Completer<bool>();
    var calls = 0;
    await _open(
      tester,
      onSignIn: (_) {
        calls++;
        return done.future;
      },
    );
    await tester.tap(_button);
    await tester.pump();
    expect(calls, 1);
    expect(tester.widget<SignInButton>(_button).busy, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(_button);
    expect(calls, 1);
    done.complete(false);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a failed sign-in shows a toast; backing out shows none', (
    tester,
  ) async {
    var fail = true;
    await _open(
      tester,
      onSignIn: (_) async {
        if (fail) throw Exception('network down');
        return false;
      },
    );
    await tester.tap(_button);
    await tester.pump();
    expect(_face(tester).mood, TutorMood.reassuring);
    expect(find.text('Hoppla!'), findsOneWidget);
    expect(find.textContaining("Sign-in didn't work"), findsOneWidget);

    // Trying again sends the toast away.
    fail = false;
    await tester.tap(_button);
    await tester.pump();
    await _settleSwitch(tester);
    expect(find.text('Hoppla!'), findsNothing);
    expect(_face(tester).mood, TutorMood.neutral);
  });

  for (final (hour, greeting) in [
    (8, 'Guten Morgen!'),
    (14, 'Hallo!'),
    (20, 'Guten Abend!'),
    (2, 'Na, noch wach?'),
  ]) {
    testWidgets('at $hour:00 Nico opens with "$greeting"', (tester) async {
      await _open(tester, onSignIn: (_) async => false, hour: hour);
      expect(find.text(greeting), findsOneWidget);
      expect(find.text('Nico.'), findsOneWidget);
    });
  }

  for (final (hour, clip) in [
    (8, 'guten_morgen'),
    (14, 'hallo'),
    (20, 'guten_abend'),
    (2, 'noch_wach'),
  ]) {
    testWidgets('at $hour:00 he says it out loud ($clip), with the hello', (
      tester,
    ) async {
      final voice = await _openWithVoice(tester, hour: hour);
      expect(voice.asset, 'audio/greetings/$clip.wav');
      expect(voice.lipSync, same(_face(tester).lipSync));
      // His mouth follows the clip's own hand-timed shapes.
      final greeting = Greeting.all.singleWhere((g) => g.clip == voice.asset);
      expect(voice.track, same(greeting.mouth));
      expect(voice.calls, ['load']);

      // Not before the hello is under way...
      await tester.pump(const Duration(milliseconds: 1900));
      expect(_face(tester).mood, TutorMood.hello);
      expect(voice.calls, ['load']);
      // ...then he says it.
      await tester.pump(const Duration(milliseconds: 100)); // 2.0 s
      expect(voice.calls, ['load', 'play']);
    });
  }

  testWidgets('"Ich bin Nico." comes in as he gets to it', (tester) async {
    // "Na, noch wach?", a long pause, then "Ich bin Nico."
    final greeting = Greeting.nochWach;
    await _openWithVoice(tester, hour: 2);
    // The words lead his voice by 0.1 s.
    final at = _speakMs + greeting.introAt - 100;
    var now = await _until(tester, 0, 3000);
    // Where the words would come without a voice: not yet.
    expect(_shown(tester, 'Ich'), 0);
    now = await _until(tester, now, at - 10);
    expect(_shown(tester, 'Ich'), 0);
    now = await _until(tester, now, at + 10); // started
    now = await _until(tester, now, at + 100);
    expect(_shown(tester, 'Ich'), greaterThan(0));
    await _until(tester, now, at + 700);
    expect(_shown(tester, 'Ich'), 1);
    expect(_shown(tester, 'Nico.'), 1);
  });

  testWidgets('the "G" comes in as he says "Google", the row as he says '
      '"Facebook"', (tester) async {
    final greeting = Greeting.hallo;
    await _openWithVoice(tester);
    final middle = tester.getCenter(find.byType(Scaffold)).dx;
    // Each leads its word a little: the G by 0.1 s, the row by 0.15 s.
    final g = _invitation(greeting, Invitation.google - 100);
    final row = _invitation(greeting, Invitation.facebook - 150);

    var now = await _until(tester, 0, g - 10);
    expect(_opacity(tester, _button), 0);
    await tester.tap(_button, warnIfMissed: false); // not there yet
    now = await _until(tester, now, g + 10);
    now = await _until(tester, now, g + 100);
    expect(_opacity(tester, _button), greaterThan(0));
    // The "G" is there on its own, in the middle; the "f" waits behind it.
    now = await _until(tester, now, row - 10);
    expect(_opacity(tester, _button), 1);
    expect(_opacity(tester, _facebook), 0);
    expect(tester.getCenter(_button).dx, moreOrLessEquals(middle));
    expect(tester.getCenter(_facebook).dx, moreOrLessEquals(middle));

    // Halfway: they're parting, either side of the middle.
    now = await _until(tester, now, row + 10);
    now = await _until(tester, now, row + 225);
    final google = tester.getCenter(_button).dx;
    final facebook = tester.getCenter(_facebook).dx;
    expect(google, lessThan(middle));
    expect(facebook, greaterThan(middle));
    expect((google + facebook) / 2, moreOrLessEquals(middle));

    // Open: side by side, still centred.
    await _until(tester, now, row + 500);
    final gRect = tester.getRect(_button);
    final fRect = tester.getRect(_facebook);
    expect(fRect.left, greaterThan(gRect.right));
    expect((gRect.center.dx + fRect.center.dx) / 2, moreOrLessEquals(middle));
  });

  testWidgets('just before "Google" he looks down at the buttons', (
    tester,
  ) async {
    final greeting = Greeting.hallo;
    await _openWithVoice(tester);
    final look = _face(tester).look!;
    final gestures = <TutorGesture>[];
    final subscription = _face(tester).gestures!
        .where((g) => g != TutorGesture.flare)
        .listen(gestures.add);
    addTearDown(subscription.cancel);
    var browLifts = 0;
    final cueSubscription = look.cues.listen((_) => browLifts++);
    addTearDown(cueSubscription.cancel);
    // His eyes lead the word by 0.35 s.
    final at = _invitation(greeting, Invitation.google - 350);

    var now = await _until(tester, 0, at - 10);
    expect(look.target.dy, greaterThanOrEqualTo(0));
    now = await _until(tester, now, at + 10);
    // Down to the buttons, below the face, as a UI moment...
    expect(look.target.dx.abs(), lessThan(0.05));
    expect(look.target.dy, lessThan(-0.5));
    expect(look.activeSource, TutorLookSource.event);
    // ...with no brow lift, and no blink or other gesture.
    await tester.pump();
    expect(browLifts, 0);
    expect(gestures, [TutorGesture.blink]); // the look-around's
    await _until(tester, now, at + 100);
  });

  testWidgets('if his voice stalls, the buttons come anyway', (tester) async {
    final greeting = Greeting.hallo;
    await _openWithVoice(tester, stalls: true);
    final g = _invitation(greeting, Invitation.google - 100);
    final row = _invitation(greeting, Invitation.facebook - 150);
    var now = await _until(tester, 0, g + 10);
    expect(_opacity(tester, _button), 0);
    // Half a second late, they come.
    now = await _until(tester, now, g + 500 + 10);
    now = await _until(tester, now, g + 500 + 500);
    expect(_opacity(tester, _button), 1);
    now = await _until(tester, now, row + 500 + 10);
    await _until(tester, now, row + 500 + 500);
    expect(
      tester.getRect(_facebook).left,
      greaterThan(tester.getRect(_button).right),
    );
  });

  testWidgets('without his voice the page keeps its own times', (tester) async {
    final voice = await _openWithVoice(tester, loads: false);
    final look = _face(tester).look!;
    var now = await _until(tester, 0, 2350);
    expect(_shown(tester, 'Ich'), 0);
    now = await _until(tester, now, 2450); // started
    now = await _until(tester, now, 2810);
    // He still looks down at the buttons as they come.
    expect(look.target.dy, lessThan(-0.5));
    now = await _until(tester, now, 3050);
    expect(_shown(tester, 'Nico.'), 1);
    expect(_opacity(tester, _button), 0);
    now = await _until(tester, now, 3160);
    now = await _until(tester, now, 3600);
    expect(_opacity(tester, _button), 1);
    await _until(tester, now, 4100);
    expect(
      tester.getRect(_facebook).left,
      greaterThan(tester.getRect(_button).right),
    );
    expect(voice.calls, ['load']);
  });

  testWidgets('signing in mid-sentence: he stops, the row opens and he '
      'lets go of his look', (tester) async {
    final greeting = Greeting.hallo;
    final done = Completer<bool>();
    final voice = await _openWithVoice(tester, onSignIn: (_) => done.future);
    final look = _face(tester).look!;
    // The "G" is there; "Facebook" hasn't come yet.
    final now = await _until(
      tester,
      0,
      _invitation(greeting, Invitation.google + 300),
    );
    expect(look.activeSource, TutorLookSource.event);
    expect(
      tester.getCenter(_facebook).dx,
      moreOrLessEquals(tester.getCenter(_button).dx),
    );
    await tester.tap(_button);
    await tester.pump();
    expect(voice.calls, ['load', 'play', 'stop']);
    expect(look.activeSource, isNot(TutorLookSource.event));
    expect(_face(tester).mood, TutorMood.thinking);
    await _until(tester, now, now + 600);
    expect(
      tester.getRect(_facebook).left,
      greaterThan(tester.getRect(_button).right),
    );
    // Backed out: both buttons work again.
    done.complete(false);
    await tester.pump();
    expect(tester.widget<SignInButton>(_facebook).onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox());
    expect(voice.calls.last, 'dispose');
  });

  testWidgets('with reduce motion he says it straight away', (tester) async {
    final voice = await _openWithVoice(tester, reduceMotion: true);
    await tester.pump();
    expect(voice.calls, ['load', 'play']);
    await tester.pump(const Duration(seconds: 3));
    expect(voice.calls, ['load', 'play']);
  });

  testWidgets('Nico looks around, blinks, then sees you and says hello', (
    tester,
  ) async {
    await _open(tester, onSignIn: (_) async => false, playIntro: false);
    final gestures = <TutorGesture>[];
    final subscription = _face(tester).gestures!
        .where((g) => g != TutorGesture.flare)
        .listen(gestures.add);
    addTearDown(subscription.cancel);
    final look = _face(tester).look!;

    // Busy as he fades in: up and aside, as if reading.
    await tester.pump(const Duration(milliseconds: 500));
    expect(look.target.dx, greaterThan(0.3));
    expect(look.target.dy, greaterThan(0));
    expect(_face(tester).mood, TutorMood.neutral);

    // He looks around the other way, blinking as his eyes set off.
    await tester.pump(const Duration(milliseconds: 600)); // 1.1 s
    expect(look.target.dx, lessThan(-0.3));
    expect(gestures, [TutorGesture.blink]);
    expect(_face(tester).mood, TutorMood.neutral);

    // He sees you: eye contact first, the hello a beat later.
    await tester.pump(const Duration(milliseconds: 500)); // 1.6 s
    expect(look.target, Offset.zero);
    expect(look.activeSource, TutorLookSource.event);
    expect(_face(tester).mood, TutorMood.neutral);
    await tester.pump(const Duration(milliseconds: 200)); // 1.8 s
    expect(_face(tester).mood, TutorMood.hello);

    // The hello ends on the rest pose and stays: nothing hands back.
    await tester.pump(const Duration(seconds: 7)); // 8.8 s
    expect(_face(tester).mood, TutorMood.hello);
    expect(gestures, [TutorGesture.blink]);
  });

  group('where his face loads (the app, not these tests)', () {
    setUp(() => TutorCharacter.debugLoads = true);
    tearDown(() => TutorCharacter.debugLoads = null);

    testWidgets('the intro waits for his face, then runs as always from '
        'there: he fades in reading, looks around with a blink, sees you, '
        'says hello', (tester) async {
      final voice = await _openWithVoice(tester);
      final gestures = <TutorGesture>[];
      final subscription = _face(tester).gestures!
          .where((g) => g != TutorGesture.flare)
          .listen(gestures.add);
      addTearDown(subscription.cancel);
      final look = _face(tester).look!;

      // A cold start: his face is still loading, then drawn unseen for a
      // moment. Nothing of the intro yet.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(
        _opacity(tester, find.byType(TutorCharacter)),
        inExclusiveRange(0, 0.01),
      );
      expect(look.target, Offset.zero);
      expect(gestures, isEmpty);
      expect(voice.calls, ['load']);

      // It shows: the intro from its start (its fade from the next frame, as
      // in the app).
      _face(tester).onShown!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(look.target.dx, greaterThan(0.3)); // reading, up and aside
      expect(
        _opacity(tester, find.byType(TutorCharacter)),
        inExclusiveRange(0, 1),
      );
      await tester.pump(const Duration(milliseconds: 600)); // 1.1 s in
      expect(_opacity(tester, find.byType(TutorCharacter)), 1);
      expect(look.target.dx, lessThan(-0.3));
      expect(gestures, [TutorGesture.blink]);
      await tester.pump(const Duration(milliseconds: 800)); // 1.9 s in
      expect(_face(tester).mood, TutorMood.hello);
      expect(voice.calls, ['load']);
      await tester.pump(const Duration(milliseconds: 100)); // 2.0 s in
      expect(voice.calls, ['load', 'play']);
      // A second word that it shows changes nothing.
      _face(tester).onShown!();
      await tester.pump(const Duration(seconds: 8));
      expect(gestures, [TutorGesture.blink]);
      expect(voice.calls, ['load', 'play']);
    });

    testWidgets('a face that never loads holds the intro up 1.5 s at most', (
      tester,
    ) async {
      final voice = await _openWithVoice(tester);
      await tester.pump(const Duration(milliseconds: 1500 + _speakMs - 10));
      expect(voice.calls, ['load']);
      await tester.pump(const Duration(milliseconds: 20));
      expect(voice.calls, ['load', 'play']);
      await tester.pump(const Duration(seconds: 8));
    });
  });

  testWidgets('the nudge waits until he has finished, then comes once', (
    tester,
  ) async {
    final greeting = Greeting.hallo;
    await _openWithVoice(tester);
    final gestures = <TutorGesture>[];
    final subscription = _face(tester).gestures!
        .where((g) => g != TutorGesture.flare)
        .listen(gestures.add);
    addTearDown(subscription.cancel);
    final nudge = _invitation(greeting, Invitation.end) + 4000;
    var now = await _until(tester, 0, nudge - 10);
    expect(gestures, [TutorGesture.blink]);
    now = await _until(tester, now, nudge + 10);
    expect(gestures, [TutorGesture.blink, TutorGesture.browFlash]);
    await _until(tester, now, nudge + 8000);
    expect(gestures, [TutorGesture.blink, TutorGesture.browFlash]);
  });

  testWidgets('the Facebook button signs in with Facebook; Google waits', (
    tester,
  ) async {
    final done = Completer<bool>();
    final asked = <SignInProvider>[];
    await _open(
      tester,
      onSignIn: (provider) {
        asked.add(provider);
        return done.future;
      },
    );
    await tester.tap(_facebook);
    await tester.pump();
    expect(asked, [SignInProvider.facebook]);
    expect(tester.widget<SignInButton>(_facebook).busy, isTrue);
    final google = tester.widget<SignInButton>(_button);
    expect(google.busy, isFalse);
    expect(google.onPressed, isNull);
    await tester.tap(_button, warnIfMissed: false);
    expect(asked, [SignInProvider.facebook]);

    done.complete(false);
    await tester.pump();
    expect(tester.widget<SignInButton>(_button).onPressed, isNotNull);
    expect(tester.widget<SignInButton>(_facebook).busy, isFalse);
  });

  testWidgets('the button only works once it has appeared', (tester) async {
    final greeting = Greeting.hallo;
    var calls = 0;
    await _open(
      tester,
      onSignIn: (_) async {
        calls++;
        return false;
      },
      playIntro: false,
    );
    final g = _invitation(greeting, Invitation.google - 100);
    var now = await _until(tester, 0, 500);
    await tester.tap(_button, warnIfMissed: false);
    now = await _until(tester, now, g - 10);
    await tester.tap(_button, warnIfMissed: false);
    expect(calls, 0);

    // It takes taps as it pops in, with "Google".
    await _until(tester, now, g + 50);
    await tester.tap(_button);
    expect(calls, 1);
  });

  testWidgets('with reduce motion everything is in place at once', (
    tester,
  ) async {
    await _open(
      tester,
      onSignIn: (_) async => false,
      reduceMotion: true,
      playIntro: false,
    );
    expect(
      tester.getRect(_facebook).left,
      greaterThan(tester.getRect(_button).right),
    );
    expect(_opacity(tester, _button), 1);
    expect(_opacity(tester, _facebook), 1);
    for (final text in ['Hallo!', 'Ich', 'Nico.']) {
      final fades = tester.widgetList<FadeTransition>(
        find.ancestor(
          of: find.text(text),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(
        fades.map((f) => f.opacity.value),
        everyElement(1.0),
        reason: text,
      );
    }
    // Nothing keeps moving: no look-around, no blink, no hello, no look
    // down at the buttons.
    final gestures = <TutorGesture>[];
    final subscription = _face(tester).gestures!
        .where((g) => g != TutorGesture.flare)
        .listen(gestures.add);
    addTearDown(subscription.cancel);
    await tester.pump(const Duration(seconds: 8));
    expect(_face(tester).mood, TutorMood.neutral);
    expect(_face(tester).look!.target, Offset.zero);
    expect(gestures, isEmpty);
  });

  testWidgets('a successful sign-in: he says "Herzlich willkommen!" as it '
      'rolls in, then moves on', (tester) async {
    var welcomed = false;
    final voices = await _openWithVoices(
      tester,
      onSignIn: (_) async => true,
      onWelcomed: () => welcomed = true,
      playIntro: true,
    );
    final welcome = voices.welcome;
    expect(welcome.asset, Welcome.clip);
    expect(welcome.track, same(Welcome.mouth));
    expect(welcome.lipSync, same(_face(tester).lipSync));
    // Ready, but quiet until someone has signed in.
    expect(welcome.calls, ['load']);
    expect(find.byType(Lottie), findsNothing);

    await tester.tap(_button);
    await tester.pump();
    // He says it as the words roll in: the greeting's clip has stopped.
    expect(welcome.calls, ['load', 'play']);
    expect(voices.greeting.calls.last, 'stop');
    expect(_face(tester).mood, TutorMood.welcome);
    var now = await _until(tester, 0, 500);
    await tester.pump();
    expect(find.text(Welcome.text), findsOneWidget);
    // The welcome stands alone: the introduction and the buttons have gone.
    expect(_introductionOpacity(tester), 0);
    expect(_opacity(tester, _button), 0);
    expect(_opacity(tester, _facebook), 0);
    // ...and confetti takes the buttons' place, under the welcome.
    final confetti = find.byType(Lottie);
    expect(confetti, findsOneWidget);
    expect(
      tester.getCenter(confetti).dy,
      greaterThan(tester.getCenter(find.text(Welcome.text)).dy),
    );

    // He has said it at Welcome.end; a beat later his words drift up and
    // fade...
    now = await _until(tester, now, Welcome.end + 450);
    expect(_shown(tester, Welcome.text), 1);
    expect(welcomed, isFalse);
    now = await _until(tester, now, Welcome.end + 550); // they set off
    now = await _until(tester, now, Welcome.end + 750);
    expect(_shown(tester, Welcome.text), inExclusiveRange(0.0, 1.0));
    expect(welcomed, isFalse);
    // ...and with only Nico left, the page hands him over, still smiling.
    await _until(tester, now, Welcome.end + 1000);
    expect(_shown(tester, Welcome.text), 0);
    expect(welcomed, isTrue);
    expect(_face(tester).mood, TutorMood.welcome);

    await tester.pumpWidget(const SizedBox());
    expect(welcome.calls.last, 'dispose');
  });

  testWidgets('if his voice stalls, the welcome moves on anyway', (
    tester,
  ) async {
    var welcomed = false;
    final voices = await _openWithVoices(
      tester,
      onSignIn: (_) async => true,
      onWelcomed: () => welcomed = true,
      playIntro: true,
      welcomeStalls: true,
    );
    await tester.tap(_button);
    await tester.pump();
    expect(voices.welcome.calls, ['load', 'play']);
    var now = await _until(tester, 0, Welcome.end + 950);
    expect(_shown(tester, Welcome.text), 1);
    // Half a second late, the words leave, then he's handed over.
    now = await _until(tester, now, Welcome.end + 1050);
    now = await _until(tester, now, Welcome.end + 1350);
    expect(_shown(tester, Welcome.text), lessThan(1));
    expect(welcomed, isFalse);
    await _until(tester, now, Welcome.end + 1500);
    expect(welcomed, isTrue);
  });

  testWidgets('without his voice the welcome is silent: a closed smile', (
    tester,
  ) async {
    var welcomed = false;
    final voices = await _openWithVoices(
      tester,
      onSignIn: (_) async => true,
      onWelcomed: () => welcomed = true,
      playIntro: true,
      welcomeLoads: false,
    );
    await tester.tap(_button);
    await tester.pump();
    await _settleSwitch(tester);
    expect(find.text(Welcome.text), findsOneWidget);
    expect(voices.welcome.calls, ['load']);
    expect(_face(tester).mood, TutorMood.welcome);
    expect(welcomed, isFalse);

    // 1.6 s of smiling, then the words leave (0.4 s) and he's handed over.
    await tester.pump(const Duration(milliseconds: 1200)); // 1.7 s
    expect(welcomed, isFalse);
    await tester.pump(const Duration(milliseconds: 500)); // 2.2 s
    expect(welcomed, isTrue);
    expect(_face(tester).mood, TutorMood.welcome);
  });

  testWidgets('with reduce motion he still says the welcome', (tester) async {
    final voices = await _openWithVoices(
      tester,
      onSignIn: (_) async => true,
      reduceMotion: true,
      playIntro: true,
    );
    await tester.tap(_button);
    await tester.pump();
    expect(voices.welcome.calls, ['load', 'play']);
    expect(find.text(Welcome.text), findsOneWidget);
  });

  testWidgets('backing out gets no welcome', (tester) async {
    var welcomed = false;
    final voices = await _openWithVoices(
      tester,
      onSignIn: (_) async => false,
      onWelcomed: () => welcomed = true,
      playIntro: true,
    );
    await tester.tap(_button);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(Welcome.text), findsNothing);
    expect(voices.welcome.calls, ['load']);
    expect(_introductionOpacity(tester), 1);
    expect(welcomed, isFalse);
    final button = tester.widget<SignInButton>(_button);
    expect(button.busy, isFalse);
    expect(button.onPressed, isNotNull);
  });

  testWidgets('given a Nico, the page shows him and hands him on in the '
      "welcome's mood, alive", (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    var welcomed = false;
    final voices = await _openWithVoices(
      tester,
      onSignIn: (_) async => true,
      onWelcomed: () => welcomed = true,
      presence: presence,
      playIntro: true,
    );
    final face = _face(tester);
    expect(face.key, presence.face);
    expect(face.look, same(presence.look));
    expect(face.lipSync, same(presence.lipSync));
    expect(voices.welcome.lipSync, same(presence.lipSync));
    expect(presence.handedOverMood, isNull);

    await tester.tap(_button);
    await tester.pump();
    final now = await _until(tester, 0, Welcome.end + 600);
    expect(presence.handedOverMood, isNull);
    await _until(tester, now, Welcome.end + 1100);
    expect(welcomed, isTrue);
    expect(presence.handedOverMood, TutorMood.welcome);

    // The page goes; its Nico lives on for the next one.
    await tester.pumpWidget(const SizedBox());
    expect(() => presence.look.addListener(() {}), returnsNormally);
    expect(() => presence.lipSync.addListener(() {}), returnsNormally);
  });

  testWidgets('a voice that stalls mid-word still hands his mouth over at '
      'rest', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    var welcomed = false;
    await _openWithVoices(
      tester,
      onSignIn: (_) async => true,
      onWelcomed: () => welcomed = true,
      presence: presence,
      playIntro: true,
      welcomeStalls: true,
    );
    await tester.tap(_button);
    await tester.pump();
    // Stuck on the open "e" of "Herzlich".
    presence.lipSync.set(viseme: TutorViseme.wide, level: 0.6);
    final now = await _until(tester, 0, Welcome.end + 1050);
    await _until(tester, now, Welcome.end + 1500);
    expect(welcomed, isTrue);
    expect(presence.lipSync.viseme, TutorViseme.rest);
    expect(presence.lipSync.level, 0);
  });

  testWidgets('a Nico handed back (after signing out) starts afresh', (
    tester,
  ) async {
    final presence = TutorPresence()
      ..look.autoGlances = true
      ..look.lookAt(const Offset(-0.8, 0.5), duration: const Duration(days: 1))
      ..lipSync.set(viseme: TutorViseme.open, level: 0.6)
      ..handedOverMood = TutorMood.happy;
    addTearDown(presence.dispose);
    await _open(
      tester,
      onSignIn: (_) async => false,
      presence: presence,
      playIntro: false,
    );
    expect(presence.look.autoGlances, isFalse);
    // Busy as he fades in, looking up and aside (not where he was left).
    expect(presence.look.target.dx, greaterThan(0.3));
    expect(presence.lipSync.viseme, TutorViseme.rest);
    expect(presence.handedOverMood, isNull);
    await tester.pump(const Duration(seconds: 8));
  });
}
