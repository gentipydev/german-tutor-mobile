import 'dart:async';

import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import '../tutors/tutor_choice.dart';

/// What the device keeps about one learner's Spickzettel, by their id
/// ([ownerId]): whether they turned it on or off ("Spickzettel im
/// Gespräch"; null: their level decides), and the first sentence they once
/// picked at each level.
///
/// Its keys are the warm-up's (`warmup.<id>.on`, `warmup.<id>.first.<level>`):
/// the Spickzettel showed only while the warm-up before a call was on, until
/// that page went (2026-12-17), so a learner who had switched the warm-up
/// off keeps the Spickzettel off, one who had switched it on keeps it on,
/// and the sentence picked on that page is still theirs.
///
/// On the device, not the backend: the backend's preferences take no new
/// keys. Kept across signing out and in, as the device's choice of tutor
/// is; gone with the learner's account ([forget]). A store that fails (a
/// full disk, a plugin missing in a test) leaves the values for this run.
class CheatSheetPrefs extends ChangeNotifier {
  CheatSheetPrefs({required this.ownerId, ChoiceStore? store}) : _given = store;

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
  final _firstLines = <CefrLevel, int>{};
  Future<void>? _loading;
  bool _disposed = false;

  /// The device's key for [name]: the warm-up's, kept (see the class).
  static String keyOf(String ownerId, String name) => 'warmup.$ownerId.$name';

  String _key(String name) => keyOf(ownerId, name);

  /// Reads what the device has, once; the values are there afterwards.
  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final on = await _get('on');
    _choice = switch (on) {
      'on' => true,
      'off' => false,
      _ => null,
    };
    for (final level in CefrLevel.values) {
      final picked = int.tryParse(await _get(_first(level)) ?? '');
      if (picked != null) _firstLines[level] = picked;
    }
    _notify();
  }

  /// On or off as the learner chose; null: as their level has it.
  bool? get choice => _choice;

  /// Whether the Spickzettel shows: the learner's choice, else [byDefault].
  bool isOn({required bool byDefault}) => _choice ?? byDefault;

  /// The first sentence picked at [level]; null: none.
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

  /// The learner's account is deleted: the device keeps nothing of them.
  Future<void> forget() async {
    for (final name in ['on', ...CefrLevel.values.map(_first)]) {
      try {
        await _store?.remove(_key(name));
      } catch (_) {}
    }
  }

  static String _first(CefrLevel level) => 'first.${level.wire}';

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
