import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/theme/tutor_colors.dart';
import 'package:german_tutor_mobile/widgets/orb_waves.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

Widget _app(
  OrbState state, {
  VoidCallback? onTap,
  ValueListenable<double>? level,
  Stream<void>? ripples,
  double glow = 1,
  bool reduceMotion = false,
  ThemeData? theme,
  bool stepsBack = false,
  bool announces = true,
}) => MaterialApp(
  theme: theme ?? AppTheme.light,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Center(
        child: TutorOrb(
          state: state,
          onTap: onTap,
          level: level,
          ripples: ripples,
          glow: glow,
          stepsBack: stepsBack,
          announces: announces,
        ),
      ),
    ),
  ),
);

Finder get _waves => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is OrbWavesPainter,
);

OrbWavesPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_waves).painter! as OrbWavesPainter;

OrbLight _light(WidgetTester tester) => _painter(tester).light();

/// The orb's scale: its breath, pulse or voice, and the finger.
double _scale(WidgetTester tester) => tester
    .widget<Transform>(
      find.descendant(of: _waves, matching: find.byType(Transform)).first,
    )
    .transform
    .entry(0, 0);

Future<void> _pump(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 20) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Where in the loop [ms] is, 0–1.
double _at(int ms) => ms / AppMotion.orbInvite.inMilliseconds;

