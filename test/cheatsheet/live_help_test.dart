import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/help_words.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_help.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet_tile.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/live_help.dart';

import '../live/call_help_test.dart' show HelpCall, someHelp;

/// The help for this moment, on the open sheet, above the fixed phrases.
void main() {
  late HelpCall call;
  late CallHelp help;
  var closed = 0;

  Future<void> open(
    WidgetTester tester, {
    CefrLevel level = CefrLevel.a1,
    CheatSheetPlan? plan,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    Size size = const Size(402, 874),
  }) async {
    closed = 0;
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final thisCall = call = HelpCall();
    final thisHelp = help = CallHelp(call);
    addTearDown(() {
      thisHelp.dispose();
      thisCall.dispose();
    });
    call.show(status: LiveStatus.live, tutor: 'Hallo Ana!');
    await tester.runAsync(() => call.says({'ready': true}));
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: CheatSheet(
            plan:
                plan ??
                const LevelCheatSheet().planFor(
                  CheatSheetLearner(
                    level: level,
                    tutorName: 'Nico',
                    name: 'Ana',
                  ),
                ),
            top: 300,
            live: help,
            tutor: 'Nico',
            onClosed: () => closed++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> comes(WidgetTester tester) async {
    await tester.tap(find.text(HelpWords.ask.de));
    await tester.pump();
    expect(find.text(HelpWords.coming.de), findsOneWidget);
    await tester.runAsync(() => call.says(someHelp(1)));
    await tester.pumpAndSettle();
  }

  testWidgets('it stands above the fixed phrases, which are all still '
      'there', (tester) async {
    await open(tester);
    expect(find.text('Hilfe'), findsOneWidget);
    expect(find.text('Spickzettel'), findsNothing);
    expect(
      tester.getRect(find.byType(LiveHelp)).bottom,
      lessThan(tester.getRect(find.byType(CheatSheetTile).first).top),
    );
    expect(
      find.text('Hallo Nico! Ich heiße Ana und ich lerne Deutsch.'),
      findsOneWidget,
    );
    // Nothing was asked for by itself.
    expect(call.asked, hasLength(1));
  });

  testWidgets('keywords, then answers; a tap has him say one, and the sheet '
      'stays', (tester) async {
    await open(tester);
    await comes(tester);
    expect(find.text('das Wochenende'), findsOneWidget);
    expect(find.text('the weekend'), findsOneWidget);
    expect(find.text('Ich schlafe lange.'), findsNothing);
    await tester.tap(find.text(HelpWords.more.de));
    await tester.pumpAndSettle();
    expect(find.text('das Wochenende'), findsNothing);
    await tester.tap(find.text('Ich schlafe lange.'));
    await tester.pumpAndSettle();
    expect(call.asked.last, {'want': 'say', 'id': 1, 'n': 1});
    expect(find.text('Ich schlafe lange.'), findsOneWidget);
    expect(closed, 0);
    // They say it, and he answers: the help makes way for the next.
    call
      ..show(student: 'Ich schlafe lange.')
      ..show(tutor: 'Schön!');
    await tester.pumpAndSettle();
    expect(find.text('Ich schlafe lange.'), findsNothing);
    expect(find.text(HelpWords.ask.de), findsOneWidget);
    expect(closed, 0);
  });

  testWidgets('slower, and an explanation, are his to do: the sheet makes '
      'way', (tester) async {
    await open(tester);
    await tester.tap(find.text(HelpWords.slower.de));
    await tester.pumpAndSettle();
    expect(call.asked.last, {'want': 'pace', 'on': true});
    expect(closed, 1);

    await open(tester);
    await tester.tap(find.text(HelpWords.explain.de));
    await tester.pumpAndSettle();
    expect(call.asked.last, {'want': 'explain'});
    expect(closed, 1);
  });

  testWidgets('he speaks slowly: the chip says so, and another tap ends '
      'it', (tester) async {
    await open(tester);
    AnswerChip chip() => tester.widget<AnswerChip>(
      find.widgetWithText(AnswerChip, HelpWords.slower.de),
    );
    expect(chip().selected, isFalse);
    help.setSlower(true);
    await tester.pumpAndSettle();
    expect(chip().selected, isTrue);
    await tester.tap(find.text(HelpWords.slower.de));
    await tester.pumpAndSettle();
    expect(call.asked.last, {'want': 'pace', 'on': false});
  });

  testWidgets('its own words have their English up to A1 only', (tester) async {
    await open(tester);
    expect(find.text(HelpWords.ask.en!), findsOneWidget);
    expect(find.text(HelpWords.slower.en!), findsOneWidget);
    await open(tester, level: CefrLevel.b1);
    expect(find.text(HelpWords.ask.de), findsOneWidget);
    expect(find.text(HelpWords.ask.en!), findsNothing);
    expect(find.text(HelpWords.slower.en!), findsNothing);
  });

  testWidgets('without a Spickzettel (B2 by default) it stands alone', (
    tester,
  ) async {
    await open(
      tester,
      plan: const CheatSheetPlan(items: [], english: SheetEnglish.never),
    );
    await comes(tester);
    expect(find.byType(CheatSheetTile), findsNothing);
    expect(find.text('das Wochenende'), findsOneWidget);
  });

  testWidgets('large text on a small phone: nothing runs over', (tester) async {
    await open(tester, textScale: 2, size: const Size(320, 568));
    // (The sheet is small there: its list scrolls.)
    await tester.ensureVisible(find.text(HelpWords.ask.de));
    await comes(tester);
    await tester.ensureVisible(find.text(HelpWords.more.de));
    await tester.pumpAndSettle();
    await tester.tap(find.text(HelpWords.more.de));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (name, level, brightness, steps) in [
    ('words_a1_light', CefrLevel.a1, Brightness.light, 1),
    ('answers_a1_dark', CefrLevel.a1, Brightness.dark, 2),
    ('answers_b1_light', CefrLevel.b1, Brightness.light, 2),
    ('ask_a0_light', CefrLevel.a0, Brightness.light, 0),
  ]) {
    testWidgets('how it looks: $name', (tester) async {
      await open(tester, level: level, brightness: brightness);
      if (steps > 0) await comes(tester);
      if (steps > 1) {
        await tester.tap(find.text(HelpWords.more.de));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ich schlafe lange.'));
        await tester.pumpAndSettle();
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/live_help_$name.png'),
      );
    });
  }
}
