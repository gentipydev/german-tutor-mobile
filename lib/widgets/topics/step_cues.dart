import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../course/unit_sound.dart';
import '../exercise/exercise_metrics.dart';

/// What a training tells each of its steps (each keeps its state for the
/// visit; the learner moves between them by a swipe, the pill's dots and
/// Fertig's flag):
///
/// - [active]: it's the page that counts now. Its talk and its timers wait
///   while it isn't.
/// - [comes]: its page can be seen, if only its edge, under a finger that pulls
///   it in (2026-12-27): its entrance plays the first time it can, so that no
///   empty page is pulled in.
/// - [entered]: its entrance has played in this visit already. A step built
///   again shows itself complete, and never plays it twice.
/// - [brought]: the page comes in as a whole (a round's, `TurningPages`): its
///   parts stand in it from the start, instead of coming in one by one.
/// - [onEntered]: say so as it plays.
/// - [onNext]: go on to the next step (its way on, `StepOn`, or by itself after
///   a right answer).
/// - [onModal]: something of its own opened over it (a word's plate) or
///   closed: the dots and the pages hold still meanwhile.
/// - [back]: back closes what's open on it first.
class StepCues {
  const StepCues({
    required this.active,
    required this.entered,
    required this.onEntered,
    required this.onNext,
    this.brought = false,
    bool? comes,
    this.onModal,
    this.back,
  }) : comes = comes ?? active;

  /// A step on its own (tests, a single page): shown, not entered yet.
  factory StepCues.alone({VoidCallback? onNext, InnerBack? back}) => StepCues(
    active: true,
    entered: false,
    onEntered: () {},
    onNext: onNext ?? () {},
    back: back,
  );

  final bool active, comes, entered, brought;

  /// Its parts are in their places from the start.
  bool get stands => entered || brought;
  final VoidCallback onEntered, onNext;
  final ValueChanged<bool>? onModal;
  final InnerBack? back;
}

/// Back inside a training: what's open on its page (a word's plate) closes
/// first. [pop] is true if something closed.
class InnerBack {
  final _handlers = <bool Function()>[];

  /// Whether there is a page before the one shown, and a finger can draw it in:
  /// the screen's left edge is that finger's then, too, and doesn't leave the
  /// training. (Back itself, the button or the system's, does.)
  bool Function()? turns;

  void add(bool Function() handler) => _handlers.add(handler);
  void remove(bool Function() handler) => _handlers.remove(handler);

  bool pop() {
    for (final handler in _handlers.reversed.toList()) {
      if (handler()) return true;
    }
    return false;
  }
}

/// A step's timers, kept to its page: [after] waits while the step isn't
/// shown and runs a beat after it is again (a dialogue resumes where it
/// stopped); [afterIfStill] runs only if the step is still shown then (it
/// never moves the learner on from a step they have left). [goOnAfter] is how
/// a page goes on by itself after a right answer, unless the learner wants to
/// [stay].
mixin StepTimers<T extends StatefulWidget> on State<T> {
  final _timers = <Timer>[];
  final _parked = <VoidCallback>[];
  Timer? _goesOn;
  bool _stays = false;

  /// Whether the step is the page shown now.
  bool get stepActive;

  /// How long after coming back a parked timer runs.
  static const resumeBeat = Duration(milliseconds: 350);

  void after(Duration d, VoidCallback run) {
    _timers.add(
      Timer(d, () {
        if (!mounted) return;
        if (stepActive) {
          run();
        } else {
          _parked.add(run);
        }
      }),
    );
  }

  void afterIfStill(Duration d, VoidCallback run) {
    _timers.add(
      Timer(d, () {
        if (mounted && stepActive) run();
      }),
    );
  }

  /// The page goes on by itself then, if it is still shown. (Not with a screen
  /// reader: it would be turned while the answer is still being read out.)
  void goOnAfter(Duration d, VoidCallback next) {
    if (_stays || MediaQuery.accessibleNavigationOf(context)) return;
    _goesOn = Timer(d, () {
      if (!mounted || !stepActive) return;
      // (A sentence that is being read out is heard to its end.)
      UnitSound.current.playing.value is String
          ? goOnAfter(ExerciseTiming.heard, next)
          : next();
    });
  }

  /// The learner touches what is there to be read: the page waits for them.
  void stay() {
    _stays = true;
    _goesOn?.cancel();
  }

  /// The step is shown again: what waited runs, a beat later, in order.
  void resumeTimers() {
    if (_parked.isEmpty) return;
    final parked = List.of(_parked);
    _parked.clear();
    after(resumeBeat, () {
      for (final run in parked) {
        if (mounted) run();
      }
    });
  }

  void cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _parked.clear();
    _goesOn?.cancel();
  }

  @override
  void dispose() {
    cancelTimers();
    super.dispose();
  }
}
