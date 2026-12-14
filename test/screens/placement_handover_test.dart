import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/placement/placement_record.dart';
import 'package:german_tutor_mobile/screens/mic_screen.dart';
import 'package:german_tutor_mobile/screens/onboarding_screen.dart';
import 'package:german_tutor_mobile/screens/placement_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/page_switch.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// Until the bridge's answers are all in and take taps, after the hand-over
/// (3100 on the first takes): its breath and lead-in (1200 ms), then 100 ms
/// before "Darf" they start, taking 410 ms, and a little more.
final _bridgeAnswersIn = OnboardingLine.bridge.chipsAt! + 1630;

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

class _Access implements MicAccess {
  @override
  bool deniedThisRun = false;

  @override
  Future<MicPermission> status() async => MicPermission.undetermined;

  @override
  Future<bool> request() async => true;

  @override
  Future<bool> openSettings() async => true;
}

class _Listener implements MicListener {
  @override
  Future<Stream<MicChunk>> open() async => const Stream.empty();

  @override
  Future<void> close() async {}
}

/// The auth gate's pages after sign-in, wired as `AuthGate` wires them:
/// onboarding, the placement check, the mic page; one Nico through a
/// [PageSwitch].
class _Gate extends StatefulWidget {
  const _Gate({required this.presence});

  final TutorPresence presence;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  String _page = 'onboarding';
  CefrLevel _level = CefrLevel.a1;
  bool _handOver = false;
  final records = <PlacementRecord>[];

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
    child: switch (_page) {
      'onboarding' => OnboardingScreen(
        key: const ValueKey('onboarding'),
        presence: widget.presence,
        voice: _voice,
        onDone: (profile) => _handOn(() {
          _level = profile.cefrLevel;
          _page = 'placement';
        }),
      ),
      'placement' => PlacementScreen(
        key: const ValueKey('placement'),
        presence: widget.presence,
        level: _level,
        voice: _voice,
        random: math.Random(5),
        onDone: (record) => _handOn(() {
          records.add(record);
          _page = 'mic';
        }),
      ),
      _ => MicScreen(
        key: const ValueKey('mic'),
        presence: widget.presence,
        visit: MicVisit.afterOnboarding,
        access: _Access(),
        listener: _Listener.new,
        voice: _voice,
        onDone: (_) {},
      ),
    },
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

Future<_GateState> _open(WidgetTester tester, TutorPresence presence) async {
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: _Gate(presence: presence),
    ),
  );
  return tester.state<_GateState>(find.byType(_Gate));
}

/// Onboarding's short path, to [level]; then the placement page.
Future<void> _onboard(
  WidgetTester tester,
  State face,
  Rect place,
  String level,
) async {
  await _frames(tester, _bridgeAnswersIn, face: face, place: place);
  await tester.tap(
    find.byWidgetPredicate(
      (w) => w is AnswerChip && w.label == 'Nur kurz mein Niveau',
    ),
  );
  await _frames(tester, 1800, face: face, place: place);
  await tester.tap(
    find.byWidgetPredicate((w) => w is AnswerChip && w.label == level),
  );
  await _frames(
    tester,
    12000,
    face: face,
    place: place,
    until: () => find.byType(PlacementScreen).evaluate().isNotEmpty,
  );
  // In the same frame, as he was: no fade.
  expect(find.byType(OnboardingScreen), findsNothing);
  expect(find.byType(PlacementScreen), findsOneWidget);
  expect(_pageOpacity(tester), 1);
}

Finder _chip(String text) => find
    .byWidgetPredicate((w) => w is AnswerChip && w.text == text)
    .hitTestable();

void main() {
  testWidgets('onboarding → the placement check → the mic page: one Nico, '
      'never moving, on every frame (the check declined)', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final gate = await _open(tester, presence);
    final face = tester.state(_nico);
    final place = tester.getRect(_nico);
    await _onboard(tester, face, place, 'A1 · Grundlagen');
    await _frames(
      tester,
      8000,
      face: face,
      place: place,
      until: () => _chip('Lieber nicht').evaluate().isNotEmpty,
    );
    tester.widget<AnswerChip>(_chip('Lieber nicht')).onPressed!();
    await _frames(
      tester,
      8000,
      face: face,
      place: place,
      until: () => find.byType(MicScreen).evaluate().isNotEmpty,
    );
    expect(find.byType(PlacementScreen), findsNothing);
    expect(find.byType(MicScreen), findsOneWidget);
    expect(_pageOpacity(tester), 1);
    expect(gate.records.single.status, PlacementStatus.declined);
    expect(gate.records.single.self, CefrLevel.a1);
    await _frames(tester, 1500, face: face, place: place);
  });

  testWidgets('a card played, then "Beenden": the same, with the card it '
      'found', (tester) async {
    final presence = TutorPresence();
    addTearDown(presence.dispose);
    final gate = await _open(tester, presence);
    final face = tester.state(_nico);
    final place = tester.getRect(_nico);
    await _onboard(tester, face, place, 'A2 · Einfache Sätze');
    await _frames(
      tester,
      8000,
      face: face,
      place: place,
      until: () => _chip('Klar, gerne!').evaluate().isNotEmpty,
    );
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    final tappable = find.byWidgetPredicate(
      (w) => w is PlacementCard && w.onTap != null && w.option == null,
    );
    await _frames(
      tester,
      30000,
      face: face,
      place: place,
      until: () => tappable.evaluate().isNotEmpty,
    );
    tester.widget<PlacementCard>(tappable).onTap!();
    await _frames(tester, 900, face: face, place: place);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await _frames(
      tester,
      10000,
      face: face,
      place: place,
      until: () => find.byType(MicScreen).evaluate().isNotEmpty,
    );
    expect(find.byType(MicScreen), findsOneWidget);
    expect(_pageOpacity(tester), 1);
    expect(gate.records.single.status, PlacementStatus.stopped);
    expect(gate.records.single.answers, hasLength(1));
    await _frames(tester, 1500, face: face, place: place);
  });
}
