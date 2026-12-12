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
  testWidgets('every dot keeps the same room, whatever its mark: the row '
      'never moves', (tester) async {
    await _row(tester, const [StepMark.current, StepMark.waiting]);
    await tester.pumpAndSettle();
    final room = [
      for (var i = 0; i < 2; i++)
        tester.getRect(find.byType(ProgressDot).at(i)),
    ];
    final row = tester.getRect(find.byType(ProgressDots));
    await _row(tester, const [StepMark.done, StepMark.current]);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      expect(tester.getRect(find.byType(ProgressDot).at(i)), room[i]);
    }
    expect(tester.getRect(find.byType(ProgressDots)), row);
    expect(row.width, ProgressDot.width + ProgressDot.step);
  });

  testWidgets('the step asked now is a pill; the others are dots', (
    tester,
  ) async {
    await _row(tester, const [
      StepMark.done,
      StepMark.current,
      StepMark.waiting,
    ]);
    await tester.pumpAndSettle();
    expect(_shape(tester, 0).width, ProgressDot.size);
    expect(_shape(tester, 1).width, closeTo(ProgressDot.pill, 0.01));
    expect(_shape(tester, 2).width, ProgressDot.size);
    // Centred in their room.
    for (var i = 0; i < 3; i++) {
      expect(
        _shape(tester, i).center.dx,
        closeTo(tester.getCenter(find.byType(ProgressDot).at(i)).dx, 0.01),
      );
    }
  });

  testWidgets('answered, a step pops as it fills; with reduce motion it '
      'changes at once', (tester) async {
    await _row(tester, const [StepMark.current]);
    await tester.pumpAndSettle();
    await _row(tester, const [StepMark.done]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final popping = tester.widget<ScaleTransition>(
      find.descendant(
        of: find.byType(ProgressDot),
        matching: find.byType(ScaleTransition),
      ),
    );
    expect(popping.scale.value, greaterThan(1.1));
    await tester.pumpAndSettle();
    expect(_shape(tester, 0).width, ProgressDot.size);

    await _row(tester, const [StepMark.current], reduceMotion: true);
    await tester.pumpAndSettle();
    await _row(tester, const [StepMark.done], reduceMotion: true);
    await tester.pump();
    expect(_shape(tester, 0).width, ProgressDot.size);
    final still = tester.widget<ScaleTransition>(
      find.descendant(
        of: find.byType(ProgressDot),
        matching: find.byType(ScaleTransition),
      ),
    );
    expect(still.scale.value, 1);
  });
}
