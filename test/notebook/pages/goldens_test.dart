import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';

import 'harness.dart';

/// Every page of the notebook, as it looks: in German by day, and with the
/// English of A1 by night.
void main() {
  for (final (name, level, theme) in [
    ('b1_light', 'B1', AppTheme.light),
    ('a1_dark', 'A1', AppTheme.dark),
  ]) {
    Future<void> open(WidgetTester tester, {String? talk}) async {
      await openBook(
        tester,
        source: FixedNotebook(level: level),
        theme: theme,
        course: aCourse([]),
        talk: talk,
      );
      await run(tester);
      await run(tester, 4500); // past the proud moment
    }

    Future<void> looks(String page) => expectLater(
      find.byType(NotebookScreen),
      matchesGoldenFile('goldens/${page}_$name.png'),
    );

    testWidgets('home, $name', (tester) async {
      await open(tester);
      await looks('home');
    });

    testWidgets('words, one of them open, $name', (tester) async {
      await open(tester);
      await into(tester, 'Wortschatz');
      await run(tester, 900);
      await tester.tap(find.text('Hafen'));
      await run(tester, 900);
      await looks('words');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('practice and one of its pages, $name', (tester) async {
      await open(tester);
      await into(tester, 'Üben');
      await run(tester, 900);
      await looks('practice');
      await tester.tap(find.text('Perfekt: sein oder haben?'));
      await run(tester, 4500);
      await looks('pattern');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('talks, $name', (tester) async {
      await open(tester);
      await into(tester, 'Gespräche');
      await run(tester, 900);
      await looks('talks');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a talk, from its top and further down, $name', (tester) async {
      await open(tester, talk: 'demo-hamburg');
      await looks('talk');
      scrollOf(tester).jumpTo(380);
      await run(tester, 900);
      await looks('talk_scrolled');
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('before the first conversation', (tester) async {
    await openBook(tester, source: FixedNotebook(level: 'EMPTY'));
    await run(tester);
    await expectLater(
      find.byType(NotebookScreen),
      matchesGoldenFile('goldens/empty_a1_light.png'),
    );
    await tester.pump(const Duration(seconds: 5));
  });
}
