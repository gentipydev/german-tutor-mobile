import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/page_switch.dart';

const _a = Text('A', key: ValueKey('a'), textDirection: TextDirection.ltr);
const _b = Text('B', key: ValueKey('b'), textDirection: TextDirection.ltr);
const _c = Text('C', key: ValueKey('c'), textDirection: TextDirection.ltr);

double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find
          .descendant(
            of: find.byType(PageSwitch),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

Future<void> _show(
  WidgetTester tester,
  Widget page, {
  bool handOver = false,
  bool reduceMotion = false,
}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: PageSwitch(handOver: handOver, child: page),
  ),
);

void main() {
  testWidgets('a page handed over takes the old one\'s place in the same '
      'frame, without a fade', (tester) async {
    await _show(tester, _a);
    await _show(tester, _b, handOver: true);
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    expect(_opacity(tester), 1);
  });

  testWidgets('otherwise the old page fades out, then the new one fades in: '
      'never both at once', (tester) async {
    await _show(tester, _a);
    await _show(tester, _b);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsNothing);
    expect(_opacity(tester), inExclusiveRange(0.0, 1.0));

    await tester.pump(const Duration(milliseconds: 150)); // out at 250 ms
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    expect(_opacity(tester), lessThan(0.05));
    await tester.pump(const Duration(milliseconds: 175));
    expect(_opacity(tester), inExclusiveRange(0.0, 1.0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_opacity(tester), 1);
  });

  testWidgets('a page that comes while the old one fades out waits; only the '
      'newest comes in', (tester) async {
    await _show(tester, _a);
    await _show(tester, _b);
    await tester.pump(const Duration(milliseconds: 100));
    await _show(tester, _c);
    expect(find.text('A'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsNothing);
    expect(find.text('C'), findsOneWidget);
  });

  testWidgets('the same page just updates', (tester) async {
    await _show(tester, const Text('A', textDirection: TextDirection.ltr));
    await _show(tester, const Text('A2', textDirection: TextDirection.ltr));
    expect(find.text('A2'), findsOneWidget);
    expect(_opacity(tester), 1);
  });

  testWidgets('with reduce motion the pages swap at once', (tester) async {
    await _show(tester, _a, reduceMotion: true);
    await _show(tester, _b, reduceMotion: true);
    await tester.pump();
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    expect(_opacity(tester), 1);
  });
}
