import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';

/// A chip in a row of two, so a chip that grew would push the other.
Future<void> _chips(
  WidgetTester tester, {
  required bool selected,
  VoidCallback? onPressed,
  bool reduceMotion = false,
  ThemeData? theme,
}) => tester.pumpWidget(
  MaterialApp(
    theme: theme ?? AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: Wrap(
          children: [
            AnswerChip(
              lead: 'B1',
              text: 'Alltag & Gespräche',
              exclusive: true,
              selected: selected,
              onPressed: onPressed ?? () {},
            ),
            AnswerChip(text: 'Reisen', selected: false, onPressed: () {}),
          ],
        ),
      ),
    ),
  ),
);

final _b1 = find.byWidgetPredicate(
  (w) => w is AnswerChip && w.label == 'B1 · Alltag & Gespräche',
);
final _reisen = find.byWidgetPredicate(
  (w) => w is AnswerChip && w.label == 'Reisen',
);

void main() {
  testWidgets('picking it changes how it looks, never its size: the others '
      'stay where they are', (tester) async {
    await _chips(tester, selected: false);
    final size = tester.getSize(_b1);
    final other = tester.getRect(_reisen);
    await _chips(tester, selected: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(_b1), size);
    expect(tester.getRect(_reisen), other);
  });

  testWidgets('it takes taps on its margin too: about 44 pt to a finger', (
    tester,
  ) async {
    var taps = 0;
    await _chips(tester, selected: false, onPressed: () => taps++);
    final chip = tester.getRect(_b1);
    expect(chip.height, greaterThanOrEqualTo(AnswerChip.height + 2 * 4));
    await tester.tapAt(chip.topCenter + const Offset(0, 1));
    expect(taps, 1);
  });

  testWidgets('pressed, it dips a little; with reduce motion it changes at '
      'once', (tester) async {
    await _chips(tester, selected: false);
    final gesture = await tester.startGesture(tester.getCenter(_b1));
    await tester.pump(const Duration(milliseconds: 200));
    final scale = tester.widget<AnimatedScale>(
      find.descendant(of: _b1, matching: find.byType(AnimatedScale)),
    );
    expect(scale.scale, lessThan(1));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));

    await _chips(tester, selected: true, reduceMotion: true);
    final container = tester.widget<AnimatedContainer>(
      find.descendant(of: _b1, matching: find.byType(AnimatedContainer)),
    );
    expect(container.duration, Duration.zero);
  });

  testWidgets('flat: no elevation and no shadow, in light and dark', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await _chips(tester, selected: true, theme: theme);
      expect(
        find.descendant(of: _b1, matching: find.byType(PhysicalModel)),
        findsNothing,
      );
      expect(
        find.descendant(of: _b1, matching: find.byType(Material)),
        findsNothing,
      );
      final decoration =
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: _b1,
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as ShapeDecoration;
      expect(decoration.shadows, isNull);
    }
  });

  testWidgets('screen readers hear a radio-like button, in German, with its '
      'state', (tester) async {
    final handle = tester.ensureSemantics();
    await _chips(tester, selected: true);
    expect(
      tester.getSemantics(_b1),
      isSemantics(
        label: 'B1 · Alltag & Gespräche',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });
}
