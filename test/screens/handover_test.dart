import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/page_switch.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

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

/// Stands in for the auth gate: the sign-in page until its welcome is over,
/// then the tutor page, both showing one Nico ([presence]), through a
/// [PageSwitch] that hands over after the welcome and fades otherwise.
class _Gate extends StatefulWidget {
  const _Gate({required this.presence, this.signedIn = false});

  final TutorPresence presence;
  final bool signedIn;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  late bool _signedIn = widget.signedIn;
  bool _handOver = false;

  void signOut() => setState(() {
    _signedIn = false;
    _handOver = false;
  });

  @override
  Widget build(BuildContext context) => PageSwitch(
    handOver: _handOver,
    child: _signedIn
        ? LiveTutorScreen(
            key: const ValueKey('tutor'),
            presence: widget.presence,
          )
        : SignInScreen(
            key: const ValueKey('sign-in'),
            presence: widget.presence,
            onSignIn: (_) async => true,
            onWelcomed: () => setState(() {
              _signedIn = true;
              _handOver = true;
            }),
            clock: () => DateTime(2026, 11, 29, 14),
            tiltEvents: const Stream.empty(),
            voice: _voice,
          ),
  );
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
    expect(_face(tester).mood, TutorMood.welcome);

    // Gone: the tutor page takes over in the same frame. One Nico, the very
    // same face (not a new one that would start from rest), in the same
    // place and the same mood; the page itself doesn't fade.
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(_nico, findsOneWidget);
    expect(tester.state(_nico), same(face));
    expect(tester.getRect(_nico), place);
    expect(_face(tester).mood, TutorMood.welcome);
    expect(_face(tester).look, same(presence.look));
    expect(_pageOpacity(tester), 1);
    expect(presence.handedOverMood, isNull);

    // Only the tutor's controls come in: the orb, then its hint and the
    // toolbar.
    final orb = find.byType(TutorOrb);
    final hint = find.text('Tap the mic to start talking with Nico');
    final toolbar = find.byTooltip('Expression tour');
    expect(_opacity(tester, orb), 0);
    expect(_opacity(tester, hint), 0);
    expect(_opacity(tester, toolbar), 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_opacity(tester, orb), greaterThan(_opacity(tester, hint)));
    expect(_opacity(tester, hint), greaterThan(_opacity(tester, toolbar)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester, orb), 1);
    expect(_opacity(tester, hint), 1);
    expect(_opacity(tester, toolbar), 1);
    expect(tester.getRect(_nico), place);

    // He smiles on, eyes on the learner, past the controls' entrance...
    expect(_face(tester).mood, TutorMood.welcome);
    expect(presence.look.autoGlances, isFalse);
    // ...then the smile relaxes on its own, and idle life begins.
    await tester.pump(const Duration(milliseconds: 400));
    expect(_face(tester).mood, TutorMood.neutral);
    expect(presence.look.autoGlances, isTrue);
    expect(tester.state(_nico), same(face));
  });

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
    expect(_opacity(tester, find.byTooltip('Expression tour')), 1);
  });

  testWidgets('with reduce motion the tutor page is in place at once', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _show(tester, const LiveTutorScreen());
    expect(_opacity(tester, find.byType(TutorOrb)), 1);
    expect(_opacity(tester, find.byTooltip('Expression tour')), 1);
  });

  for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
    for (final textScale in const [1.0, 1.3, 2.0]) {
      testWidgets('Nico stands in the same place on both pages '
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
}