void main() {
  group('the inviting loop', () {
    test('breathes in, then out, then rests; it joins up with itself', () {
      expect(OrbInvite.breath(0), 0);
      expect(OrbInvite.breath(_at(450)), closeTo(0.5, 0.01));
      expect(OrbInvite.breath(_at(900)), closeTo(1, 0.001));
      expect(OrbInvite.breath(_at(1650)), closeTo(0.5, 0.01));
      for (final ms in [2400, 2600, 2800]) {
        expect(OrbInvite.breath(_at(ms)), 0);
      }
    });

    test('moves without a jump, all the way round', () {
      var breath = OrbInvite.breath(1);
      for (var ms = 0; ms <= 2800; ms += 10) {
        final next = OrbInvite.breath(_at(ms));
        expect((next - breath).abs(), lessThan(0.03), reason: '$ms ms');
        breath = next;
      }
    });

    test('sends a wave at the top of the breath and a fainter, shorter one '
        'after it', () {
      expect(OrbInvite.waves(_at(890)), isEmpty);
      expect(OrbInvite.waves(_at(1200)), hasLength(1));
      final [first, second] = OrbInvite.waves(_at(1600));
      expect(second.strength, lessThan(first.strength));
      expect(second.reach, lessThan(first.reach));
    });

    test('its waves go outwards only, no further than they have room for, '
        'and are gone by the end: nothing is on its way when it starts', () {
      expect(OrbInvite.waves(0), isEmpty);
      expect(OrbInvite.waves(1), isEmpty);
      var reach = 0.0;
      for (var ms = 910; ms < 2800; ms += 10) {
        final waves = OrbInvite.waves(_at(ms));
        expect(waves.first.reach, greaterThan(reach), reason: '$ms ms');
        reach = waves.first.reach;
        for (final w in waves) {
          expect(w.reach, lessThanOrEqualTo(OrbSize.waveReach));
          expect(w.strength, inInclusiveRange(0, 1));
        }
      }
      expect(reach, closeTo(OrbSize.waveReach, 0.5));
      for (final w in OrbInvite.waves(_at(2790))) {
        expect(w.strength, lessThan(0.01));
      }
    });

    test('an answer is a single, brighter wave', () {
      expect(OrbInvite.answer(0), isNull);
      expect(OrbInvite.answer(1), isNull);
      final strongest = [
        for (var p = 0.01; p < 1; p += 0.01) OrbInvite.answer(p)!.strength,
      ].reduce((a, b) => a > b ? a : b);
      expect(strongest, inInclusiveRange(1.1, OrbInvite.answerStrength));
    });

    test('a wave has no edge: nothing at its rim or near its centre', () {
      for (final x in [0.0, 0.5, 1.0, 1.2]) {
        expect(OrbLight.band(x), 0);
      }
      expect(OrbLight.band(0.86), closeTo(1, 1e-9));
      expect(OrbLight.band(0.99), lessThan(0.02));
      expect(OrbLight.glow(1), 0);
    });
  });

  group('inviting', () {
    testWidgets('it is the listening orb to look at: green, with the filled '
        'mic', (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final scheme = theme.colorScheme;
        final tutor = theme.extension<TutorColors>()!;
        expect(
          TutorOrb.colorsFor(OrbState.inviting, scheme, tutor),
          TutorOrb.colorsFor(OrbState.listening, scheme, tutor),
        );
      }
      await tester.pumpWidget(_app(OrbState.inviting));
      expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    });

    testWidgets('breathes and sends waves, again and again, from the '
        'beginning of the loop', (tester) async {
      await tester.pumpWidget(_app(OrbState.inviting));
      expect(_scale(tester), 1);
      expect(_light(tester).waves, isEmpty);
      expect(_light(tester).haloStrength, greaterThan(0));
      for (var loop = 0; loop < 3; loop++) {
        await tester.pump(const Duration(milliseconds: 900));
        expect(_scale(tester), closeTo(OrbSize.inviteScale, 0.002));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_light(tester).waves, hasLength(2));
        await tester.pump(const Duration(milliseconds: 1300));
        expect(_scale(tester), 1);
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('its light is painted past its box, takes no taps, and '
        'leaves the orb itself clear', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(OrbState.inviting, onTap: () => taps++));
      await tester.pump(const Duration(milliseconds: 1500));
      final box = tester.getRect(find.byType(TutorOrb));
      expect(box.size, const Size.square(OrbSize.diameter));
      await tester.tapAt(box.center + const Offset(0, OrbSize.diameter * 0.7));
      expect(taps, 0);
      await tester.tapAt(box.center);
      expect(taps, 1);
      // Rings, with the orb's own place left out.
      final edge = _scale(tester) * OrbSize.diameter / 2;
      final rings = <double>[];
      var radius = 1.0;
      expect(
        tester.renderObject(_waves),
        paints..everything((method, arguments) {
          if (method == #scale) radius = arguments[0] as double;
          if (method == #drawDRRect) {
            final outer = arguments[0] as RRect, inner = arguments[1] as RRect;
            expect(outer.width, 2); // a unit circle, scaled
            rings.add(inner.width / 2 * radius);
          }
          return true;
        }),
      );
      expect(rings, hasLength(greaterThanOrEqualTo(3))); // halo, two waves
      expect(rings, everyElement(closeTo(edge - 0.5, 1e-3)));
    });

    testWidgets('screen readers hear what the tap does, and that it is a '
        'button', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(OrbState.inviting, onTap: () {}));
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Tap to start talking with Nico'),
        ),
        isSemantics(isButton: true, isLiveRegion: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('leaving it eases: the waves and the breath fade away, and '
        'nothing is left running', (tester) async {
      await tester.pumpWidget(_app(OrbState.inviting));
      await tester.pump(const Duration(milliseconds: 1400));
      var scale = _scale(tester);
      var strength = _light(tester).haloStrength;
      final waves = _light(tester).waves.first.strength;
      expect(scale, greaterThan(1.04));

      await tester.pumpWidget(_app(OrbState.thinking));
      expect(_scale(tester), closeTo(scale, 0.005)); // no snap
      expect(_light(tester).waves.first.strength, closeTo(waves, 0.05));
      for (var t = 0; t < 300; t += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        expect((_scale(tester) - scale).abs(), lessThan(0.015));
        expect((_light(tester).haloStrength - strength).abs(), lessThan(0.25));
        scale = _scale(tester);
        strength = _light(tester).haloStrength;
      }
      await tester.pumpAndSettle(); // would time out if the loop kept going
      expect(_scale(tester), 1);
      expect(_light(tester).haloStrength, 0);
      expect(_light(tester).waves, isEmpty);

      // Inviting again starts with nothing on its way.
      await tester.pumpWidget(_app(OrbState.inviting));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_light(tester).waves, isEmpty);
      expect(_light(tester).haloStrength, greaterThan(0.3));
    });

    testWidgets('with reduce motion it is still, with a steady halo', (
      tester,
    ) async {
      final ripples = StreamController<void>.broadcast();
      addTearDown(ripples.close);
      await tester.pumpWidget(
        _app(OrbState.inviting, ripples: ripples.stream, reduceMotion: true),
      );
      ripples.add(null);
      await tester.pump(const Duration(milliseconds: 1400));
      expect(tester.hasRunningAnimations, isFalse);
      expect(_scale(tester), 1);
      expect(_light(tester).waves, isEmpty);
      expect(_light(tester).haloStrength, greaterThan(0.3));
    });

    testWidgets('reduce motion switched on stills it at once; off, it goes '
        'on inviting', (tester) async {
      await tester.pumpWidget(_app(OrbState.inviting));
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpWidget(_app(OrbState.inviting, reduceMotion: true));
      await tester.pump();
      expect(_scale(tester), 1);
      expect(_light(tester).waves, isEmpty);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(_app(OrbState.inviting));
      await tester.pump(const Duration(milliseconds: 900));
      expect(_scale(tester), greaterThan(1.05));
    });
  });

  group('a tap', () {
    /// The haptics the orb asks the device for.
    List<Object?> haptics(WidgetTester tester) {
      final calls = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return calls;
    }

    testWidgets('on the inviting orb answers: it dips, a light haptic, one '
        'brighter wave that goes on as the orb changes', (tester) async {
      final felt = haptics(tester);
      await tester.pumpWidget(_app(OrbState.inviting, onTap: () {}));
      await tester.pump(const Duration(milliseconds: 100));
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(TutorOrb)),
      );
      await _pump(tester, 160);
      expect(_scale(tester), lessThan(OrbSize.pressedScale + 0.02));
      expect(felt, isEmpty);
      await finger.up();
      await tester.pump();
      expect(felt, ['HapticFeedbackType.lightImpact']);

      await tester.pumpWidget(_app(OrbState.thinking, onTap: () {}));
      await tester.pump(const Duration(milliseconds: 240));
      expect(_light(tester).waves, hasLength(1));
      expect(_light(tester).waves.single.strength, greaterThan(1));
      await _pump(tester, 400);
      expect(_light(tester).waves, hasLength(1));
      await tester.pumpAndSettle();
      expect(_light(tester).waves, isEmpty);
      expect(_scale(tester), 1); // back up from under the finger
    });

    testWidgets('in any other state dips the orb and nothing more', (
      tester,
    ) async {
      final felt = haptics(tester);
      for (final state in OrbState.values) {
        if (state == OrbState.inviting) continue;
        var taps = 0;
        await tester.pumpWidget(_app(state, onTap: () => taps++));
        await tester.tap(find.byType(TutorOrb));
        await tester.pump(const Duration(milliseconds: 100));
        expect(taps, 1);
        expect(_light(tester).waves, isEmpty, reason: '$state');
      }
      expect(felt, isEmpty);
    });

    testWidgets('that slides off lets the orb back up, untapped', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(_app(OrbState.inviting, onTap: () => taps++));
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(TutorOrb)),
      );
      await _pump(tester, 160);
      expect(_scale(tester), lessThan(OrbSize.pressedScale + 0.02));
      await finger.moveBy(const Offset(200, 0));
      await finger.up();
      await _pump(tester, 200);
      expect(_scale(tester), greaterThan(1));
      expect(taps, 0);
    });
  });

  testWidgets('each ripple sends one brighter wave, also from a new stream', (
    tester,
  ) async {
    final first = StreamController<void>.broadcast();
    final second = StreamController<void>.broadcast();
    addTearDown(first.close);
    addTearDown(second.close);
    await tester.pumpWidget(_app(OrbState.inviting, ripples: first.stream));
    first.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(_light(tester).waves.single.strength, greaterThan(1));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(
      _light(tester).waves.map((w) => w.strength),
      everyElement(lessThan(1)),
    );

    await tester.pumpWidget(_app(OrbState.inviting, ripples: second.stream));
    expect(first.hasListener, isFalse);
    await tester.pump(const Duration(milliseconds: 1500));
    second.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(_light(tester).waves.single.strength, greaterThan(1));

    await tester.pumpWidget(const SizedBox());
    expect(second.hasListener, isFalse);
  });

  testWidgets('beside words its light turns down, easing, and its breath '
      'stays', (tester) async {
    await tester.pumpWidget(_app(OrbState.inviting));
    await tester.pump(const Duration(milliseconds: 1400));
    final full = _light(tester);
    await tester.pumpWidget(_app(OrbState.inviting, glow: 0.25));
    expect(_light(tester).haloStrength, closeTo(full.haloStrength, 0.01));
    await tester.pump(const Duration(milliseconds: 150));
    final between = _light(tester).haloStrength;
    await tester.pump(const Duration(milliseconds: 150));
    expect(_light(tester).haloStrength, lessThan(between));

    await tester.pump(const Duration(milliseconds: 2500)); // same place in it
    expect(
      _light(tester).haloStrength,
      closeTo(full.haloStrength * 0.25, 1e-6),
    );
    expect(
      _light(tester).waves.first.strength,
      closeTo(full.waves.first.strength * 0.25, 1e-6),
    );
    expect(_scale(tester), greaterThan(1.04));
  });

  group('listening', () {
    testWidgets('with the learner\'s voice: still while they are quiet, '
        'swelling as they speak, and never on its own', (tester) async {
      final level = ValueNotifier(0.0);
      addTearDown(level.dispose);
      await tester.pumpWidget(_app(OrbState.listening, level: level));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      expect(_scale(tester), 1);
      final quiet = _light(tester);
      expect(quiet.waves, isEmpty);
      expect(quiet.haloStrength, greaterThan(0));

      level.value = 0.5;
      await tester.pump();
      final half = _light(tester);
      expect(_scale(tester), greaterThan(1));
      expect(half.haloReach, greaterThan(quiet.haloReach));
      expect(half.haloStrength, greaterThan(quiet.haloStrength));

      level.value = 7; // never past full
      await tester.pump();
      expect(_scale(tester), closeTo(OrbSize.pulseScale, 1e-9));
      expect(_light(tester).haloReach, lessThan(OrbSize.waveReach));
      expect(_light(tester).haloStrength, 1);

      level.value = 0;
      await tester.pump();
      expect(_scale(tester), 1);
    });

    testWidgets('the voice moves it only while it listens (or records a '
        'take)', (tester) async {
      final level = ValueNotifier(1.0);
      addTearDown(level.dispose);
      for (final state in OrbState.values) {
        if (state == OrbState.listening ||
            state == OrbState.inviting ||
            state == OrbState.recording) {
          continue;
        }
        await tester.pumpWidget(_app(state, level: level));
        await tester.pumpAndSettle();
        expect(_scale(tester), 1, reason: '$state');
        expect(_light(tester).haloStrength, 0, reason: '$state');
      }
    });

    testWidgets('with no level it pulses gently, with no light', (
      tester,
    ) async {
      await tester.pumpWidget(_app(OrbState.listening));
      await tester.pump(AppMotion.orbPulse ~/ 2);
      expect(_scale(tester), closeTo(OrbSize.pulseScale, 0.005));
      expect(_light(tester).haloStrength, 0);
    });

    testWidgets('with reduce motion the voice does not move it', (
      tester,
    ) async {
      final level = ValueNotifier(1.0);
      addTearDown(level.dispose);
      await tester.pumpWidget(
        _app(OrbState.listening, level: level, reduceMotion: true),
      );
      expect(_scale(tester), 1);
      expect(_light(tester).haloReach, OrbSize.haloReach);
    });
  });

  // Probe's takes (2026-12-18): an orb that plainly records.
  group('recording', () {
    testWidgets('its own fill and a stop sign, in both themes; inviting and '
        'listening as they were', (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final scheme = theme.colorScheme;
        final tutor = theme.extension<TutorColors>()!;
        final recording = TutorOrb.colorsFor(OrbState.recording, scheme, tutor);
        final listening = TutorOrb.colorsFor(OrbState.listening, scheme, tutor);
        expect(recording.fill, isNot(listening.fill));
        expect(recording.fill, tutor.orbRecording);
        expect(recording.icon, tutor.onOrbRecording);
        // Neither the correction's amber nor the sage.
        expect(recording.fill, isNot(tutor.correction));
        expect(recording.fill, isNot(tutor.success));
        // Inviting and listening: unchanged, the sage with the mic.
        expect(listening, (fill: tutor.orbListening, icon: tutor.onSuccess));
        expect(TutorOrb.colorsFor(OrbState.inviting, scheme, tutor), listening);
      }
      expect(OrbState.recording.icon, Icons.stop_rounded);
      expect(OrbState.recording.icon, isNot(OrbState.listening.icon));
      expect(OrbState.listening.icon, Icons.mic_rounded);
      await tester.pumpWidget(_app(OrbState.recording));
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
      expect(find.byIcon(Icons.mic_rounded), findsNothing);
    });

    testWidgets('it moves with the voice exactly as listening does, its light '
        'in its own colour', (tester) async {
      final level = ValueNotifier(0.0);
      addTearDown(level.dispose);
      final seen = <OrbState, List<(double, double)>>{};
      for (final state in [OrbState.listening, OrbState.recording]) {
        level.value = 0;
        await tester.pumpWidget(_app(state, level: level));
        await tester.pump(const Duration(seconds: 1));
        final out = seen[state] = [];
        for (final v in [0.0, 0.5, 1.0, 0.0]) {
          level.value = v;
          await tester.pump();
          out.add((_scale(tester), _light(tester).haloStrength));
        }
        expect(
          _painter(tester).color,
          state == OrbState.recording
              ? AppTheme.light.extension<TutorColors>()!.orbRecording
              : AppTheme.light.extension<TutorColors>()!.orbListening,
        );
        await tester.pumpWidget(const SizedBox());
      }
      expect(seen[OrbState.recording], seen[OrbState.listening]);
      expect(seen[OrbState.recording]![2].$1, greaterThan(1));
    });

    testWidgets('with reduce motion: its colour at once, and still', (
      tester,
    ) async {
      final level = ValueNotifier(1.0);
      addTearDown(level.dispose);
      await tester.pumpWidget(_app(OrbState.inviting, reduceMotion: true));
      await tester.pumpWidget(
        _app(OrbState.recording, level: level, reduceMotion: true),
      );
      await tester.pump();
      expect(_scale(tester), 1);
      final fill =
          tester
                  .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                  .decoration!
              as ShapeDecoration;
      expect(fill.color, AppTheme.light.extension<TutorColors>()!.orbRecording);
      expect(
        tester
            .widget<AnimatedContainer>(find.byType(AnimatedContainer))
            .duration,
        Duration.zero,
      );
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a screen reader hears what it is given, in its language', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Center(
            child: TutorOrb(
              state: OrbState.recording,
              attributedLabel: AttributedString(
                'Aufnahme läuft. Tippen zum Beenden',
                attributes: [
                  LocaleStringAttribute(
                    range: const TextRange(start: 0, end: 34),
                    locale: const Locale('de'),
                  ),
                ],
              ),
              onTap: () {},
            ),
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(TutorOrb));
      expect(node.label, 'Aufnahme läuft. Tippen zum Beenden');
      expect(node.getSemanticsData().attributedLabel.attributes, isNotEmpty);
      handle.dispose();
    });
  });

  // In a call (2026-12-25) the orb alone says whose turn it is.
  group('in a call', () {
    testWidgets('it steps back while the tutor speaks or thinks, evenly, and '
        'comes forward for the learner', (tester) async {
      final level = ValueNotifier(0.0);
      addTearDown(level.dispose);
      Future<List<double>> to(OrbState state) async {
        await tester.pumpWidget(_app(state, level: level, stepsBack: true));
        final seen = <double>[];
        for (var t = 0; t < 460; t += 20) {
          await tester.pump(const Duration(milliseconds: 20));
          seen.add(_scale(tester));
        }
        return seen;
      }

      await to(OrbState.listening);
      expect(_scale(tester), 1);
      final back = await to(OrbState.speaking);
      expect(back.last, closeTo(OrbSize.backScale, 1e-9));
      for (var i = 1; i < back.length; i++) {
        expect(back[i], lessThanOrEqualTo(back[i - 1]));
        expect(back[i - 1] - back[i], lessThan(0.04));
      }
      final thinking = await to(OrbState.thinking);
      expect(thinking.toSet(), {back.last});
      final forward = await to(OrbState.listening);
      expect(forward.last, 1);
      // Nobody is heard with the microphone off, whoever has the turn.
      expect((await to(OrbState.muted)).last, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the turn may change faster than its sign fades', (
      tester,
    ) async {
      final level = ValueNotifier(0.0);
      addTearDown(level.dispose);
      for (var i = 0; i < 6; i++) {
        await tester.pumpWidget(
          _app(i.isEven ? OrbState.listening : OrbState.speaking, level: level),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.byType(Icon), findsOneWidget);
      expect(find.byIcon(OrbState.speaking.icon), findsOneWidget);
    });

    testWidgets('with reduce motion it is there at once', (tester) async {
      await tester.pumpWidget(
        _app(OrbState.listening, stepsBack: true, reduceMotion: true),
      );
      await tester.pumpWidget(
        _app(OrbState.speaking, stepsBack: true, reduceMotion: true),
      );
      await tester.pump();
      expect(_scale(tester), OrbSize.backScale);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('on every other page it keeps its size', (tester) async {
      for (final state in [OrbState.speaking, OrbState.thinking]) {
        await tester.pumpWidget(_app(state));
        await tester.pumpAndSettle();
        expect(_scale(tester), 1);
      }
    });

    testWidgets('with the microphone off it is grey, crossed out and still, '
        'and takes a tap', (tester) async {
      final level = ValueNotifier(1.0);
      addTearDown(level.dispose);
      var taps = 0;
      await tester.pumpWidget(
        _app(OrbState.muted, level: level, onTap: () => taps++),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget);
      expect(_scale(tester), 1);
      expect(_light(tester).haloStrength, 0);
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final tutor = theme.extension<TutorColors>()!;
        final muted = TutorOrb.colorsFor(
          OrbState.muted,
          theme.colorScheme,
          tutor,
        );
        for (final state in OrbState.values) {
          if (state == OrbState.muted) continue;
          expect(
            muted.fill,
            isNot(TutorOrb.colorsFor(state, theme.colorScheme, tutor).fill),
          );
        }
      }
      await tester.tap(find.byType(TutorOrb));
      expect(taps, 1);
    });

    testWidgets('a screen reader doesn\'t talk into the conversation', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final announces in [true, false]) {
        await tester.pumpWidget(
          _app(OrbState.speaking, announces: announces, onTap: () {}),
        );
        final node = tester.getSemantics(find.byType(TutorOrb));
        expect(node.flagsCollection.isLiveRegion, announces);
      }
      handle.dispose();
    });
  });

  testWidgets('the light is the orb\'s own green, in both themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(_app(OrbState.inviting, theme: theme));
      await tester.pump(const Duration(seconds: 1)); // the theme change
      expect(
        _painter(tester).color,
        theme.extension<TutorColors>()!.orbListening,
      );
    }
  });
}
