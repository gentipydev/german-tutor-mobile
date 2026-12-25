import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/call_button.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: page!,
  ),
  home: Material(child: Center(child: child)),
);

/// A call's round buttons (2026-12-25): "Hilfe" and "Beenden" beside the orb,
/// the microphone's switch at the top.
void main() {
  final haptics = <Object?>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        });
  });

  testWidgets('"Beenden": a tap anywhere on the circle or its word ends the '
      'call, with a light tap', (tester) async {
    var ends = 0;
    await tester.pumpWidget(_app(CallButton.end(onPressed: () => ends++)));
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.tap(find.text('Beenden'));
    expect(ends, 2);
    expect(haptics, hasLength(2));
    // As large as a thumb needs it.
    final size = tester.getSize(find.byType(CallButton));
    expect(size.width, greaterThanOrEqualTo(OrbSize.minTapTarget));
    expect(size.height, greaterThanOrEqualTo(OrbSize.minTapTarget));
  });

  testWidgets('it gives under the finger', (tester) async {
    await tester.pumpWidget(_app(CallButton.end(onPressed: () {})));
    double scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
    final finger = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.call_end_rounded)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(scale(), OrbSize.pressedScale);
    await finger.up();
    await tester.pump();
    expect(scale(), 1);
  });

  testWidgets('both words are as large as each other, at any text size, and '
      'fit beside the page\'s edge', (tester) async {
    for (final scale in const [1.0, 1.3, 2.0, 3.1]) {
      await tester.pumpWidget(
        _app(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CheatSheetButton(onPressed: () {}),
              CallButton.end(onPressed: () {}),
            ],
          ),
          textScale: scale,
        ),
      );
      final help = tester.getRect(find.text('Hilfe'));
      final end = tester.getRect(find.text('Beenden'));
      expect(help.height, moreOrLessEquals(end.height), reason: '$scale');
      expect(help.top, end.top);
      const room = CallButton.edge * 2 + CallButton.size;
      expect(end.width, lessThan(room), reason: '$scale');
    }
  });

  testWidgets('a screen reader says in German what they do; for A0–A1 in '
      'English too', (tester) async {
    final handle = tester.ensureSemantics();
    for (final help in const [false, true]) {
      for (final (button, de, en) in [
        (
          CallButton.end(onPressed: () {}, help: help) as Widget,
          'Gespräch beenden',
          ', end the conversation',
        ),
        (CheatSheetButton(onPressed: () {}, help: help), 'Hilfe', ', Help'),
        (
          MicSwitch(off: false, onPressed: () {}, help: help),
          'Mikrofon ausschalten',
          ', turn the microphone off',
        ),
        (
          MicSwitch(off: true, onPressed: () {}, help: help),
          'Mikrofon einschalten',
          ', turn the microphone on',
        ),
      ]) {
        await tester.pumpWidget(_app(button));
        final node = tester.getSemantics(
          find.bySemanticsLabel(help ? '$de$en' : de),
        );
        expect(
          node,
          matchesSemantics(
            label: help ? '$de$en' : de,
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(
          '${node.getSemanticsData().attributedLabel.attributes.first}',
          contains('de'),
        );
      }
    }
    handle.dispose();
  });

  testWidgets('the microphone\'s switch has the menu button\'s size, and is '
      'filled as the orb is when it is off', (tester) async {
    var taps = 0;
    Color? fill() =>
        (tester
                    .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                    .decoration!
                as BoxDecoration)
            .color;
    for (final off in const [false, true]) {
      await tester.pumpWidget(
        _app(MicSwitch(off: off, onPressed: () => taps++)),
      );
      expect(
        tester.getSize(find.byType(AnimatedContainer)),
        const Size.square(HubButton.size),
      );
      expect(
        tester.getSize(find.byType(MicSwitch)),
        const Size.square(OrbSize.minTapTarget),
      );
      expect(
        find.byIcon(off ? Icons.mic_off_rounded : Icons.mic_rounded),
        findsOneWidget,
      );
      final context = tester.element(find.byType(MicSwitch));
      final muted = TutorOrb.colorsFor(
        OrbState.muted,
        Theme.of(context).colorScheme,
        Theme.of(context).extension()!,
      );
      expect(fill() == muted.fill, off);
      await tester.tap(find.byType(MicSwitch));
    }
    expect(taps, 2);
  });
}
