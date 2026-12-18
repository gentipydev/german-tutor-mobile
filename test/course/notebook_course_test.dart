// The course in the notebook's Üben (phase 4): the day's review above the
// patterns, a way from each pattern to its grammar card; for a learner
// without the course Üben is as it was. (Since 2026-12-18 "Grammatik", all
// the rules, isn't a place here any more: it has its own card in the menu,
// beside Themen.)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_place.dart';
import 'package:german_tutor_mobile/notebook/demo_notebook.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/notebook/practice_section.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../grammar/fake_grammar.dart';
import '../review/review_engine_test.dart' show pattern;
import '../topics/topic_harness.dart' show frames;
import 'fake_course_state.dart';

void main() {
  final one = ReviewPlan(
    [
      ReviewTurn(
        reviewItems(
          units: const [],
          patterns: [
            pattern('case.accusative', 'Akkusativ', [('a', 'b')]),
          ],
        ).single,
        ReviewKind.choose,
      ),
    ],
    due: 1,
    fresh: 0,
  );

  Future<List<String>> open(
    WidgetTester tester, {
    bool course = true,
    String level = 'A2',
    ReviewPlan? review,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    final log = <String>[];
    final presence = TutorPresence();
    final store = NotebookStore(
      DemoNotebook(
        level: level,
        reviewPolls: 0,
        delay: Duration.zero,
        clock: () => DateTime(2026, 12, 9, 18, 30),
      ),
      ownerId: 'mia',
    )..select(NotebookSection.practice);
    addTearDown(() {
      store.dispose();
      presence.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: NotebookScreen(
          presence: presence,
          store: store,
          onClose: () {},
          now: DateTime(2026, 12, 9, 18, 30),
          course: course
              ? NotebookCourse(
                  grammar: fixtureGrammar(),
                  learner: FakeCourseState(),
                  review: () => review ?? one,
                  openReview: (_) => log.add('review'),
                  openGrammar: (_, key) => log.add('grammar $key'),
                )
              : null,
        ),
      ),
    );
    await frames(tester, 1500);
    return log;
  }

  testWidgets('today\'s review above the patterns; no "Grammatik" place', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.tap(find.text(PracticeSection.review));
    expect(log, ['review']);
    expect(
      tester.getTopLeft(find.text(PracticeSection.review)).dy,
      lessThan(tester.getTopLeft(find.byType(PracticeCard).first).dy),
    );
    // The rules are in the menu now, not here.
    expect(find.text('Grammatik'), findsNothing);
    expect(find.text('Alle Regeln mit Übungen.'), findsNothing);
    await expectLater(
      find.byType(NotebookScreen),
      matchesGoldenFile('goldens/notebook_practice_light.png'),
    );
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a pattern opened leads to its rule and exercises', (
    tester,
  ) async {
    final log = await open(tester);
    final card = find.byType(PracticeCard).first;
    final key = tester.widget<PracticeCard>(card).pattern.key;
    expect(find.text(PracticeCard.rule), findsNothing);
    await tester.tap(card);
    await frames(tester, 500);
    await tester.ensureVisible(find.text(PracticeCard.rule));
    await tester.pump();
    await tester.tap(find.text(PracticeCard.rule));
    expect(log, ['grammar $key']);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('nothing to review: no place above the patterns, at A0 too', (
    tester,
  ) async {
    await open(tester, level: 'A0', review: ReviewPlan.empty);
    expect(find.text(PracticeSection.review), findsNothing);
    expect(find.text('Grammatik'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('without the course, Üben is as it was', (tester) async {
    await open(tester, course: false);
    expect(find.text(PracticeSection.review), findsNothing);
    expect(find.text('Grammatik'), findsNothing);
    await tester.tap(find.byType(PracticeCard).first);
    await frames(tester, 500);
    expect(find.text(PracticeCard.rule), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });
}
