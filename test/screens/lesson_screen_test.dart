import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/lesson_screen.dart';
import 'package:german_tutor_mobile/screens/tutor_expression.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

/// A typical phone: 390 x 844 logical pixels.
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Widget app(
  Widget home, {
  ThemeData? theme,
  double textScale = 1,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme ?? AppTheme.light,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: home,
      ),
    ),
  );
}

void main() {
  group('golden', () {
    for (final (name, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      testWidgets('lesson screen, $name', (tester) async {
        usePhoneSize(tester);
        await tester.pumpWidget(app(const LessonScreen(), theme: theme));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(LessonScreen),
          matchesGoldenFile('goldens/lesson_$name.png'),
        );
      });
    }

    testWidgets('German glyphs in both families', (tester) async {
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      const sample = 'ä ö ü Ä Ö Ü ß ẞ – Geschäftsführerin';
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              final text = Theme.of(context).textTheme;
              return Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sample, style: text.titleLarge), // Nunito 700
                      Text(sample, style: text.bodyLarge), // Atkinson 400
                      Text(
                        sample,
                        style: text.bodyLarge!.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        sample,
                        style: text.bodyLarge!.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/glyphs.png'),
      );
    });
  });

  /// Taps the orb through every demo step, checking each one doesn't overflow.
  Future<void> expectNoOverflowInAnyStep(WidgetTester tester) async {
    for (var i = 0; i < TutorExpression.values.length; i++) {
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(TutorOrb));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tester.takeException(), isNull);
  }

  testWidgets('no overflow at 200 % text size, in every demo step', (
    tester,
  ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(app(const LessonScreen(), textScale: 2));
    await tester.pumpAndSettle();
    await expectNoOverflowInAnyStep(tester);
  });

  testWidgets(
    'no overflow at 200 % on a small phone (320 x 568), in every demo step',
    (tester) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const LessonScreen(), textScale: 2));
      await tester.pumpAndSettle();
      await expectNoOverflowInAnyStep(tester);
    },
  );

  group('orb motion', () {
    testWidgets('pulses while listening', (tester) async {
      await tester.pumpWidget(
        app(const Center(child: TutorOrb(state: OrbState.listening))),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('does not pulse with reduce motion on', (tester) async {
      await tester.pumpWidget(
        app(
          const Center(child: TutorOrb(state: OrbState.listening)),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('stops pulsing when the student stops speaking', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(const Center(child: TutorOrb(state: OrbState.listening))),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(
        app(const Center(child: TutorOrb(state: OrbState.thinking))),
      );
      await tester
          .pumpAndSettle(); // would time out if the pulse kept repeating
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets(
    'tapping the orb steps through every expression and wraps around; '
    'screen readers get the orb state as a live, tappable button',
    (tester) async {
      final handle = tester.ensureSemantics();
      usePhoneSize(tester);
      await tester.pumpWidget(app(const LessonScreen()));

      for (final step in [
        ...TutorExpression.values,
        TutorExpression.values.first,
      ]) {
        // The status line names the expression playing...
        expect(find.text(step.label), findsOneWidget);
        // ...but isn't read: screen readers hear only the orb, which follows
        // its own state.
        expect(find.bySemanticsLabel(step.label), findsNothing);
        expect(
          tester.getSemantics(find.bySemanticsLabel(step.orb.label)),
          isSemantics(
            label: step.orb.label,
            isButton: true,
            isLiveRegion: true,
            hasTapAction: true,
          ),
        );
        expect(find.bySemanticsLabel(step.orb.label), findsOneWidget);
        await tester.tap(find.byType(TutorOrb));
        await tester.pump(const Duration(seconds: 1));
      }
      handle.dispose();
    },
  );

  test('the demo shows every mood and every gesture the face has', () {
    final moods = {for (final step in TutorExpression.values) step.mood};
    final gestures = {
      for (final step in TutorExpression.values) ...step.gestures,
    };
    expect(moods, containsAll(TutorMood.values));
    expect(gestures, containsAll(TutorGesture.values));
  });

  testWidgets('lip-sync steps drive the face, other steps hand it back', (
    tester,
  ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(app(const LessonScreen()));
    final lipSync = tester
        .widget<TutorCharacter>(find.byType(TutorCharacter))
        .lipSync!;

    Future<void> goTo(TutorExpression step) async {
      while (find.text(step.label).evaluate().isEmpty) {
        await tester.tap(find.byType(TutorOrb));
        await tester.pump();
      }
    }

    await goTo(TutorExpression.loudness);
    final levels = <double>{};
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 33));
      levels.add(lipSync.level);
    }
    expect(lipSync.viseme, TutorViseme.open);
    expect(levels.length, greaterThan(5)); // the mouth moves

    await goTo(TutorExpression.roundedMouth);
    expect(lipSync.viseme, TutorViseme.round);
    expect(lipSync.held, isTrue);

    await goTo(TutorExpression.neutral);
    expect(lipSync.viseme, TutorViseme.rest);
    expect(lipSync.level, 0);
  });

  testWidgets(
    'each step sends the face its gestures; Greeting greets with its own mood',
    (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(const LessonScreen()));
      final face = tester.widget<TutorCharacter>(find.byType(TutorCharacter));
      final received = <TutorGesture>[];
      final subscription = face.gestures!.listen(received.add);
      addTearDown(subscription.cancel);

      final sent = <TutorExpression, List<TutorGesture>>{};
      for (final step in [
        ...TutorExpression.values.skip(1),
        TutorExpression.values.first,
      ]) {
        received.clear();
        await tester.tap(find.byType(TutorOrb));
        await tester.pump();
        expect(find.text(step.label), findsOneWidget);
        sent[step] = [...received];
      }

      for (final step in TutorExpression.values) {
        expect(sent[step], step.gestures, reason: step.label);
      }
      expect(TutorExpression.greeting.mood, TutorMood.greeting);
      expect(TutorExpression.greeting.talking, isFalse);
      expect(sent[TutorExpression.greeting], isEmpty);
    },
  );

  testWidgets('auto-advance steps through the expressions on its own', (
    tester,
  ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      app(const LessonScreen(autoAdvance: Duration(seconds: 3))),
    );
    for (final step in TutorExpression.values.take(3)) {
      expect(find.text(step.label), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    }
  });

  testWidgets('every step can be the first one (no MediaQuery in initState)', (
    tester,
  ) async {
    for (final step in TutorExpression.values) {
      await tester.pumpWidget(app(LessonScreen(initialStep: step)));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: step.name);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
