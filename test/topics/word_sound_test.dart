// Words you can hear (3.11, point 3; the course, phase 2, 2026-12-17): on
// the word plate a speaker in the top-right corner, opposite "×", plays the
// word with its article, as does a tap on the word; its drawing pulses
// faintly while it plays; a second tap stops it. A word without a recording
// can't be heard, whatever voice the phone has (since 2026-12-28).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import '../course/fake_sound.dart';
import 'fake_topics.dart';
import 'topic_harness.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    String word, {
    String? tutor,
    bool reduceMotion = false,
  }) async {
    final words = detailOf('baecker').steps.first as WordsStep;
    await show(
      tester,
      page(
        WordsStepView(
          step: words,
          help: false,
          cues: StepCues.alone(),
          topic: 'baecker',
          tutor: tutor,
        ),
      ),
      reduceMotion: reduceMotion,
    );
    await frames(tester, 1000);
    await tester.tap(find.text(word));
    await tester.pump();
    await frames(tester, 900);
  }

  final speaker = find.byKey(const ValueKey('plate-hear'));

  double pulse(WidgetTester tester) => tester
      .widget<FadeTransition>(find.byKey(const ValueKey('plate-pulse')))
      .opacity
      .value;

  testWidgets('the speaker sits top right, opposite "×"; a tap plays the '
      'word with its article, in Emma\'s voice for every learner', (
    tester,
  ) async {
    final sound = useSound();
    await open(tester, 'Brezel', tutor: 'nico');
    expect(speaker, findsOneWidget);
    final plate = tester.getRect(find.byType(FocusPlate));
    final close = tester.getRect(find.byIcon(Icons.close_rounded));
    final hear = tester.getRect(speaker);
    expect(hear.center.dx, greaterThan(plate.center.dx));
    expect(close.center.dx, lessThan(plate.center.dx));
    expect(hear.center.dy, moreOrLessEquals(close.center.dy, epsilon: 1));
    expect(find.bySemanticsLabel('Anhören'), findsOneWidget);
    await tester.tap(speaker);
    await tester.pump();
    final played = sound.played.single as UnitClip;
    expect(played.key, 'baecker/w_brezel');
    expect(played.tutor, 'emma');
    await frames(tester, 1000);
    expect(sound.playing.value, isNull);
  });

  testWidgets('a tap on the word itself plays it too', (tester) async {
    final sound = useSound();
    await open(tester, 'Brezel');
    await tester.tap(
      find.descendant(
        of: find.byType(FocusPlate),
        matching: find.text('Brezel'),
      ),
    );
    await tester.pump();
    expect((sound.played.single as UnitClip).key, 'baecker/w_brezel');
  });

  testWidgets('while it plays the drawing pulses faintly; a second tap stops '
      'it', (tester) async {
    final sound = useSound(clips: FakeUnitClips(), sound: FakeUnitSound());
    await open(tester, 'Brezel');
    await frames(tester, 2000); // drawn
    expect(pulse(tester), 1);
    await tester.tap(speaker);
    await tester.pump();
    await frames(tester, 300);
    expect(pulse(tester), lessThan(1));
    expect(pulse(tester), greaterThanOrEqualTo(0.62));
    await tester.tap(speaker);
    await tester.pump();
    expect(sound.playing.value, isNull);
    expect(sound.stops, 1);
    await frames(tester, 400);
    expect(pulse(tester), 1);
    // Played once; the second tap only stopped it.
    expect(sound.played, hasLength(1));
  });

  testWidgets('with reduce motion nothing pulses', (tester) async {
    useSound();
    await open(tester, 'Brezel', reduceMotion: true);
    await tester.tap(speaker);
    await tester.pump();
    await frames(tester, 300);
    expect(pulse(tester), 1);
  });

  testWidgets('stepping to another word while one plays stops it; the next '
      'one plays its own', (tester) async {
    final sound = useSound();
    await open(tester, 'Brezel');
    await tester.tap(speaker);
    await tester.pump();
    expect(sound.playing.value, isNotNull);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();
    expect(sound.playing.value, isNull);
    await frames(tester, 900);
    await tester.tap(speaker);
    await tester.pump();
    expect((sound.played.last as UnitClip).key, isNot('baecker/w_brezel'));
    // Closing stops it too.
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(sound.playing.value, isNull);
  });

  testWidgets('a word without a recording: no speaker, and a tap on it says '
      'nothing, on a phone with a German voice too', (tester) async {
    final sound = useSound(
      clips: FakeUnitClips(without: {'baecker/w_brezel'}),
      sound: FakeUnitSound(canSay: true),
    );
    final haptics = recordHaptics(tester);
    await open(tester, 'Brezel');
    expect(speaker, findsNothing);
    expect(find.bySemanticsLabel('Anhören'), findsNothing);
    haptics.clear();
    final word = find.descendant(
      of: find.byType(FocusPlate),
      matching: find.text('Brezel'),
    );
    await tester.tap(word);
    await tester.pump();
    expect(sound.played, isEmpty);
    expect(haptics, isEmpty);
    // What it means and its plural stand there as ever.
    await frames(tester, 2500);
    expect(find.text('Plural: die Brezeln').hitTestable(), findsOneWidget);
    // Its neighbour has its recording, and so its speaker.
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();
    await frames(tester, 900);
    expect(speaker, findsOneWidget);
  });

  testWidgets('an expression (B1–C2) has no speaker', (tester) async {
    useSound(sound: FakeUnitSound(canSay: true));
    final detail = detailOf(topicsAt('B1').first['id'] as String);
    final step = detail.steps.whereType<ExpressionsStep>().first;
    await show(
      tester,
      page(WordsStepView.expressions(step: step, cues: StepCues.alone())),
    );
    await frames(tester, 1000);
    await tester.tap(find.text(step.items.first.de));
    await tester.pump();
    await frames(tester, 900);
    expect(find.byType(FocusPlate), findsOneWidget);
    expect(speaker, findsNothing);
  });
}
