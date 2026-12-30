import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// How much of [text] is to be seen while a page changes: 1 when it stands
/// there, 0 when it has faded out, or isn't there at all.
double howVisible(WidgetTester tester, String text) {
  final found = find.text(text).evaluate();
  if (found.isEmpty) return 0;
  var seen = 1.0;
  found.first.visitAncestorElements((above) {
    if (above.widget case final FadeTransition fade) {
      seen *= fade.opacity.value;
    }
    return true;
  });
  return seen;
}

/// For half a second: [before] goes, and only then [after] comes, so the two
/// never lie on each other.
Future<void> expectOneAfterTheOther(
  WidgetTester tester, {
  required String before,
  required String after,
}) async {
  var half = false;
  for (var ms = 0; ms < 500; ms += 20) {
    final (goes, comes) = (
      howVisible(tester, before),
      howVisible(tester, after),
    );
    expect(
      goes < 0.01 || comes < 0.01,
      isTrue,
      reason: '$ms ms: $goes, $comes',
    );
    half = half || (comes > 0.01 && comes < 0.99);
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(half, isTrue, reason: 'it has to fade in');
  expect((howVisible(tester, before), howVisible(tester, after)), (0, 1));
}
