import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import 'fake_topics.dart';
import 'topic_harness.dart';

/// Every topic of every level (the fixture's 28, A0–C2) plays from its
/// first step to Fertig the way a learner goes since 2026-12-18, when the
/// steps stopped following a finger: each step answered, then on by its
/// "Weiter" or by itself. Once without a tutor's recordings; the course's
/// units (A0–A2) once more with them and their grammar cards, so with their
/// Hören, listening exercises and Grammatik too.
void main() {
  Future<void> play(
    WidgetTester tester,
    Json topic, {
    required bool sound,
  }) async {
    if (sound) {
      useSound(clips: FakeUnitClips());
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
    }
    final id = topic['id'] as String;
    final level = topic['level'] as String;
    final course = const {'A0', 'A1', 'A2'}.contains(level);
    final help = level == 'A0' || level == 'A1';
    final source = LevelTopics(help: help);
    final store = TopicStore(source, ownerId: 'mia')
      ..setCourse(course, notify: false);
    addTearDown(store.dispose);
    await store.load();
    final detail = TopicDetail.fromJson({
      ...topic,
      'help': help,
      'saved': <String>[],
    });
    if (sound) {
      expect(
        detail.steps.whereType<ListenStep>(),
        isNotEmpty,
        reason: '$id is heard',
      );
    }
    await show(
      tester,
      page(
        TrainingView(
          detail: detail,
          store: store,
          course: course,
          random: math.Random(1),
          onClose: () {},
        ),
      ),
    );
    await frames(tester, 1200);
    for (var i = 0; i < detail.steps.length; i++) {
      final step = detail.steps[i];
      expect(pageOf(tester), i, reason: '$id: step $i (${step.runtimeType})');
      // Hören is heard to its end first (a long dialogue takes a while).
      if (step is ListenStep) await frames(tester, 40000);
      await answer(tester, step);
      await onFrom(tester, i);
    }
    expect(onFertig(tester), isTrue, reason: id);
    expect(find.byType(FinishView), findsOneWidget);
    expect(source.finished.single.$1, id);
    expect(tester.takeException(), isNull);
  }

  group('without a tutor\'s recordings', () {
    for (final topic in LevelTopics.all) {
      testWidgets('${topic['level']} ${topic['id']}', (tester) async {
        await play(tester, topic, sound: false);
      });
    }
  });

  group('with a tutor\'s recordings and the grammar cards (the course)', () {
    for (final topic in LevelTopics.all) {
      if (!const {'A0', 'A1', 'A2'}.contains(topic['level'])) continue;
      testWidgets('${topic['level']} ${topic['id']}', (tester) async {
        await play(tester, topic, sound: true);
      });
    }
  });
}
