// What every page asks the system's bars for (2026-12-24): a clear
// navigation bar with the right buttons, light and dark; and where the phone
// has buttons there, a short fade to the paper's colour behind them.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_place.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/system_bars.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_group_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

import '../grammar/fake_grammar.dart';

const _clear = Color(0x00000000);

/// What the system was asked for last.
SystemUiOverlayStyle get asked => SystemChrome.latestStyle!;

/// [home] as the app shows a page, on a phone whose bar at the lower edge is
/// [bar] high.
Future<void> show(
  WidgetTester tester,
  Widget home, {
  required bool dark,
  double bar = 48,
}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(top: 24 * 3, bottom: bar * 3);
  tester.view.viewPadding = FakeViewPadding(top: 24 * 3, bottom: bar * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: SystemBars.wrap,
      home: home,
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

/// The pages of the app stand on the tutor's stage.
Widget stage({bool placed = false}) => placed
    ? TutorStage(
        nico: const SizedBox.expand(),
        band: const SizedBox(height: 40),
        place: const AlwaysStoppedAnimation(1),
        portraitContent: (context, geometry) => GrammarScreen(
          cards: fixtureStages(),
          level: CefrLevel.a1,
          learner: FakeGrammarLearner(),
          onClose: () {},
        ),
      )
    : const TutorStage(
        nico: SizedBox.expand(),
        band: SizedBox(height: 120, width: 100),
      );

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('clear: transparent, no contrast enforced, dark buttons on the light '
      'theme and light ones on the dark', () {
    for (final (theme, icons) in [
      (Brightness.light, Brightness.dark),
      (Brightness.dark, Brightness.light),
    ]) {
      final style = SystemBars.of(theme);
      expect(style.systemNavigationBarColor, _clear);
      expect(style.systemNavigationBarDividerColor, _clear);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarIconBrightness, icons);
      expect(style.statusBarIconBrightness, icons);
      expect(style.statusBarBrightness, theme);
    }
    // (What Flutter's own two styles ask for: a black bar, white buttons.)
    for (final own in [SystemUiOverlayStyle.light, SystemUiOverlayStyle.dark]) {
      expect(own.systemNavigationBarColor, const Color(0xFF000000));
      expect(own.systemNavigationBarIconBrightness, Brightness.light);
    }
  });

  for (final dark in [false, true]) {
    final icons = dark ? Brightness.light : Brightness.dark;
    final theme = dark ? 'dark' : 'light';
    void isClear() {
      expect(asked.systemNavigationBarColor, _clear);
      expect(asked.systemNavigationBarDividerColor, _clear);
      expect(asked.systemNavigationBarContrastEnforced, isFalse);
      expect(asked.systemNavigationBarIconBrightness, icons);
      expect(asked.statusBarIconBrightness, icons);
    }

    testWidgets('$theme: every kind of page asks the system for a clear bar '
        'with the right buttons', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final pages = <String, Widget>{
        'the stage': stage(),
        'a page on the stage (Grammatik)': stage(placed: true),
        // (Whatever stands on nothing of ours: the app itself asks.)
        'a bare page': const ColoredBox(color: Color(0xFF808080)),
        'a page with a bar of its own (the gallery)': Scaffold(
          appBar: AppBar(title: const Text('x')),
          body: const SizedBox.expand(),
        ),
      };
      for (final MapEntry(key: name, value: page) in pages.entries) {
        // (Something else was asked for before: a black bar.)
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
        await tester.pump();
        await show(tester, page, dark: dark);
        expect(tester.takeException(), isNull, reason: name);
        isClear();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 9));
      }
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('$theme: a course page over another one (from the notebook) '
        'runs under the bar: clear, with the fade behind the buttons', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await show(tester, const SizedBox.expand(), dark: dark);
      final context = tester.element(find.byType(SizedBox).first);
      Navigator.of(context).push(
        CourseRoute(
          context: context,
          builder: (_) => GrammarScreen(
            cards: fixtureStages(),
            level: CefrLevel.a1,
            learner: FakeGrammarLearner(),
            onClose: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      isClear();
      final fade = tester.getRect(find.byKey(const ValueKey('bar-fade')));
      expect(fade.bottom, 844);
      // The list goes on under the bar, and has its own room at its end.
      final list = find.byType(Scrollable).first;
      expect(tester.getRect(list).bottom, 844);
      final position = tester.state<ScrollableState>(list).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump(const Duration(milliseconds: 50));
      final last = tester.getRect(find.byType(RuleGroupCard).last);
      expect(last.bottom, lessThanOrEqualTo(fade.top));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('$theme: a sheet over a page asks for the same', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await show(tester, stage(), dark: dark);
      showModalBottomSheet<void>(
        context: tester.element(find.byType(TutorStage)),
        builder: (context) => const SizedBox(height: 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      isClear();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
    });
  }

  group('the fade behind the buttons', () {
    final fade = find.byKey(const ValueKey('bar-fade'));

    testWidgets('a phone with three buttons: a short fade to the paper\'s '
        'colour over the bar, which takes no tap', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var taps = 0;
      await show(
        tester,
        ClearBars(
          paper: const Color(0xFFF4EFE6),
          child: Scaffold(
            body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
            ),
          ),
        ),
        dark: false,
      );
      expect(fade, findsOneWidget);
      final box = tester.getRect(fade);
      expect(box.bottom, 844);
      expect(box.height, 48 + ClearBars.over);
      expect(box.width, 390);
      final gradient =
          (tester.widget<DecoratedBox>(fade).decoration as BoxDecoration)
                  .gradient!
              as LinearGradient;
      expect(gradient.colors.first.a, 0);
      expect(gradient.colors.last.a, closeTo(ClearBars.strength, 0.001));
      expect(
        gradient.colors.last.withValues(alpha: 1),
        const Color(0xFFF4EFE6),
      );
      await tester.tapAt(box.center);
      expect(taps, 1);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('none over the line of the gestures, and none on an iPhone', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await show(tester, stage(), dark: false, bar: 24);
      expect(fade, findsNothing);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await show(tester, stage(), dark: false, bar: 48);
      expect(fade, findsNothing);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await show(tester, stage(), dark: true, bar: 48);
      expect(fade, findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('one place', () {
    final lib = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    test('nothing else in the app sets the bars', () {
      expect(lib.length, greaterThan(100));
      for (final file in lib) {
        if (file.path.endsWith('theme/system_bars.dart')) continue;
        final source = file.readAsStringSync();
        for (final word in [
          'SystemUiOverlayStyle',
          'SystemChrome.',
          'systemOverlayStyle',
        ]) {
          expect(source.contains(word), isFalse, reason: '${file.path}: $word');
        }
      }
    });

    test('every page of ours stands under clear bars, and the app asks for '
        'them for whatever else is shown', () {
      for (final path in [
        'lib/widgets/tutor_stage.dart',
        'lib/screens/lesson_screen.dart',
      ]) {
        final source = File(path).readAsStringSync();
        final pages = 'child: Scaffold('.allMatches(source).length;
        expect(pages, greaterThan(0), reason: path);
        expect(
          RegExp(r'ClearBars\(\s*paper: [^\n]+\n\s*child: Scaffold\(')
              .allMatches(source)
              .length,
          pages,
          reason: path,
        );
        expect('Scaffold('.allMatches(source).length, pages, reason: path);
      }
      // (Only the gallery of the pieces has a page of its own beside them.)
      expect(
        [
          for (final file in lib)
            if (file.readAsStringSync().contains('Scaffold('))
              file.path.split('lib/').last,
        ]..sort(),
        [
          'pieces/gallery/pieces_gallery.dart',
          'screens/lesson_screen.dart',
          'widgets/tutor_stage.dart',
        ],
      );
      expect(
        File('lib/main.dart').readAsStringSync(),
        contains('builder: SystemBars.wrap,'),
      );
      // So does every route of ours that covers the whole screen.
      for (final file in lib) {
        final source = file.readAsStringSync();
        if (!source.contains('extends PageRouteBuilder')) continue;
        expect(source, contains('ClearBars('), reason: file.path);
      }
    });
  });
}
