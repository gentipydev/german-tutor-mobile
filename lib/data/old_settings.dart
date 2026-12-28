import 'package:flutter/foundation.dart';

import '../tutors/tutor_choice.dart' show ChoiceStore;

/// What the phone may still keep for something the app no longer has:
///
/// - `exercises.read_aloud`: whether the phone's own voice read an exercise's
///   finished sentence out (23 to 28 December 2026).
const oldSettings = {'exercises.read_aloud'};

/// Takes [oldSettings] off a phone that has any of them. (Once: after that there
/// is nothing left to take.)
Future<void> clearOldSettings(ChoiceStore store) async {
  try {
    for (final key in oldSettings) {
      if (await store.read(key) != null) await store.remove(key);
    }
  } catch (e) {
    debugPrint('Old settings: not cleared: $e');
  }
}
