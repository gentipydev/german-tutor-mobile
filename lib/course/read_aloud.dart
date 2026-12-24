import 'dart:async';

import 'package:flutter/foundation.dart';

import '../tutors/tutor_choice.dart' show ChoiceStore;

/// Whether an exercise's finished sentence is read out by itself (2026-12-23):
/// off until the learner turns it on in a round's header, since our sound plays
/// on a silenced phone, too. The phone remembers it.
///
/// [current] is the app's (set at start-up); until then, and in tests, one that
/// forgets.
class ReadAloud extends ValueNotifier<bool> {
  ReadAloud([this._store]) : super(false) {
    if (_store != null) unawaited(_recall());
  }

  final ChoiceStore? _store;
  static const _key = 'exercises.read_aloud', _on = 'on';

  static ReadAloud current = ReadAloud();

  /// It was turned on or off since the start: what the phone remembers is older.
  bool _turned = false;

  Future<void> _recall() async {
    try {
      final on = await _store!.read(_key) == _on;
      if (!_turned) value = on;
    } catch (e) {
      debugPrint('ReadAloud: not remembered: $e');
    }
  }

  void turn({required bool on}) {
    _turned = true;
    value = on;
    unawaited(_remember(on));
  }

  Future<void> _remember(bool on) async {
    try {
      await (on ? _store?.write(_key, _on) : _store?.remove(_key));
    } catch (e) {
      debugPrint('ReadAloud: not remembered: $e');
    }
  }
}
