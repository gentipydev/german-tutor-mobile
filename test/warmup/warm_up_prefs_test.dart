import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/warmup/level_warm_up.dart';
import 'package:german_tutor_mobile/warmup/warm_up_prefs.dart';

/// The device's store, in memory.
class MemoryStore implements ChoiceStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// A store that always fails, as a missing plugin does in a test.
class _BrokenStore implements ChoiceStore {
  @override
  Future<String?> read(String key) => throw StateError('no store');

  @override
  Future<void> write(String key, String value) => throw StateError('no store');
}

void main() {
  test('nothing chosen: the level decides', () async {
    final prefs = WarmUpPrefs(ownerId: 'mia', store: MemoryStore());
    await prefs.load();
    expect(prefs.choice, isNull);
    for (final level in CefrLevel.values) {
      expect(
        prefs.isOn(byDefault: LevelWarmUp.onFor(level)),
        level.index <= CefrLevel.b1.index,
      );
    }
    expect(prefs.calls, 0);
  });

  test('a choice is kept, whatever the level, until "Automatisch"', () async {
    final store = MemoryStore();
    final prefs = WarmUpPrefs(ownerId: 'mia', store: store);
    await prefs.load();
    await prefs.choose(false);
    expect(prefs.isOn(byDefault: true), isFalse);

    // The next run reads it back.
    final again = WarmUpPrefs(ownerId: 'mia', store: store);
    await again.load();
    expect(again.choice, isFalse);
    expect(again.isOn(byDefault: LevelWarmUp.onFor(CefrLevel.a0)), isFalse);

    await again.choose(true);
    final third = WarmUpPrefs(ownerId: 'mia', store: store);
    await third.load();
    expect(third.isOn(byDefault: LevelWarmUp.onFor(CefrLevel.c1)), isTrue);

    await third.choose(null);
    final fourth = WarmUpPrefs(ownerId: 'mia', store: store);
    await fourth.load();
    expect(fourth.choice, isNull);
  });

  test('each learner has their own', () async {
    final store = MemoryStore();
    final mia = WarmUpPrefs(ownerId: 'mia', store: store);
    await mia.load();
    await mia.choose(false);
    await mia.countCall();
    final jan = WarmUpPrefs(ownerId: 'jan', store: store);
    await jan.load();
    expect(jan.choice, isNull);
    expect(jan.calls, 0);
  });

  test('calls are counted and kept', () async {
    final store = MemoryStore();
    final prefs = WarmUpPrefs(ownerId: 'mia', store: store);
    await prefs.load();
    for (var i = 0; i < 3; i++) {
      await prefs.countCall();
    }
    expect(prefs.calls, 3);
    final again = WarmUpPrefs(ownerId: 'mia', store: store);
    await again.load();
    expect(again.calls, 3);
  });

  test('the start lines take turns, also from one run to the next', () async {
    final store = MemoryStore();
    final prefs = WarmUpPrefs(ownerId: 'mia', store: store);
    await prefs.load();
    expect([for (var i = 0; i < 3; i++) prefs.nextStart(2)], [0, 1, 0]);
    await Future<void>.delayed(Duration.zero);
    final again = WarmUpPrefs(ownerId: 'mia', store: store);
    await again.load();
    expect(again.nextStart(2), 1);
  });

  test('the first sentence picked, by level', () async {
    final store = MemoryStore();
    final prefs = WarmUpPrefs(ownerId: 'mia', store: store);
    await prefs.load();
    expect(prefs.firstLineAt(CefrLevel.a1), isNull);
    await prefs.pickFirstLine(CefrLevel.a1, 2);
    await prefs.pickFirstLine(CefrLevel.a2, 0);
    final again = WarmUpPrefs(ownerId: 'mia', store: store);
    await again.load();
    expect(again.firstLineAt(CefrLevel.a1), 2);
    expect(again.firstLineAt(CefrLevel.a2), 0);
    expect(again.firstLineAt(CefrLevel.a0), isNull);
  });

  test('a store that fails keeps the values for the run', () async {
    final prefs = WarmUpPrefs(ownerId: 'mia', store: _BrokenStore());
    await prefs.load();
    expect(prefs.choice, isNull);
    await prefs.choose(false);
    await prefs.countCall();
    expect(prefs.choice, isFalse);
    expect(prefs.calls, 1);
    expect(prefs.nextStart(2), 0);
    expect(prefs.nextStart(2), 1);
  });

  test('changes are told to whoever listens', () async {
    final prefs = WarmUpPrefs(ownerId: 'mia', store: MemoryStore());
    await prefs.load();
    var told = 0;
    prefs.addListener(() => told++);
    await prefs.choose(true);
    await prefs.choose(true); // the same: nothing new
    await prefs.countCall();
    expect(told, 2);
    prefs.dispose();
  });
}
