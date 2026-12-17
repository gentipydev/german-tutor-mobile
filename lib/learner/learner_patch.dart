/// The learner's profile (`/v1/me`) as the backend changes it, so the phone
/// can show a change at once, before the backend has it: a `PATCH /v1/me`
/// body applied as the backend's `LearnerPatch.apply` applies it, two bodies
/// merged into one, and what each preference left on automatic means for the
/// learner (the backend's `Learner.automatic_preferences`).
abstract final class LearnerPatch {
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
    // (Who set a level goes with that level: one set by hand after the
    // Stufen-Check's is the learner's own word.)
    if (later.containsKey('level') && !later.containsKey('level_source')) {
      out.remove('level_source');
    }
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

  /// [base] (the backend's last answer) with [patches] applied in order,
  /// and "Automatisch" worked out again; [base] itself when none waits.
  static Map<String, dynamic>? withChanges(
    Map<String, dynamic>? base,
    Iterable<Map<String, Object?>> patches,
  ) {
    final kept = base ?? const <String, dynamic>{};
    if (patches.isEmpty) {
      if (kept.isEmpty) return null;
      if (kept['automatic'] is Map) return kept;
    }
    var me = Map<String, dynamic>.of(kept);
    for (final patch in patches) {
      me = applyPatch(me, patch);
    }
    if (me['onboarded'] != true) me['onboarded'] = false;
    me['automatic'] = automaticFor(me);
    return me;
  }
}
