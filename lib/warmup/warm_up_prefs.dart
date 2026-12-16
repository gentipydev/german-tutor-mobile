import 'dart:async';

import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import '../tutors/tutor_choice.dart';

/// What the device keeps about one learner's warm-up (2026-12-16), by their
/// id ([ownerId]): whether they turned it on or off ("Aufwärmen vor
/// Gesprächen"; null: their level decides), how many calls they have had
/// here ("So geht's" shows in the first few), which start line comes next
/// (they take turns), and the first sentence they picked at each level.
///
/// On the device, not the backend: the backend's preferences take no new
/// keys, and nothing else of the warm-up goes there yet. Kept across signing
/// out and in, as the device's choice of tutor is. A store that fails (a
/// full disk, a plugin missing in a test) leaves the values for this run.
class WarmUpPrefs extends ChangeNotifier {
  WarmUpPrefs({required this.ownerId, ChoiceStore? store}) : _given = store;

  final String ownerId;

  /// The store it was given; else the phone's own, made when first needed
  /// (where there is none, as in a test, the values hold for this run).
  final ChoiceStore? _given;
  ChoiceStore? _device;
  bool _noDevice = false;

  ChoiceStore? get _store {
    if (_given case final given?) return given;
    if (_noDevice) return null;
    try {
      return _device ??= DeviceChoiceStore();
    } catch (_) {
      _noDevice = true;
      return null;
    }
  }

  bool? _choice;
  int _calls = 0;
  int _starts = 0;
  final _firstLines = <CefrLevel, int>{};
  Future<void>? _loading;
  bool _disposed = false;

  String _key(String name) => 'warmup.$ownerId.$name';

  /// Reads what the device has, once; the values are there afterwards.
  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final on = await _get('on');
    _choice = switch (on) {
      'on' => true,
      'off' => false,
      _ => null,
    };
    _calls = int.tryParse(await _get('calls') ?? '') ?? 0;
    _starts = int.tryParse(await _get('starts') ?? '') ?? 0;
    for (final level in CefrLevel.values) {
      final picked = int.tryParse(await _get('first.${level.wire}') ?? '');
      if (picked != null) _firstLines[level] = picked;
    }
    _notify();
  }

  /// On or off as the learner chose; null: as their level has it.
  bool? get choice => _choice;

  /// Whether the warm-up shows: the learner's choice, else [byDefault].
  bool isOn({required bool byDefault}) => _choice ?? byDefault;

  /// Calls that went live on this device.
  int get calls => _calls;

  /// The first sentence picked at [level]; null: none yet.
  int? firstLineAt(CefrLevel level) => _firstLines[level];

  /// "An", "Aus", or back to "Automatisch" (null).
  Future<void> choose(bool? on) async {
    if (on == _choice) return;
    _choice = on;
    _notify();
    await _set('on', switch (on) {
      true => 'on',
      false => 'off',
      null => 'auto',
    });
  }

  /// A call went live.
  Future<void> countCall() async {
    _calls++;
    _notify();
    await _set('calls', '$_calls');
  }

  /// Which of [count] start lines to say now: they take turns.
  int nextStart(int count) {
    final now = _starts % count;
    _starts++;
    unawaited(_set('starts', '$_starts'));
    return now;
  }

  /// The learner picked their first sentence at [level].
  Future<void> pickFirstLine(CefrLevel level, int index) async {
    if (_firstLines[level] == index) return;
    _firstLines[level] = index;
    _notify();
    await _set('first.${level.wire}', '$index');
  }

  Future<String?> _get(String name) async {
    try {
      return await _store?.read(_key(name));
    } catch (_) {
      return null;
    }
  }

  Future<void> _set(String name, String value) async {
    try {
      await _store?.write(_key(name), value);
    } catch (_) {}
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
