// Wiederholen's page (the course, phase 4): today's cards one by one, what
// each answer keeps, the rule behind a card of the learner's own, leaving
// half way, and the end; how it looks.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/review/recall_card_view.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import '../topics/topic_harness.dart';
import 'review_engine_test.dart' show now, order, pattern, unit;

class _Page {
  final kept = <(String, Map<String, dynamic>)>[];
  final log = <String>[];
}

void main() {
  Future<_Page> open(
    WidgetTester tester,
    ReviewPlan plan, {
    bool help = true,
    GrammarSet? grammar,
    ThemeData? theme,
    double textScale = 1,
    bool reduceMotion = false,
  }) async {
    final page = _Page();
    await show(
      tester,
      ReviewScreen(
        plan: plan,
        cards: const {},
        help: help,
        grammar: grammar,
        clock: () => now,
        onAnswered: (key, state) => page.kept.add((key, state)),
        onFinished: () => page.log.add('finished'),
        onClose: () => page.log.add('closed'),
      ),
      theme: theme,
      textScale: textScale,
      reduceMotion: reduceMotion,
    );
    await frames(tester, 1500);
    return page;
  }

  ReviewPlan planOf(List<ReviewItem> items) => ReviewPlan.of(
    items: items,
    cards: const <String, KeptCard>{},
    order: order(),
    now: now,
  );

  List<ReviewItem> bakery() => reviewItems(
    units: [
      unit('baecker', {Station.words}),
    ],
  );

  testWidgets('a recall card: the drawing, then the word with its sound, '
      'then how well it was known', (tester) async {
    final sound = useSound();
    final items = bakery();
    final page = await open(tester, planOf(items));
    final word = (items.first as UnitWordCard).word;
    expect(find.text(RecallCardView.heading), findsOneWidget);
    expect(find.text(word.full).hitTestable(), findsNothing);
    expect(find.text('Gewusst'), findsNothing);
    await tester.tap(find.text('Zeigen'));
    await frames(tester, 1000);
    expect(find.text(word.full), findsOneWidget);
    expect(sound.played, hasLength(1));
    await tester.tap(find.text('Gewusst'));
    await frames(tester, 1000);
    expect(page.kept.single.$1, items.first.key);
    expect(page.kept.single.$2['n'], 1);
    // The next one is on the page.
    expect(find.text('Zeigen'), findsOneWidget);
    expect(page.log, isEmpty);
  });

  testWidgets('a session to its end; a card not known comes once more', (
    tester,
  ) async {
    useSound();
    final page = await open(tester, planOf(bakery().take(2).toList()));
    Future<void> card(String answer) async {
      await tester.tap(find.text('Zeigen'));
      await frames(tester, 800);
      await tester.tap(find.text(answer));
      await frames(tester, 1000);
    }

    await card('Noch nicht');
    await card('Fast');
    expect(page.kept, hasLength(2));
    expect(page.log, isEmpty);
    await card('Gewusst'); // the first again: for practice alone
    expect(page.kept, hasLength(2));
    expect(page.log, ['finished']);
    expect(find.text(ReviewScreen.finished), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d')), findsNothing);
    await tester.tap(find.text('Fertig'));
    expect(page.log, ['finished', 'closed']);
    await frames(tester, 1000);
  });

  testWidgets('leaving half way keeps what was answered', (tester) async {
    useSound();
    final page = await open(tester, planOf(bakery()));
    await tester.tap(find.text('Zeigen'));
    await frames(tester, 800);
    await tester.tap(find.text('Fast'));
    await frames(tester, 800);
    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(page.kept, hasLength(1));
    expect(page.log, ['closed']);
    await frames(tester, 600);
  });

  testWidgets('a card of the learner\'s own leads to its rule, and back to '
      'the session', (tester) async {
    final items = reviewItems(
      units: const [],
      patterns: [
        pattern('case.accusative', 'Akkusativ', [
          ('Ich habe ein Bruder', 'Ich habe einen Bruder'),
        ]),
      ],
    );
    final page = await open(tester, planOf(items), grammar: fixtureGrammar());
    expect(find.text('Was ist richtig?'), findsOneWidget);
    // Not before the answer: it would give it away.
    expect(find.text(ReviewScreen.rule).hitTestable(), findsNothing);
    await answer(
      tester,
      items.first.stepFor(ReviewKind.choose, 1) as ChoiceStep,
      wrong: true,
    );
    await frames(tester, 800);
    expect(find.textContaining(RegExp('[Ff]ehler|falsch')), findsNothing);
    await tester.tap(find.text(ReviewScreen.rule));
    await frames(tester, 1200);
    expect(find.byType(GrammarCardView), findsOneWidget);
    // Back leads to the card, not out of the session.
    await tester.binding.handlePopRoute();
    await frames(tester, 800);
    expect(find.byType(GrammarCardView), findsNothing);
    expect(page.log, isEmpty);
    await tester.tap(find.text('Weiter').hitTestable());
    await frames(tester, 1500);
    // Once more at the end, unscored.
    expect(find.text('Was ist richtig?'), findsOneWidget);
    expect(page.kept, hasLength(1));
  });

  testWidgets('nothing to review: said kindly, never an empty page', (
    tester,
  ) async {
    await open(tester, ReviewPlan.empty);
    expect(find.text(ReviewScreen.nothing), findsOneWidget);
    expect(find.text('Fertig'), findsOneWidget);
  });

  for (final (name, theme, scale) in [
    ('light', AppTheme.light, 1.0),
    ('dark', AppTheme.dark, 1.0),
    ('light_large', AppTheme.light, 1.6),
  ]) {
    testWidgets('looks: recall and the end, $name', (tester) async {
      useSound();
      final kasse = bakery().take(1).toList();
      await open(tester, planOf(kasse), theme: theme, textScale: scale);
      await tester.tap(find.text('Zeigen'));
      await frames(tester, 1500);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/recall_$name.png'),
      );
      await tester.tap(find.text('Gewusst'));
      await frames(tester, 2000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/end_$name.png'),
      );
    });
  }
}
