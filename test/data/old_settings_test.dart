// A setting of something the app no longer has leaves the phone (2026-12-28), and
// what the phone knows of the exercises' gestures is there from its start.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/old_settings.dart';
import 'package:german_tutor_mobile/main.dart' show readPhone;
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/widgets/exercise/shows_once.dart';

class _Phone implements ChoiceStore {
  final kept = <String, String>{};
  final removed = <String>[];
  bool broken = false;

  @override
  Future<String?> read(String key) async =>
      broken ? throw StateError('no store') : kept[key];

  @override
  Future<void> write(String key, String value) async => kept[key] = value;

  @override
  Future<void> remove(String key) async {
    removed.add(key);
    kept.remove(key);
  }
}

void main() {
  test('reading out is taken off a phone that has it, once, and nothing '
      'else', () async {
    final phone = _Phone()
      ..kept.addAll({'exercises.read_aloud': 'on', 'tutors.chosen': 'emma'});
    await clearOldSettings(phone);
    expect(phone.kept, {'tutors.chosen': 'emma'});
    await clearOldSettings(phone);
    expect(phone.removed, ['exercises.read_aloud']);
  });

  test('a phone that never had it is left alone; one whose store is broken '
      'starts all the same', () async {
    final phone = _Phone()..kept['tutors.chosen'] = 'nico';
    await clearOldSettings(phone);
    expect(phone.removed, isEmpty);
    await clearOldSettings(_Phone()..broken = true);
  });

  test('as the app starts, both are done: the gestures that have shown '
      'themselves on this phone are known, and only those', () async {
    addTearDown(() => KnownGestures.current = KnownGestures(Gesture.values));
    final phone = _Phone()
      ..kept.addAll({
        'exercises.read_aloud': 'on',
        'exercises.gestures': 'thread deck',
      });
    await readPhone(phone);
    expect(phone.kept.keys, ['exercises.gestures']);
    expect([
      for (final g in Gesture.values)
        if (KnownGestures.current.has(g)) g,
    ], unorderedEquals([Gesture.thread, Gesture.deck]));
    // What the learner finds from now on is kept there.
    KnownGestures.current.add(Gesture.endings);
    await Future<void>.delayed(Duration.zero);
    expect(phone.kept['exercises.gestures'], 'thread deck endings');
    // One whose store is broken shows them all once more.
    await readPhone(_Phone()..broken = true);
    expect(Gesture.values.any(KnownGestures.current.has), isFalse);
    // (And the app does start with it.)
    expect(
      File('lib/main.dart').readAsStringSync(),
      contains('unawaited(readPhone(DeviceChoiceStore()));'),
    );
  });
}
