import 'package:flutter_test/flutter_test.dart';

/// A finger on [at] that goes [by] in steps, one a frame.
Future<TestGesture> carry(WidgetTester tester, Offset at, Offset by) async {
  final finger = await tester.startGesture(at);
  await tester.pump();
  await move(tester, finger, by);
  return finger;
}

Future<void> move(WidgetTester tester, TestGesture finger, Offset by) async {
  const steps = 12;
  for (var i = 0; i < steps; i++) {
    await finger.moveBy(by / steps.toDouble());
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// It stays there a moment, so that it isn't thrown, and lets go.
Future<void> letGo(WidgetTester tester, TestGesture finger) async {
  await tester.pump(const Duration(milliseconds: 120));
  await finger.up();
  await tester.pump();
}
