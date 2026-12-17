import 'package:flutter/foundation.dart';

import 'cheat_sheet_prefs.dart';
import 'cheat_sheet_source.dart';

export 'cheat_sheet_prefs.dart';
export 'cheat_sheet_source.dart';

/// What the tutor page needs for the Spickzettel of a call: where its items
/// come from ([source]), who it is for as far as that is known now
/// ([learner], asked as a call starts), and what the device keeps about it
/// ([prefs]: on or off).
///
/// Without one the tutor page has no Spickzettel.
@immutable
class CheatSheetSetup {
  const CheatSheetSetup({
    required this.source,
    required this.learner,
    required this.prefs,
  });

  final CheatSheetSource source;

  /// The learner as known now: their level, their name, the Anrede. (The
  /// first sentence they once picked comes from [prefs].)
  final Future<CheatSheetLearner> Function() learner;

  final CheatSheetPrefs prefs;
}
