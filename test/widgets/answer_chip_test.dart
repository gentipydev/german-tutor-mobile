import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
  String? hint,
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
              hint: hint,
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

  testWidgets('with English: a second line under the German, smaller and '
      'quieter; picking it still never changes its size; screen readers hear '
      'both, each in its language', (tester) async {
    const english = 'Daily life & conversations';
    await _chips(tester, selected: false);
    final plain = tester.getSize(_b1);
    await _chips(tester, selected: false, hint: english);
    // Its padding eases in (this chip got its English while up).
    await tester.pump(const Duration(milliseconds: 300));
    final size = tester.getSize(_b1);
    expect(size.height, greaterThan(plain.height));
    final texts = find.descendant(of: _b1, matching: find.byType(RichText));
    expect(texts, findsNWidgets(2));
    final german = tester.renderObject<RenderParagraph>(texts.at(0));
    final hint = tester.renderObject<RenderParagraph>(texts.at(1));
    expect(hint.text.toPlainText(), english);
    expect(
      tester.getTopLeft(texts.at(1)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(texts.at(0)).dy),
    );
    expect(hint.text.style!.fontSize, lessThan(german.text.style!.fontSize!));
    final other = tester.getRect(_reisen);
    await _chips(tester, selected: true, hint: english);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(_b1), size);
    expect(tester.getRect(_reisen), other);

    final handle = tester.ensureSemantics();
    final label = tester.getSemantics(_b1).attributedLabel;
    expect(label.string, 'B1 · Alltag & Gespräche, $english');
    final locales = [
      for (final a in label.attributes) (a as LocaleStringAttribute).locale,
    ];
    expect(locales, [const Locale('de'), const Locale('en')]);
    handle.dispose();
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

  testWidgets('a pick of several carries a check on its corner, taking no '
      'room; a pick of one has none', (tester) async {
    Future<void> show({required bool several, required bool picked}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Center(
                child: AnswerChip(
                  text: 'Reisen',
                  exclusive: !several,
                  selected: picked,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        );
    final chip = find.byType(AnswerChip);
    double check() {
      final checks = find.descendant(
        of: chip,
        matching: find.byWidgetPredicate(
          (w) => w is ScaleTransition && w.child is SizedBox,
        ),
      );
      if (checks.evaluate().isEmpty) return -1;
      return tester.widget<ScaleTransition>(checks).scale.value;
    }

    await show(several: true, picked: false);
    final size = tester.getSize(chip);
    expect(check(), 0);
    await show(several: true, picked: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(check(), closeTo(1, 0.01));
    expect(tester.getSize(chip), size);
    await show(several: true, picked: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(check(), 0);

    await show(several: false, picked: true);
    await tester.pump(const Duration(milliseconds: 400));
    expect(check(), -1, reason: 'one answer: no check');
  });

  testWidgets('a tap is felt: a light tick', (tester) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    var taps = 0;
    await _chips(tester, selected: false, onPressed: () => taps++);
    await tester.tap(_b1);
    expect(taps, 1);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('picked, its tint spreads out from the finger', (tester) async {
    var selected = false;
    final boundary = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: StatefulBuilder(
                builder: (context, setState) => AnswerChip(
                  text: 'Leben & Alltag, Reisen',
                  selected: selected,
                  onPressed: () => setState(() => selected = true),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final chip = find.byType(AnswerChip);
    final rect = tester.getRect(chip);
    // Down near its left end.
    await tester.tapAt(rect.centerLeft + const Offset(16, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // How red a pixel of the pill is, near its left and right ends (the
    // tint is the accent blue: tinted, a pixel is less red).
    Future<(int, int)> reds() async {
      final image = (await tester.runAsync(
        () => tester
            .renderObject<RenderRepaintBoundary>(find.byKey(boundary))
            .toImage(),
      ))!;
      final data = (await tester.runAsync(
        () => image.toByteData(format: ImageByteFormat.rawRgba),
      ))!;
      int red(double x) {
        final px = (image.height ~/ 2) * image.width + x.round();
        return data.getUint8(px * 4);
      }

      final m = AnswerChip.margin;
      final result = (red(m + 7), red(image.width - m - 7));
      image.dispose();
      return result;
    }

    final (left, right) = await reds();
    expect(left, lessThan(right - 6), reason: 'tinted under the finger first');
    await tester.pump(const Duration(milliseconds: 400));
    final (leftAfter, rightAfter) = await reds();
    expect((leftAfter - rightAfter).abs(), lessThanOrEqualTo(2));
    expect(rightAfter, lessThan(right - 6), reason: 'then all of it');
  });
}
