// A review card that tests a rule counts for the rule (2026-12-21): the
// learner's own sentences, a unit's exercise; once, though a card not known
// comes a second time.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../course/course_harness.dart';
import '../grammar/fake_grammar.dart';
import '../topics/topic_harness.dart';
import 'review_engine_test.dart' show now, order, pattern;

void main() {
  testWidgets('an answer counts for its rule once', (tester) async {
    final items = reviewItems(
      units: const [],
      patterns: [
        pattern('case.accusative', 'Akkusativ', [
          ('Ich habe ein Bruder', 'Ich habe einen Bruder'),
        ]),
      ],
    );
    final learner = FakeGrammarLearner();
    await show(
      tester,
      Material(
        type: MaterialType.transparency,
        child: ReviewScreen(
          plan: ReviewPlan.of(
            items: items,
            cards: const <String, KeptCard>{},
            order: order(),
            now: now,
          ),
          cards: const {},
          help: false,
          learner: learner,
          grammar: fixtureGrammar(),
          onAnswered: (_, _) {},
          onClose: () {},
          clock: () => now,
        ),
      ),
    );
    await frames(tester, 1200);
    final step = items.single.stepFor(ReviewKind.choose, 1) as ChoiceStep;
    await answer(tester, step, wrong: true);
    await frames(tester, 1200);
    expect(learner.rules, [('case.accusative', false)]);
    await tester.tap(find.text('Weiter').hitTestable());
    await frames(tester, 1500);
    // Once more at the end: practice, not counted again.
    await answer(tester, step);
    await frames(tester, 2500);
    expect(learner.rules, hasLength(1));
  });
}
