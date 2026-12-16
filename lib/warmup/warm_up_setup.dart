import 'package:flutter/foundation.dart';

import 'warm_up_prefs.dart';
import 'warm_up_source.dart';

export 'warm_up_prefs.dart';
export 'warm_up_source.dart';

/// What the tutor page needs for the warm-up before a call (2026-12-16):
/// where its items come from ([source]), who it is for as far as that is
/// known now ([learner], asked each time a warm-up may show), what the
/// device keeps about it ([prefs]), and where the items shown go with the
/// call ([carry]: nowhere yet).
///
/// Without one the tutor page has no warm-up: the orb starts the call at
/// once, as it always did.
@immutable
class WarmUpSetup {
  const WarmUpSetup({
    required this.source,
    required this.learner,
    required this.prefs,
    this.carry = const NoWarmUpCarry(),
  });

  final WarmUpSource source;

  /// The learner as known now: their level, their name, what explaining and
  /// the Anrede mean for them. (The calls so far and the first sentence
  /// picked come from [prefs].)
  final Future<WarmUpLearner> Function() learner;

  final WarmUpPrefs prefs;
  final WarmUpCarry carry;
}
