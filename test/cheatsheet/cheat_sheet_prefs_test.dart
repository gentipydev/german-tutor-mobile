import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_prefs.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';

/// The device's store, in memory.
class MemoryStore implements ChoiceStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

/// A store that always fails, as a missing plugin does in a test.
class _BrokenStore implements ChoiceStore {
  @override
  Future<String?> read(String key) => throw StateError('no store');

  @override
  Future<void> write(String key, String value) => throw StateError('no store');

  @override
  Future<void> remove(String key) => throw StateError('no store');
}

// What the device keeps about a learner's Spickzettel. These were the
// warm-up's prefs (2026-12-16); the calls counted for "So geht's" and the
// start lines' turns went with the warm-up (2026-12-17), and their tests.
void main() {
  test('nothing chosen: the level decides', () async {
    final prefs = CheatSheetPrefs(ownerId: 'mia', store: MemoryStore());
    await prefs.load();
    expect(prefs.choice, isNull);
    for (final level in CefrLevel.values) {
      expect(
        prefs.isOn(byDefault: LevelCheatSheet.onFor(level)),
        level.index <= CefrLevel.b1.index,
      );
    }
  });

  test('a choice is kept, whatever the level, until "Automatisch"', () async {
    final store = MemoryStore();
    final prefs = CheatSheetPrefs(ownerId: 'mia', store: store);
    await prefs.load();
    await prefs.choose(false);
    expect(prefs.isOn(byDefault: true), isFalse);

    // The next run reads it back.
    final again = CheatSheetPrefs(ownerId: 'mia', store: store);
    await again.load();
    expect(again.choice, isFalse);
    expect(again.isOn(byDefault: LevelCheatSheet.onFor(CefrLevel.a0)), isFalse);

    await again.choose(true);
    final third = CheatSheetPrefs(ownerId: 'mia', store: store);
    await third.load();
    expect(third.isOn(byDefault: LevelCheatSheet.onFor(CefrLevel.c1)), isTrue);

    await third.choose(null);
    final fourth = CheatSheetPrefs(ownerId: 'mia', store: store);
    await fourth.load();
    expect(fourth.choice, isNull);
  });

  test('what the warm-up\'s setting kept on the device holds for the '
      'Spickzettel: off stays off, on stays on', () async {
    // "Aufwärmen vor Gesprächen" wrote `warmup.<id>.on`; the Spickzettel
    // showed only while it was on. The same key is read, so nobody's
    // choice changes with the app's update.
    final store = MemoryStore()
      ..values['warmup.mia.on'] = 'off'
      ..values['warmup.jan.on'] = 'on'
      ..values['warmup.eva.on'] = 'auto';
    final mia = CheatSheetPrefs(ownerId: 'mia', store: store);
    final jan = CheatSheetPrefs(ownerId: 'jan', store: store);
    final eva = CheatSheetPrefs(ownerId: 'eva', store: store);
    await Future.wait([mia.load(), jan.load(), eva.load()]);
    expect(mia.isOn(byDefault: true), isFalse);
    expect(jan.isOn(byDefault: false), isTrue);
    expect(eva.choice, isNull);
    // And a new choice goes to the same place.
    await eva.choose(false);
    expect(store.values['warmup.eva.on'], 'off');
    expect(CheatSheetPrefs.keyOf('eva', 'on'), 'warmup.eva.on');
  });

  test('each learner has their own', () async {
    final store = MemoryStore();
    final mia = CheatSheetPrefs(ownerId: 'mia', store: store);
    await mia.load();
    await mia.choose(false);
    final jan = CheatSheetPrefs(ownerId: 'jan', store: store);
    await jan.load();
    expect(jan.choice, isNull);
  });

  test('the first sentence picked on the warm-up\'s page, by level, is '
      'still read', () async {
    final store = MemoryStore()
      ..values['warmup.mia.first.A1'] = '2'
      ..values['warmup.mia.first.A2'] = '0';
    final prefs = CheatSheetPrefs(ownerId: 'mia', store: store);
    expect(prefs.firstLineAt(CefrLevel.a1), isNull);
    await prefs.load();
    expect(prefs.firstLineAt(CefrLevel.a1), 2);
    expect(prefs.firstLineAt(CefrLevel.a2), 0);
    expect(prefs.firstLineAt(CefrLevel.a0), isNull);
  });

  test('forgotten with the account: every key of theirs, no other', () async {
    final store = MemoryStore()
      ..values.addAll({
        'warmup.mia.on': 'on',
        for (final level in CefrLevel.values)
          'warmup.mia.first.${level.wire}': '1',
        'warmup.jan.on': 'off',
        'tutors.chosen': 'emma',
      });
    final prefs = CheatSheetPrefs(ownerId: 'mia', store: store);
    await prefs.load();
    await prefs.forget();
    expect(store.values, {'warmup.jan.on': 'off', 'tutors.chosen': 'emma'});
    await CheatSheetPrefs(ownerId: 'mia', store: _BrokenStore()).forget();
  });

  test('a store that fails keeps the values for the run', () async {
    final prefs = CheatSheetPrefs(ownerId: 'mia', store: _BrokenStore());
    await prefs.load();
    expect(prefs.choice, isNull);
    await prefs.choose(false);
    expect(prefs.choice, isFalse);
  });

  test('changes are told to whoever listens', () async {
    final prefs = CheatSheetPrefs(ownerId: 'mia', store: MemoryStore());
    await prefs.load();
    var told = 0;
    prefs.addListener(() => told++);
    await prefs.choose(true);
    await prefs.choose(true); // the same: nothing new
    await prefs.choose(null);
    expect(told, 2);
    prefs.dispose();
  });
}
