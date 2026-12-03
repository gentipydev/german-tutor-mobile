import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_palette.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';

const _short = 'Klasse!';
const _long =
    'Wunderbar… jetzt habe ich ein gutes Bild von dir und passe mich '
    'deinem Lernstil an. Dann können wir gerne loslegen!';

/// A bubble holding [text], given [width] of room, centred at the top of a
/// phone-sized view.
Future<void> _bubble(
  WidgetTester tester,
  String text, {
  double width = 300,
  Animation<double> shown = kAlwaysCompleteAnimation,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = const Size(440, 956) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: Material(
        type: MaterialType.transparency,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: SpeechBubble(
                shown: shown,
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  textWidthBasis: TextWidthBasis.longestLine,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // A new theme eases in.
  await tester.pump(const Duration(milliseconds: 500));
}

final _box = find.descendant(
  of: find.byType(SpeechBubble),
  matching: find.byType(DecoratedBox),
);

ShapeDecoration _decoration(WidgetTester tester) =>
    tester.widget<DecoratedBox>(_box).decoration as ShapeDecoration;

void main() {
  testWidgets('it hugs a short line and wraps a long one within its room', (
    tester,
  ) async {
    await _bubble(tester, _short);
    final short = tester.getRect(_box);
    final words = tester.getRect(find.text(_short));
    const pad = SpeechBubble.padding;
    expect(short.width, moreOrLessEquals(words.width + pad.horizontal));
    expect(short.width, lessThan(150));
    expect(short.center.dx, moreOrLessEquals(220)); // centred under him
    // Its words sit under the tail.
    expect(
      words.top - short.top,
      moreOrLessEquals(SpeechBubble.tailHeight + pad.top),
    );

    await _bubble(tester, _long);
    final long = tester.getRect(_box);
    expect(long.width, lessThanOrEqualTo(300));
    expect(long.width, greaterThan(250));
    expect(tester.getSize(find.text(_long)).height, greaterThan(60)); // wraps
  });

  testWidgets('its tail points up from the middle of its top edge', (
    tester,
  ) async {
    await _bubble(tester, _short);
    final rect = Offset.zero & tester.getSize(_box);
    final path = _decoration(tester).shape.getOuterPath(rect);
    final top = rect.top + SpeechBubble.tailHeight;
    // The tip is the top of the bubble, at its middle.
    expect(path.getBounds().top, moreOrLessEquals(rect.top));
    expect(path.contains(Offset(rect.center.dx, rect.top + 1)), isTrue);
    // Beside the tail, above the box's edge, there's nothing.
    expect(path.contains(Offset(rect.center.dx - 14, top - 1)), isFalse);
    expect(path.contains(Offset(rect.center.dx + 14, top - 1)), isFalse);
    expect(path.contains(Offset(rect.left + 20, top + 1)), isTrue);
    // Rounded corners.
    expect(path.contains(Offset(rect.left + 1, top + 1)), isFalse);
    expect(path.contains(Offset(rect.right - 1, rect.bottom - 1)), isFalse);
  });

  testWidgets('shown 0 → 1: it fades in and grows from 0.97 at its tail', (
    tester,
  ) async {
    final shown = AnimationController(vsync: const TestVSync());
    addTearDown(shown.dispose);
    await _bubble(tester, _short, shown: shown);
    double opacity() => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(SpeechBubble),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    final whole = tester.getRect(find.byType(SpeechBubble));

    expect(opacity(), 0);
    var drawn = tester.getRect(_box);
    expect(drawn.width, moreOrLessEquals(whole.width * 0.97, epsilon: 0.01));
    // Its tail stays where it is: it grows from there.
    expect(drawn.top, moreOrLessEquals(whole.top));
    expect(drawn.center.dx, moreOrLessEquals(whole.center.dx));

    shown.value = 0.5;
    await tester.pump();
    expect(opacity(), 0.5);
    drawn = tester.getRect(_box);
    expect(drawn.width, moreOrLessEquals(whole.width * 0.985, epsilon: 0.01));

    shown.value = 1;
    await tester.pump();
    expect(opacity(), 1);
    expect(tester.getRect(_box), whole);
  });

  testWidgets('white on the light page, a lifted surface in dark mode, a '
      'faint shadow and no edge', (tester) async {
    await _bubble(tester, _short);
    var decoration = _decoration(tester);
    expect(decoration.color, AppPalette.lightSurfaceLowest);
    expect(decoration.color, const Color(0xFFFFFFFF));
    expect(decoration.shadows, isNotEmpty);
    for (final shadow in decoration.shadows!) {
      expect(shadow.color.a, lessThan(0.1));
    }

    await _bubble(tester, _short, theme: AppTheme.dark);
    decoration = _decoration(tester);
    expect(decoration.color, AppPalette.darkSurfaceHigh);
  });
}
