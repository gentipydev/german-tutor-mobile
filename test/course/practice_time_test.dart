// The time that counts for the daily goal (the course, phase 4): while a
// page is in front and in use, not a phone left lying.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/practice_time.dart';

void main() {
  var now = DateTime(2026, 12, 17, 14);
  void pass(int seconds) => now = now.add(Duration(seconds: seconds));
  setUp(() => now = DateTime(2026, 12, 17, 14));

  test('from touch to touch; a phone left lying counts no more than a '
      'little', () {
    final clock = PracticeClock(() => now)..start();
    pass(10);
    clock.touch();
    pass(20);
    clock.touch();
    expect(clock.take(), 30);
    pass(600); // left lying
    clock.touch();
    expect(clock.take(), 45);
    pass(5);
    clock.stop();
    pass(100);
    clock
      ..touch()
      ..stop();
    expect(clock.take(), 5);
  });

  testWidgets('a page tells its seconds when it goes, and when the app '
      'leaves the foreground', (tester) async {
    final told = <int>[];
    Widget page({bool there = true}) => Directionality(
      textDirection: TextDirection.ltr,
      child: there
          ? CountsPractice(
              clock: () => now,
              onSeconds: told.add,
              child: const SizedBox.expand(),
            )
          : const SizedBox(),
    );
    await tester.pumpWidget(page());
    pass(12);
    await tester.tapAt(const Offset(50, 50));
    pass(8);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(told, [20]);
    pass(500); // in the background
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    pass(7);
    await tester.pumpWidget(page(there: false));
    await tester.pump();
    expect(told, [20, 7]);
  });
}
