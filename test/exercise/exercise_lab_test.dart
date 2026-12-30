// The exercise lab (lib/main_exercise_lab.dart): a developer's page with every
// kind of exercise, a round and its end, answered by its own hand. Not part of a
// release build.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_lab.dart';
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

/// Every Dart file of ours that [entry] reaches: through its relative imports and
/// those by the package's name, whatever they show or hide of it.
Set<String> _reached(String entry) {
  final seen = <String>{};
  void visit(String path) {
    if (!seen.add(path)) return;
    final file = File(path);
    if (!file.existsSync()) return;
    for (final match in RegExp(
      r'''^(?:import|export|part)\s+'([^']+\.dart)'[^;]*;''',
      multiLine: true,
    ).allMatches(file.readAsStringSync())) {
      const own = 'package:german_tutor_mobile/';
      final path = match[1]!;
      if (path.startsWith(own)) {
        visit(File('lib/${path.substring(own.length)}').absolute.path);
      } else if (!path.contains(':')) {
        visit(file.parent.uri.resolve(path).toFilePath());
      }
    }
  }

  visit(File(entry).absolute.path);
  return seen;
}

Future<LabControl> _open(WidgetTester tester, Map<String, String> what) async {
  useSound();
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final control = LabControl();
  addTearDown(control.dispose);
  await tester.pumpWidget(ExerciseLab(control: control));
  control.told(what);
  await tester.pump();
  return control;
}

void main() {
  test('a release build holds nothing of it', () {
    bool ofTheLab(String path) =>
        path.contains('/lib/lab/') || path.endsWith('main_exercise_lab.dart');
    expect(_reached('lib/main.dart').where(ofTheLab), isEmpty);
    expect(
      _reached('lib/main_exercise_lab.dart').where(ofTheLab).length,
      greaterThan(4),
    );
    // (It follows every import. The tutors are only reached by one with a name, or
    // that shows a part.)
    bool isEmma(String path) => path.endsWith('/lib/tutors/emma/emma.dart');
    expect(_reached('lib/main.dart').where(isEmma), hasLength(1));
  });

  testWidgets('its switches and what it opens can be tapped', (tester) async {
    final control = await _open(tester, const {});
    for (final name in const ['dark', 'scale-1.6', 'answer-wrong']) {
      await tester.tap(find.byKey(ValueKey('lab-$name')));
      await tester.pump();
    }
    expect(control.look.dark, isTrue);
    expect(control.look.scale, 1.6);
    expect(control.look.answer, LabAnswer.wrong);
    await tester.tap(find.byKey(const ValueKey('lab-answer-hand')));
    await tester.pump();
    final gap = find.byKey(const ValueKey('lab-open-gap'));
    await tester.scrollUntilVisible(gap, 200);
    await tester.tap(gap);
    await tester.pump();
    expect(control.open, 'gap');
    await frames(tester, 1200);
    final page = tester.element(find.byType(ExercisePage));
    expect(Theme.of(page).brightness, Brightness.dark);
    expect(MediaQuery.textScalerOf(page).scale(10), 16);
  });

  for (final kind in kinds) {
    for (final (how, drags) in const [
      (LabAnswer.right, false),
      (LabAnswer.wrong, false),
      (LabAnswer.unsure, false),
      (LabAnswer.right, true),
      (LabAnswer.wrong, true),
    ]) {
      testWidgets('${kind.name}, answered by the hand: ${how.name}'
          '${drags ? ', carrying what can be carried' : ''}', (tester) async {
        await _open(tester, {
          'open': kind.name,
          'answer': how.name,
          'drags': '$drags',
        });
        await frames(tester, 14000);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('The lab\'s hand'), findsNothing);
        expect(
          tester.widget<ExercisePage>(find.byType(ExercisePage)).answered,
          isTrue,
        );
      });
    }
  }

  for (final (what, stage) in const [
    ('round', 'choose'),
    ('round', 'build'),
    ('round', 'say'),
    ('mixed', 'choose'),
  ]) {
    testWidgets('a round to its end: $what at $stage', (tester) async {
      await _open(tester, {'open': what, 'answer': 'wrong', 'stage': stage});
      for (var s = 0; s < 150; s++) {
        await frames(tester, 1000);
        if (find.byType(RoundEnd).evaluate().isNotEmpty) break;
      }
      await frames(tester, 1500);
      expect(find.textContaining('The lab\'s hand'), findsNothing);
      expect(find.byType(RoundEnd), findsOneWidget);
    });
  }
}
