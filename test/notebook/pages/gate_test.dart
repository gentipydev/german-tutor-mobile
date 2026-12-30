import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/practice_page.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';

import '../../data/fake_backend.dart';
import '../../places/gate_harness.dart';
import 'harness.dart';

/// The notebook in the whole app: the backend's answers, kept on the phone,
/// and the course behind "Üben".
void main() {
  testWidgets('from a pattern to its rule and exercises, and back to it, one '
      'page at a time', (tester) async {
    final backend = FakeBackend(grammarStages: true);
    backend.notebook['mia'] = {
      '/v1/notebook': {
        'name': 'Mia',
        'level': 'A1',
        'help': true,
        'stats': {'conversations': 1, 'minutes': 5, 'practising': 1},
        'latest': {
          'id': 't1',
          'started_at': '2026-12-17T10:00:00Z',
          'minutes': 5,
          'status': 'done',
          'title_de': 'Beim Bäcker',
          'recap_de': 'Wir haben Brötchen gekauft.',
        },
      },
      '/v1/notebook/practice': {
        'help': true,
        'practising': [
          {
            'key': 'gender.noun',
            'label_de': 'der, die oder das?',
            'label_en': 'der, die or das?',
            'description_de': 'Jedes Nomen hat ein Genus.',
            'description_en': 'Every noun has a gender.',
            'status': 'active',
            'examples': [
              {'said': 'der Lampe', 'correct': 'die Lampe'},
            ],
          },
        ],
        'improving': <Object>[],
        'mastered': <Object>[],
      },
    };
    final app = await openApp(tester, places: const [], backend: backend);
    final tutor = find.byType(TutorCharacter);
    final face = tester.state(tutor);
    await app.fromMenu('Notizbuch');
    await app.settle();
    expect(find.byType(NotebookScreen), findsOneWidget);
    await into(tester, 'Üben');
    await app.settle();
    await tester.tap(find.text('der, die oder das?').hitTestable());
    await app.frames(1200);
    expect(find.byType(PatternPage), findsOneWidget);

    await tester.tap(find.text(PatternPage.rule.de));
    await app.frames(1500);
    expect(find.byType(GrammarScreen).hitTestable(), findsOneWidget);
    // Its × leads back to the very same page of the notebook.
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable());
    await app.frames(1500);
    expect(find.byType(GrammarScreen), findsNothing);
    expect(find.byType(PatternPage).hitTestable(), findsOneWidget);
    expect(tester.state(tutor), same(face));

    for (final page in const [PracticePage, NotebookScreen]) {
      await tester.tap(find.byIcon(Icons.close_rounded).hitTestable());
      await app.frames(1500);
      expect(find.byType(page), findsOneWidget);
    }
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable());
    await app.frames(2000);
    expect(find.byType(NotebookScreen), findsNothing);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });
}
