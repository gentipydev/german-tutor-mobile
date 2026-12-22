// What a learner gets right or wrong in a unit counts for the rule it tests
// (2026-12-21), once, and only for an exercise that tests one; and no page of
// a unit or a topic names its source (2026-12-22).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/pieces/piece_source_line.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';

import '../grammar/fake_grammar.dart';
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';

/// "Im Café" as the backend serves it to an app that names what it draws:
/// each step with its piece. (Its heard steps are left out: no recordings.)
/// [sourced]: each piece with a source whose licence asks for its name.
TopicDetail cafe({bool sourced = false}) {
  final json = jsonDecode(
    File('test/pieces/topics.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final topic = (json['topics'] as List).cast<Map<String, dynamic>>();
  final cafe = topic.firstWhere((t) => t['id'] == 'cafe');
  if (sourced) {
    for (final step in (cafe['steps'] as List).cast<Map<String, dynamic>>()) {
      step['source'] = {
        'attribution': 'CK on Tatoeba (https://tatoeba.org)',
        'licence': 'CC-BY-2.0-FR',
      };
    }
  }
  return TopicDetail.fromJson(cafe);
}

final path = GrammarPath(
  version: 'x',
  exercises: const {
    'cafe.article.1': 'gender.noun',
    'cafe.gap.1': 'conjugation.ending',
  },
);

void main() {
  setUp(() => GrammarPath.current = path);
  tearDown(() => GrammarPath.current = GrammarPath.none);

  Future<FakeGrammarLearner> open(
    WidgetTester tester,
    TopicDetail unit, {
    bool course = true,
  }) async {
    final learner = FakeGrammarLearner();
    final store = TopicStore(FakeTopics(), ownerId: 'mia')..setCourse(course);
    addTearDown(store.dispose);
    await show(
      tester,
      Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: TrainingView(
            detail: unit,
            store: store,
            course: course,
            grammar: learner,
            onClose: () {},
          ),
        ),
      ),
    );
    await frames(tester, 1200);
    return learner;
  }

  testWidgets('each answer counts for its rule; the words, the dialogue and a '
      'match for none', (tester) async {
    final unit = cafe();
    expect(unit.steps.map(TopicDetail.kindOf), [
      'words',
      'dialogue',
      'article',
      'match',
      'gap',
    ]);
    final learner = await open(tester, unit);
    await doStep(tester, unit, 0);
    await doStep(tester, unit, 1);
    expect(learner.rules, isEmpty);
    await doStep(tester, unit, 2);
    expect(learner.rules, [('gender.noun', true)]);
    await doStep(tester, unit, 3);
    await answer(tester, unit.steps[4], wrong: true);
    expect(learner.rules, [
      ('gender.noun', true),
      ('conjugation.ending', false),
    ]);
    expect(learner.practiceOf('conjugation.ending').trouble, isTrue);
    await frames(tester, 3000);
  });

  testWidgets('no page names its source, in a unit or a topic, though every '
      'piece has one (the user\'s choice, 2026-12-22)', (tester) async {
    final unit = cafe(sourced: true);
    expect([
      for (var i = 0; i < unit.steps.length; i++) unit.pieceOf(i)?.source,
    ], everyElement(isNotNull));
    for (final course in [true, false]) {
      await open(tester, unit, course: course);
      for (var i = 0; i < unit.steps.length; i++) {
        final at = 'step $i, course: $course';
        expect(find.byType(PieceSourceLine), findsNothing, reason: at);
        expect(find.textContaining('Quelle'), findsNothing, reason: at);
        if (i < unit.steps.length - 1) await doStep(tester, unit, i);
      }
      await answer(tester, unit.steps.last);
      await frames(tester, 3000);
      expect(find.textContaining('Quelle'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    }
  });

  testWidgets('a learner without the course (B1 and above, or no level yet) '
      'sees and leaves behind what they always did', (tester) async {
    final unit = cafe();
    for (final course in [true, false]) {
      final learner = await open(tester, unit, course: course);
      for (var i = 0; i < 4; i++) {
        await doStep(tester, unit, i);
      }
      await answer(tester, unit.steps[4], wrong: true);
      await frames(tester, 3000);
      final said = tester
          .widgetList<RichText>(find.byType(RichText))
          .map((w) => w.text.toPlainText())
          .where((text) => text.contains('gehört zu'));
      expect(said, course ? hasLength(1) : isEmpty);
      expect(learner.rules, course ? hasLength(2) : isEmpty);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  testWidgets('without the path a unit counts for itself alone, as before', (
    tester,
  ) async {
    GrammarPath.current = GrammarPath.none;
    final unit = cafe();
    final learner = await open(tester, unit);
    for (var i = 0; i < 3; i++) {
      await doStep(tester, unit, i);
    }
    expect(learner.rules, isEmpty);
  });

  test('in the review, a unit\'s exercise leads to its rule', () {
    UnitClips.current = UnitClips.none;
    final unit = cafe();
    ReviewItem gap() => reviewItems(
      units: [
        (topic: unit.topic.withReported({...Station.values}), detail: unit),
      ],
    ).whereType<UnitExerciseCard>().single;
    expect(gap().pattern, 'conjugation.ending');
    GrammarPath.current = GrammarPath.none;
    expect(gap().pattern, isNull);
    // Its schedule stays its own, whatever is known of its rule.
    GrammarPath.current = path;
    final key = gap().key;
    GrammarPath.current = GrammarPath.none;
    expect(gap().key, key);
  });
}
