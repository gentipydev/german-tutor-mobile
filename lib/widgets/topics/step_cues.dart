import 'dart:async';

import 'package:flutter/widgets.dart';

/// What a training tells each of its steps (each keeps its state for the
/// visit; since 2026-12-18 the learner moves between them by "Weiter", the
/// pill's dots and Fertig's flag, never by a swipe):
///
/// - [active]: it's the page shown now. Its entrance plays the first time
///   it is; its talk and its timers wait while it isn't.
/// - [entered]: its entrance has played in this visit already. A step built
///   again shows itself complete, and never plays it twice.
/// - [onEntered]: say so as it plays.
/// - [onNext]: go on to the next step ("Weiter", or by itself after a right
///   answer).
/// - [onModal]: something of its own opened over it (a word's plate) or
///   closed: the dots and "Weiter" hold still meanwhile.
/// - [back]: back closes what's open on it first.
class StepCues {
  const StepCues({
    required this.active,
    required this.entered,
    required this.onEntered,
    required this.onNext,
    this.onModal,
    this.back,
  });

  /// A step on its own (tests, a single page): shown, not entered yet.
  factory StepCues.alone({VoidCallback? onNext, InnerBack? back}) => StepCues(
    active: true,
    entered: false,
    onEntered: () {},
    onNext: onNext ?? () {},
    back: back,
  );

  final bool active, entered;
  final VoidCallback onEntered, onNext;
  final ValueChanged<bool>? onModal;
  final InnerBack? back;
}

/// Back inside a training: what's open on its page (a word's plate) closes
/// first. [pop] is true if something closed.
class InnerBack {
  final _handlers = <bool Function()>[];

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
/// never moves the learner on from a step they have left).
mixin StepTimers<T extends StatefulWidget> on State<T> {
  final _timers = <Timer>[];
  final _parked = <VoidCallback>[];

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
  }

  @override
  void dispose() {
    cancelTimers();
    super.dispose();
  }
}
