import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';

Future<void> _row(
  WidgetTester tester,
  List<StepMark> marks, {
  bool reduceMotion = false,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: Center(child: ProgressDots(marks: marks)),
    ),
  ),
);

/// The drawn shape of dot [i]: its decoration's box.
Rect _shape(WidgetTester tester, int i) => tester.getRect(
  find
      .descendant(
        of: find.byType(ProgressDot).at(i),
        matching: find.byType(AnimatedContainer),
      )
      .first,
);

void main() {
  testWidgets('the step asked now is a pill, the others dots, all the same '
      'distance apart; none has an outline', (tester) async {
    await _row(tester, const [
      StepMark.done,
      StepMark.current,
      StepMark.waiting,
      StepMark.waiting,
    ]);
    await tester.pumpAndSettle();
    expect(_shape(tester, 0).width, ProgressDot.size);
    expect(_shape(tester, 1).width, closeTo(ProgressDot.pill, 0.01));
    expect(_shape(tester, 2).width, ProgressDot.size);
    for (var i = 0; i < 3; i++) {
      expect(
        _shape(tester, i + 1).left - _shape(tester, i).right,
        closeTo(ProgressDots.gap, 0.01),
      );
    }
    for (final shape in tester.widgetList<AnimatedContainer>(
      find.descendant(
        of: find.byType(ProgressDots),
        matching: find.byType(AnimatedContainer),
      ),
    )) {
      expect((shape.decoration! as BoxDecoration).border, isNull);
    }
    // How far the learner is shows in how full they are.
    expect(
      ProgressDot.fullness(StepMark.waiting),
      lessThan(ProgressDot.fullness(StepMark.done)),
    );
    expect(
      ProgressDot.fullness(StepMark.done),
      lessThan(ProgressDot.fullness(StepMark.current)),
    );
  });

  testWidgets('on to the next step, the pill slides: one draws in as the '
      'next stretches out, the row keeps its width, the others stay', (
    tester,
  ) async {
    await _row(tester, const [
      StepMark.done,
      StepMark.current,
      StepMark.waiting,
      StepMark.waiting,
    ]);
    await tester.pumpAndSettle();
    final row = tester.getRect(find.byType(ProgressDots));
    final first = _shape(tester, 0), last = _shape(tester, 3);
    await _row(tester, const [
      StepMark.done,
      StepMark.done,
      StepMark.current,
      StepMark.waiting,
    ]);
    var between = false;
    for (var t = 0; t < 600; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = tester.getRect(find.byType(ProgressDots));
      expect(now.left, closeTo(row.left, 0.01), reason: 'at $t ms');
      expect(now.width, closeTo(row.width, 0.01), reason: 'at $t ms');
      expect(_shape(tester, 0).center.dx, closeTo(first.center.dx, 0.01));
      expect(_shape(tester, 3).center.dx, closeTo(last.center.dx, 0.01));
      final a = _shape(tester, 1).width, b = _shape(tester, 2).width;
      expect(a + b, closeTo(ProgressDot.size + ProgressDot.pill, 0.01));
      // Never past either end: no bounce.
      for (final w in [a, b]) {
        expect(
          w,
          inInclusiveRange(ProgressDot.size - 0.01, ProgressDot.pill + 0.01),
        );
      }
      between = between || (a > 9 && a < 16);
    }
    expect(between, isTrue, reason: 'it moved, it did not jump');
    expect(_shape(tester, 1).width, closeTo(ProgressDot.size, 0.01));
    expect(_shape(tester, 2).width, closeTo(ProgressDot.pill, 0.01));
  });

  testWidgets('with reduce motion it changes at once', (tester) async {
    await _row(tester, const [StepMark.current], reduceMotion: true);
    await tester.pumpAndSettle();
    await _row(tester, const [StepMark.done], reduceMotion: true);
    await tester.pump();
    expect(_shape(tester, 0).width, ProgressDot.size);
  });
}
