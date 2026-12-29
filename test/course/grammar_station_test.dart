// Grammatik as a unit's station (the course, phase 4): there only with its
// card on the phone, done once its exercises are answered, its exercises
// for the card alone (the topic's score doesn't know them).
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import '../grammar/fake_grammar.dart';
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';

void main() {
  setUp(() => GrammarSet.current = fixtureGrammar());
  tearDown(() => GrammarSet.current = GrammarSet.none);

  test('every unit from A1 on has one, and one at A0, after their '
      'exercises', () {
    final with_ = <String>{};
    for (final level in ['A0', 'A1', 'A2']) {
      for (final id in unitsOf(level)) {
        final detail = TopicDetail.fromJson(detailJson(id));
        if (!detail.topic.stations.contains(Station.grammar)) continue;
        with_.add(id);
        expect(detail.stationOfStep.last, Station.grammar);
        expect(detail.steps.last.questions, 0);
        expect((detail.steps.last as GrammarStep).card, isNotNull);
      }
    }
    expect(with_, {'woher', ...unitsOf('A1'), ...unitsOf('A2')});
  });

  testWidgets('the rest done, the unit opens at it; its exercises answered, '
      'the unit is finished', (tester) async {
    final source = FakeTopics()..stations['baecker'] = {...allThree};
    final page = await openCourse(tester, source: source, level: CefrLevel.a1);
    expect(find.byType(TopicCheck), findsNothing);
    final detail = TopicDetail.fromJson(detailJson('baecker'));
    final asked = detail.questions;
    await openUnit(tester, 'baecker');
    expect(find.byType(GrammarCardView).hitTestable(), findsOneWidget);
    expect(find.text('Akkusativ').hitTestable(), findsOneWidget);
    // Looked at is not done.
    expect(source.stations['baecker'], isNot(contains(Station.grammar)));
    await answer(tester, detail.steps.last);
    await frames(tester, 300);
    expect(source.stations['baecker'], contains(Station.grammar));
    expect(page.store.topicOf('baecker')!.finished, isTrue);
    // The topic's questions are what they were.
    expect(detail.questions, asked);
    expect(source.finished, isEmpty);
    await tester.tap(wayOn());
    await frames(tester, 1200);
    expect(find.byType(GrammarCardView).hitTestable(), findsNothing);
    await leave(tester);
    await frames(tester, 1500);
    expect(find.byType(TopicCheck), findsOneWidget);
  });
}
