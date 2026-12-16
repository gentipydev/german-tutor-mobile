import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../tutors/tutor_choice.dart';

/// The learner's profile (`/v1/me`) as this device keeps it, so the app goes
/// on when the backend can't be reached: a phone away from the backend's
/// network still shows and saves the settings, and keeps the onboarding
/// answers, the placement check and the tutor choice.
///
/// Per learner (a user id), it keeps two things:
/// - the learner as the backend last answered ([answered]);
/// - what was changed on this device since, not yet on the backend
///   ([change], [pending]): one `PATCH /v1/me` body, each change merged
///   into it, the newest deciding.
///
/// The learner it gives ([read], [peek]) is the backend's answer with those
/// changes applied as the backend applies them (`LearnerPatch.apply`), and
/// with what "Automatisch" means for them worked out as the backend does
/// ([automaticFor]) whenever a change is still waiting.
///
/// Kept in the device's store (`shared_preferences`), as JSON.
class LearnerCopy {
  LearnerCopy({ChoiceStore? store}) : _store = store ?? DeviceChoiceStore();

  final ChoiceStore _store;
  final _loading = <String, Future<_Kept>>{};
  final _loaded = <String, _Kept>{};
  Future<void> _writing = Future.value();

  /// The learner as this device has them; null if it has nothing for
  /// [user].
  Future<Map<String, dynamic>?> read(String user) async =>
      (await _of(user)).current;

  /// The same at once, if [user]'s copy has been read from the store
  /// already (any call on it does that); else null.
  Map<String, dynamic>? peek(String user) => _loaded[user]?.current;

  /// Keeps [patch] (a `PATCH /v1/me` body) as a change to send; the learner
  /// with it.
  Future<Map<String, dynamic>> change(
    String user,
    Map<String, Object?> patch,
  ) async {
    final kept = await _of(user);
    kept.pending = mergePatch(kept.pending, patch);
    kept.version++;
    _save(user, kept);
    return kept.current!;
  }

  /// The changes not yet on the backend, as one `PATCH /v1/me` body, and
  /// the version to hand back to [answered] once they are; null if none.
  Future<({Map<String, Object?> patch, int version})?> pending(
    String user,
  ) async {
    final kept = await _of(user);
    if (kept.pending.isEmpty) return null;
    return (patch: kept.pending, version: kept.version);
  }

  /// The backend answered with [me]: it is what the device keeps from now
  /// on. With [sent] (from [pending]), those changes are on the backend; a
  /// change made while they were on their way still waits.
  Future<Map<String, dynamic>> answered(
    String user,
    Map<String, dynamic> me, {
    int? sent,
  }) async {
    final kept = await _of(user);
    kept.base = me;
    if (sent != null && sent == kept.version) kept.pending = {};
    _save(user, kept);
    return kept.current!;
  }

  /// The backend refused the changes: none of them waits any longer.
  Future<void> drop(String user) async {
    final kept = await _of(user);
    if (kept.pending.isEmpty) return;
    kept.pending = {};
    kept.version++;
    _save(user, kept);
  }

  Future<_Kept> _of(String user) => _loading[user] ??= () async {
    final kept = _Kept(
      base: await _readMap(_meKey(user)),
      pending: await _readMap(_pendingKey(user)),
    );
    return _loaded[user] = kept;
  }();

  Future<Map<String, dynamic>> _readMap(String key) async {
    try {
      final raw = await _store.read(key);
      if (raw == null) return {};
      final map = jsonDecode(raw);
      return map is Map<String, dynamic> ? map : {};
    } catch (e) {
      debugPrint('LearnerCopy: reading $key failed: $e');
      return {};
    }
  }

  /// Writes [user]'s copy behind the caller, one write after another.
  void _save(String user, _Kept kept) {
    final me = jsonEncode(kept.base);
    final pending = jsonEncode(kept.pending);
    _writing = _writing.then((_) async {
      try {
        await _store.write(_meKey(user), me);
        await _store.write(_pendingKey(user), pending);
      } catch (e) {
        debugPrint('LearnerCopy: saving failed: $e');
      }
    });
  }

  /// Done when every write so far is in the store (tests).
  @visibleForTesting
  Future<void> get written => _writing;

