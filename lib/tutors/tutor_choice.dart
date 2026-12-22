import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'tutor.dart';
import 'tutors.dart';

/// Where this device keeps a few short strings.
abstract interface class ChoiceStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// The phone's own store.
class DeviceChoiceStore implements ChoiceStore {
  // Made on first use: a store that is never read costs nothing.
  late final _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// Who teaches, as this device remembers it: the learner's choice, and the
/// order the carousel shows everyone in.
///
/// The order: whoever was drawn first on the device's very first start leads
/// (so neither tutor is everyone's default), the rest after them as
/// [Tutors.all] has them. The same on every later start.
///
/// The choice is kept here, so the carousel knows it before anyone signs in;
/// the gate also sends it to the backend once someone has.
class TutorChoice {
  TutorChoice._(this._store, this.order, this._chosen);

  /// Reads the device's choice; on the first start draws who leads, with
  /// [random].
  static Future<TutorChoice> load({
    ChoiceStore? store,
    math.Random? random,
  }) async {
    final s = store ?? DeviceChoiceStore();
    final all = Tutors.all;
    var first = Tutors.byId(await _read(s, _firstKey));
    if (first == null) {
      first = all[(random ?? math.Random()).nextInt(all.length)];
      await _write(s, _firstKey, first.id);
    }
    final i = all.indexOf(first);
    return TutorChoice._(s, [
      ...all.sublist(i),
      ...all.sublist(0, i),
    ], Tutors.byId(await _read(s, _chosenKey)));
  }

  static const _firstKey = 'tutors.first';
  static const _chosenKey = 'tutors.chosen';

  final ChoiceStore _store;

  /// Everyone, from left to right.
  final List<Tutor> order;

  /// Who the learner chose on this device; null before they have.
  Tutor? get chosen => _chosen;
  Tutor? _chosen;

  /// Remembers [tutor] as the learner's.
  Future<void> choose(Tutor tutor) async {
    _chosen = tutor;
    await _write(_store, _chosenKey, tutor.id);
  }

  // The store may fail (a full disk, a plugin missing in a test): the choice
  // then holds for this run only.
  static Future<String?> _read(ChoiceStore store, String key) async {
    try {
      return await store.read(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write(
    ChoiceStore store,
    String key,
    String value,
  ) async {
    try {
      await store.write(key, value);
    } catch (_) {}
  }
}
