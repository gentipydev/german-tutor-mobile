// Whether sentences are read out by themselves (2026-12-23): off until the
// learner wants it, and the phone remembers that.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/read_aloud.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';

class _Phone implements ChoiceStore {
  final kept = <String, String>{};

  /// It can't read or write.
  bool broken = false;

  /// What reading waits for.
  Completer<void>? slow;

  @override
  Future<String?> read(String key) async {
    await slow?.future;
    if (broken) throw StateError('no store');
    return kept[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (broken) throw StateError('no store');
    kept[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    if (broken) throw StateError('no store');
    kept.remove(key);
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('off at first', () async {
    final aloud = ReadAloud(_Phone());
    expect(aloud.value, isFalse);
    await _settle();
    expect(aloud.value, isFalse);
  });

  test('the phone remembers it, on and off', () async {
    final phone = _Phone();
    ReadAloud(phone).turn(on: true);
    await _settle();
    final next = ReadAloud(phone);
    await _settle();
    expect(next.value, isTrue);
    next.turn(on: false);
    await _settle();
    final last = ReadAloud(phone);
    await _settle();
    expect(last.value, isFalse);
    expect(phone.kept, isEmpty);
  });

  test('what the learner has just chosen counts, not what is read late', () {
    final phone = _Phone()..slow = Completer();
    phone.kept['exercises.read_aloud'] = 'on';
    final aloud = ReadAloud(phone)..turn(on: false);
    phone.slow!.complete();
    return _settle().then((_) => expect(aloud.value, isFalse));
  });

  test('without a store that works it holds for this start', () async {
    for (final phone in [null, _Phone()..broken = true]) {
      final aloud = ReadAloud(phone);
      await _settle();
      expect(aloud.value, isFalse);
      aloud.turn(on: true);
      await _settle();
      expect(aloud.value, isTrue);
    }
  });
}
