// A setting of something the app no longer has leaves the phone (2026-12-28).
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/old_settings.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';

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
}