  static String _meKey(String user) => 'learner.$user.me';
  static String _pendingKey(String user) => 'learner.$user.pending';

  /// [me] with [patch] applied, as the backend's `LearnerPatch.apply` does:
  /// each field replaced; `preferences` key by key, a null taking one back
  /// to automatic; `onboarded` as said.
  static Map<String, dynamic> applyPatch(
    Map<String, dynamic> me,
    Map<String, Object?> patch,
  ) {
    final out = Map<String, dynamic>.of(me);
    for (final MapEntry(:key, :value) in patch.entries) {
      if (key == 'preferences' && value is Map) {
        final old = out['preferences'];
        final preferences = <String, dynamic>{
          if (old is Map)
            for (final MapEntry(:key, :value) in old.entries) '$key': value,
        };
        for (final MapEntry(key: name, value: choice) in value.entries) {
          if (choice == null) {
            preferences.remove(name);
          } else {
            preferences['$name'] = choice;
          }
        }
        out['preferences'] = preferences;
      } else {
        out[key] = value;
      }
    }
    return out;
  }

  /// [later] merged into [earlier], two `PATCH /v1/me` bodies as one: the
  /// later decides each field and each preference (a null included: it
  /// still has to reach the backend).
  static Map<String, Object?> mergePatch(
    Map<String, Object?> earlier,
    Map<String, Object?> later,
  ) {
    final out = Map<String, Object?>.of(earlier);
    for (final MapEntry(:key, :value) in later.entries) {
      final old = out[key];
      if (key == 'preferences' && value is Map && old is Map) {
        out['preferences'] = <String, Object?>{
          for (final MapEntry(:key, :value) in old.entries) '$key': value,
          for (final MapEntry(:key, :value) in value.entries) '$key': value,
        };
      } else {
        out[key] = value;
      }
    }
    return out;
  }

  /// What each preference left on automatic means for [me] now, as the
  /// backend's `Learner.automatic_preferences` works it out (from their
  /// level, their native language and how they like to learn). The keys
  /// are the backend's `Automatic`.
  static Map<String, String> automaticFor(Map<String, dynamic> me) {
    // The backend's levels, A0 to C2, by their wire; A1 its default.
    final level = switch (me['level']) {
      final String wire when _levels.contains(wire) => wire,
      _ => 'A1',
    };
    final preferences = me['preferences'];
    final styles = <String>{
      if (preferences is Map && preferences['learning_styles'] is List)
        for (final style in preferences['learning_styles'] as List)
          if (style is String) style,
    };
    final native = me['native_language'];
    final language = native is String && native.isNotEmpty ? native : 'en';
    return {
      'speaking_pace': switch (level) {
        'A0' || 'A1' => 'slow',
        'A2' || 'B1' => 'normal',
        _ => 'natural',
      },
      // Explaining German in German isn't a translation: English.
      'explanations_in': language == 'de' ? 'en' : language,
      'explanation_amount': switch (level) {
        'A0' || 'A1' || 'A2' => 'often',
        'B1' || 'B2' => 'when_stuck',
        _ => 'german_only',
      },
      'corrections': switch (level) {
        'A0' || 'A1' => 'light',
        'A2' || 'B1' => 'normal',
        _
            when styles.contains('free_speaking') ||
                styles.contains('gentle_corrections') =>
          'normal',
        _ => 'thorough',
      },
      'address': 'du',
    };
  }

  static const _levels = {'A0', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'};
}

class _Kept {
  _Kept({required this.base, required this.pending});

  /// The backend's last answer.
  Map<String, dynamic> base;

  /// The changes not yet on the backend.
  Map<String, Object?> pending;

  /// Counts the changes, so an answer to older ones never clears a newer.
  int version = 0;

  /// The learner as the device has them; null if it has nothing.
  Map<String, dynamic>? get current {
    if (base.isEmpty && pending.isEmpty) return null;
    if (pending.isEmpty && base['automatic'] is Map) return base;
    final me = LearnerCopy.applyPatch(base, pending);
    if (me['onboarded'] != true) me['onboarded'] = false;
    me['automatic'] = LearnerCopy.automaticFor(me);
    return me;
  }
}
