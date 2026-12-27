import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_items.dart';
import 'package:german_tutor_mobile/cheatsheet/help_words.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/live_help.dart';

import '../live/call_help_test.dart' show someHelp;
import 'cheat_sheet_harness.dart';

/// "Hilfe" on the tutor page: its button beside the orb in a call that has
/// help, and the sheet it opens.
void main() {
  Future<void> says(
    WidgetTester tester,
    TutorPage page,
    Map<String, dynamic> data,
  ) async {
    page.session.tellsUs('tutor.help', data);
    await frames(tester, 400);
  }

  List<Map<String, Object?>> asked(TutorPage page) => [
    for (final (type, data) in page.session.told)
      if (type == 'call.help') data,
  ];

  testWidgets('without help from the backend the Spickzettel is as it '
      'was', (tester) async {
    final page = await inCall(tester);
    expect(asked(page), [
      {'want': 'ready'},
    ]);
    // (Its button says what it is for, to every learner.)
    expect(find.text('Hilfe'), findsOneWidget);
    expect(find.text('Spickzettel'), findsNothing);
    await openSheet(tester);
    expect(find.text('Spickzettel'), findsOneWidget);
    expect(find.byType(LiveHelp), findsNothing);
    expect(tiles, findsWidgets);
    expect(asked(page), hasLength(1));
  });

  testWidgets('one tap on "Hilfe": the sheet opens and the words come; '
      'nothing opens by itself', (tester) async {
    final page = await inCall(tester);
    await says(tester, page, {'ready': true});
    expect(find.text('Hilfe'), findsOneWidget);
    expect(find.text('Spickzettel'), findsNothing);
    expect(sheet, findsNothing);
    await openSheet(tester);
    expect(asked(page).last, {'want': 'words', 'id': 1});
    expect(find.text(HelpWords.coming.de), findsOneWidget);
    await says(tester, page, someHelp(1));
    expect(find.text('das Wochenende'), findsOneWidget);
    expect(tiles, findsWidgets);
    // Closed and opened again: the same help, not asked for twice.
    await tester.tap(find.byTooltip('Schließen'));
    await frames(tester, 500);
    expect(sheet, findsNothing);
    await openSheet(tester);
    expect(find.text('das Wochenende'), findsOneWidget);
    expect(asked(page), hasLength(2));
  });

  testWidgets('the question that needs an answer stands above the help', (
    tester,
  ) async {
    final page = await inCall(tester);
    await says(tester, page, {'ready': true});
    page.session.show(tutor: 'Schön! Wer isst am liebsten deinen Kuchen?');
    await openSheet(tester);
    await says(tester, page, someHelp(1));
    final question = find.descendant(
      of: sheet,
      matching: find.text('„Wer isst am liebsten deinen Kuchen?“'),
    );
    expect(question, findsOneWidget);
    expect(
      tester.getRect(question).bottom,
      lessThan(tester.getRect(find.text('das Wochenende')).top),
    );
  });

  testWidgets('the first sentence is there only until they have spoken '
      'twice', (tester) async {
    final page = await inCall(tester);
    await says(tester, page, {'ready': true});
    final first = find.textContaining('Ich heiße');
    page.session.learnerLines = 1;
    await openSheet(tester);
    expect(first, findsOneWidget);
    // (It doesn't go while somebody may be reading it.)
    page.session
      ..learnerLines = 2
      ..show(student: 'Ich heiße Ana.');
    await frames(tester, 300);
    expect(find.descendant(of: sheet, matching: first), findsOneWidget);
    await tester.tap(find.byTooltip('Schließen'));
    await frames(tester, 500);
    await openSheet(tester);
    expect(find.descendant(of: sheet, matching: first), findsNothing);
    expect(tiles, findsWidgets);
  });

  testWidgets('"Langsamer" closes the sheet, and his words can be read '
      'again', (tester) async {
    final page = await inCall(tester, tutor: Tutors.emma);
    await says(tester, page, {'ready': true});
    await openSheet(tester);
    await tester.tap(find.text(HelpWords.slower.de));
    await frames(tester, 600);
    expect(asked(page).last, {'want': 'pace', 'on': true});
    expect(sheet, findsNothing);
  });

  testWidgets('B2, who has no Spickzettel: help is there too', (tester) async {
    final page = await inCall(tester, level: CefrLevel.b2);
    expect(chip, findsNothing);
    await says(tester, page, {'ready': true});
    expect(find.text('Hilfe'), findsOneWidget);
    await openSheet(tester);
    await says(tester, page, someHelp(1));
    expect(find.text('das Wochenende'), findsOneWidget);
    expect(tiles, findsNothing);
  });

  testWidgets('a role play shows both: the help, and its three phrases', (
    tester,
  ) async {
    final page = await openTutorPage(
      tester,
      startOnOpen: true,
      topic: 'baecker',
      mission: true,
      missionSheet: (_) => const [
        PhraseItem(
          phrase: Said('Ich hätte gern …', "I'd like …"),
          example: Said('Ich hätte gern zwei Brötchen.'),
        ),
      ],
    );
    await frames(tester, 2000);
    await goLive(tester, page);
    await says(tester, page, {'ready': true});
    await openSheet(tester);
    await says(tester, page, someHelp(1));
    expect(
      tester.getRect(find.text('das Wochenende')).top,
      lessThan(tester.getRect(find.text('Ich hätte gern …')).top),
    );
  });

  testWidgets('it goes with the call', (tester) async {
    final page = await inCall(tester);
    await says(tester, page, {'ready': true});
    await openSheet(tester);
    page.session.show(status: LiveStatus.offline);
    await frames(tester, 400);
    expect(sheet, findsNothing);
    expect(find.text('Hilfe'), findsNothing);
  });

  for (final (tutor, brightness) in [
    (Tutors.nico, Brightness.light),
    (Tutors.emma, Brightness.dark),
  ]) {
    testWidgets('how it looks: ${tutor.name}, ${brightness.name}', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        tutor: tutor,
        brightness: brightness,
      );
      await tapOrb(tester);
      await frames(tester, 2500);
      page.session.show(
        status: LiveStatus.live,
        tutor: 'Was machst du gern am Wochenende?',
      );
      await says(tester, page, {'ready': true});
      final name = '${tutor.id}_${brightness.name}';
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/call_help_chip_$name.png'),
      );
      await openSheet(tester);
      await says(tester, page, someHelp(1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/call_help_sheet_$name.png'),
      );
    });
  }
}
