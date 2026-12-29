// A unit nobody has recorded (2026-12-28): it is whole without its sound. No
// speaker on its words, no Hören and no listening exercise, no Probe, on its
// card, in its training and on Fertig, and it can be finished. The phone's own
// voice, where it has a German one, says nothing of it. So three of the recorded
// units, on a phone without the recordings, and every unit that isn't recorded
// yet, with those the app ships.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/topics/speaking_cards.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import '../grammar/fake_grammar.dart';
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_sound.dart';

void main() {
  final speaker = find.byWidgetPredicate(
    (w) =>
        w is Icon &&
        (w.icon == Icons.volume_up_rounded ||
            w.icon == Icons.volume_up_outlined),
  );

  final shipped = BundledUnitClips({
    'emma': BundledUnitClips.parse(
      'emma',
      jsonDecode(File('assets/audio/units/emma/index.json').readAsStringSync()),
    ),
  });

  for (final (id, level, clips) in [
    ('hallo', CefrLevel.a0, UnitClips.none),
    ('supermarkt', CefrLevel.a1, UnitClips.none),
    ('arzt', CefrLevel.a2, UnitClips.none),
    for (final level in [CefrLevel.a0, CefrLevel.a1, CefrLevel.a2])
      for (final id in unitsOf(level.code))
        if (notRecorded.contains(id)) (id, level, shipped),
  ]) {
    final stations = [
      Station.words,
      Station.dialogue,
      Station.exercises,
      if (level != CefrLevel.a0) Station.grammar,
    ];
    testWidgets('$id (${level.code}): from its card to Fertig', (tester) async {
      final sound = useSound(clips: clips, sound: FakeUnitSound(canSay: true));
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      final source = FakeTopics();
      final store = TopicStore(source, ownerId: 'mia');
      addTearDown(store.dispose);
      await show(
        tester,
        TopicsScreen(
          store: store,
          level: level,
          course: true,
          random: math.Random(1),
          onClose: () {},
          speaking: SpeakingBridge(
            tutorId: 'emma',
            tutorName: 'Emma',
            onSprechzeit: (_) {},
            onProbe: (_) {},
          ),
        ),
      );
      await frames(tester, 2000);
      expect(store.topicOf(id)!.stations, stations);
      expect(marksOn(tester, id), isA<StationMarks>());

      await openUnit(tester, id);
      final steps = training(tester).detail.steps;
      expect(steps.whereType<ListenStep>(), isEmpty);
      expect(
        steps.where(
          (s) => s is HearPickStep || s is HearBuildStep || s is HearWordStep,
        ),
        isEmpty,
      );

      // Its words: opened, and tapped.
      final word = (steps.first as WordsStep).words.first.de;
      await wordsLand(tester);
      await tester.tap(find.text(word).first);
      await tester.pump();
      await frames(tester, 900);
      expect(find.byType(FocusPlate), findsOneWidget);
      expect(speaker, findsNothing);
      await tester.tap(
        find.descendant(of: find.byType(FocusPlate), matching: find.text(word)),
      );
      await tester.pump();
      expect(sound.played, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(FocusPlate),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pump();
      await frames(tester, 900);

      for (final (i, step) in steps.indexed) {
        expect(pageOf(tester), i, reason: '$id: step $i');
        await answer(tester, step);
        // (An answered exercise still offers the phone's voice for its sentence:
        // that goes with the exercise pages' own change.)
        if (find.byType(ExercisePage).evaluate().isEmpty) {
          expect(speaker, findsNothing, reason: '$id: ${step.runtimeType}');
        }
        await onFrom(tester, i);
      }

      expect(onFertig(tester), isTrue);
      expect(find.byKey(const ValueKey('sprechzeit-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('probe-card')), findsNothing);
      expect(
        find.textContaining(SpeakingCards.probeTitle('Emma')),
        findsNothing,
      );
      expect(speaker, findsNothing);
      expect(sound.played, isEmpty);
      final done = store.topicOf(id)!;
      expect(done.finished, isTrue);
      expect(done.done, containsAll(stations));
      expect(source.finished.single.$1, id);
      expect(tester.takeException(), isNull);
    });
  }
}
