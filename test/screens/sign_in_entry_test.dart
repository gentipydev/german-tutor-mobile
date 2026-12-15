import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/sign_in_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/greeting_words.dart';
import 'package:german_tutor_mobile/widgets/rise.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// A silent recording that notes what it plays, and runs its cues on the
/// clock.
class _Voice extends VoiceClip {
  _Voice(this.played, super.asset, super.lipSync, {super.track});

  final List<String> played;
  final _timers = <Timer>[];

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    played.add(asset);
    for (final cue in cues) {
      _timers.add(Timer(cue.at, cue.run));
    }
  }

  @override
  Future<void> fadeOut() => stop();

  @override
  Future<void> stop() async {
    played.add('stop $asset');
    for (final t in _timers) {
      t.cancel();
    }
  }

  @override
  Future<void> dispose() async {
    for (final t in _timers) {
      t.cancel();
    }
  }
}

Future<(List<String>, TutorPresence)> _open(
  WidgetTester tester,
  SignInEntry entry, {
  VoidCallback? onBack,
  VoidCallback? onWelcomed,
}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final played = <String>[];
  final presence = TutorPresence(tutor: Tutors.emma);
  addTearDown(presence.dispose);
  // (First the page goes, then her presence.)
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: SignInScreen(
        entry: entry,
        presence: presence,
        onBack: onBack,
        onWelcomed: onWelcomed,
        onSignIn: (SignInProvider _) async => false,
        clock: () => DateTime(2026, 12, 14, 14),
        tiltEvents: const Stream.empty(),
        voice: (String asset, TutorLipSync lipSync, {VisemeTrack? track}) =>
            _Voice(played, asset, lipSync, track: track),
      ),
    ),
  );
  return (played, presence);
}

void main() {
  final emma = Tutors.emma;

  testWidgets('from the carousel: her greeting and name are there at once, '
      'and she goes straight on with the invitation by itself; the buttons '
      'come as she names them', (tester) async {
    final (played, _) = await _open(tester, SignInEntry.greeted);
    await tester.pump();
    expect(find.text('Hallo!'), findsOneWidget);
    expect(find.text('Emma.'), findsOneWidget);
    expect(tester.getRect(find.byType(GreetingWord)).height, greaterThan(40));
    final face = tester.widget<TutorCharacter>(find.byType(TutorCharacter));
    expect(face.figure, emma.figure);
    await tester.pump(const Duration(milliseconds: 300));
    expect(played, [emma.lines.invitation.clip]);
    Finder button(int i) => find.byWidgetPredicate(
      (w) => w is SignInButton && w.provider == SignInProvider.values[i],
    );
    double ink(int i) => tester
        .widget<Rise>(
          find.ancestor(of: button(i), matching: find.byType(Rise)).first,
        )
        .progress
        .value;
    expect(ink(0), 0);
    for (var t = 0; t < emma.lines.invitation.google + 400; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ink(0), greaterThan(0.5), reason: '"Google": its button');
    for (var t = 0; t < 4000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ink(1), 1, reason: '"Facebook": the row');
  });

  testWidgets('back to the carousel: the buttons go, her voice too, and she '
      'is handed back', (tester) async {
    var back = 0;
    final (played, presence) = await _open(
      tester,
      SignInEntry.greeted,
      onBack: () => back++,
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(back, 1);
    expect(played.last, 'stop ${emma.lines.invitation.clip}');
    expect(presence.handedOverMood, isNotNull);
  });

  testWidgets('switching to her, signed in already: she says the welcome and '
      'hands on', (tester) async {
    var welcomed = 0;
    final (played, _) = await _open(
      tester,
      SignInEntry.welcoming,
      onWelcomed: () => welcomed++,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(played, [emma.lines.welcome.clip]);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Herzlich willkommen!'), findsOneWidget);
    for (var t = 0; t < 3000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(welcomed, 1);
  });
}
