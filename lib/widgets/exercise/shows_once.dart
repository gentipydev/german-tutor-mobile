import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../tutors/tutor_choice.dart' show ChoiceStore;
import 'exercise_metrics.dart';

/// What can be done on an exercise's page besides tapping an answer, and can't be
/// seen there: it shows itself once ([ShowsOnce]).
enum Gesture {
  /// "Warum?": a thread is drawn to a word.
  thread,

  /// "Satzbahn": a loose word is carried into its sentence.
  loose,

  /// "Wortbau": the parts are carried to their word.
  parts,

  /// "Wischen": a card is swiped to its side.
  deck,

  /// "Endungen": an ending is carried to its stem.
  endings,
}

/// The gestures that needn't show themselves on this phone any more: they have,
/// or the learner found them.
class KnownGestures {
  KnownGestures([Iterable<Gesture> known = const [], this._store])
    : _known = {...known};

  /// What the exercises ask. Until the phone's own have been read (`main`), and in
  /// a test, all of them are known, and nothing moves by itself.
  static KnownGestures current = KnownGestures(Gesture.values);

  /// The phone's own. (If they can't be read, none: a gesture shows itself once
  /// more then, and that is all.)
  static Future<KnownGestures> load(ChoiceStore store) async {
    try {
      final names = (await store.read(_key) ?? '').split(' ');
      return KnownGestures([
        for (final gesture in Gesture.values)
          if (names.contains(gesture.name)) gesture,
      ], store);
    } catch (e) {
      debugPrint('Gestures: not read: $e');
      return KnownGestures(const [], store);
    }
  }

  static const _key = 'exercises.gestures';

  final Set<Gesture> _known;
  final ChoiceStore? _store;

  bool has(Gesture gesture) => _known.contains(gesture);

  void add(Gesture gesture) {
    if (_known.add(gesture)) unawaited(_keep());
  }

  Future<void> _keep() async {
    try {
      await _store?.write(_key, [for (final g in _known) g.name].join(' '));
    } catch (e) {
      debugPrint('Gestures: not kept: $e');
    }
  }
}

/// How a gesture shows itself on its page: what can be taken moves as if a hand
/// had it, and where it can go shows; all of that at once, and never which of it
/// is right.
@immutable
class GestureShow {
  const GestureShow(
    this.gesture, {
    required this.ready,
    required this.steps,
    required this.ends,
  });

  final Gesture gesture;

  /// Everything on the page stands, and the learner is asked.
  final bool ready;

  /// What happens, one after the other, each [ExerciseTiming.showsFor] long. (On
  /// the app's one spring; with less motion each stands there at once.)
  final List<VoidCallback> steps;

  /// It is over, or a finger came down: everything goes back to its place, but for
  /// what that finger has taken.
  final VoidCallback ends;
}

/// Lets the page's gesture show itself, once on this phone (2026-12-28), as the
/// board of the cases does (`CaseBoard.shows`): by itself, a moment after the page
/// came. The first touch ends that, wherever it is (on the round's head as well), and
/// so does an answer. Not for a screen reader or a switch, to which it says nothing.
class ShowsOnce extends StatefulWidget {
  const ShowsOnce({super.key, required this.show, required this.child});

  final GestureShow show;
  final Widget child;

  @override
  State<ShowsOnce> createState() => _ShowsOnceState();
}

class _ShowsOnceState extends State<ShowsOnce> {
  Timer? _next;

  /// It has begun; it is over, or there is no need of it: the phone knows it, or the
  /// learner was quicker.
  bool _shows = false;
  late bool _over = KnownGestures.current.has(widget.show.gesture);

  @override
  void initState() {
    super.initState();
    if (!_over) GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
  }

  /// (What it touches has had it by now.)
  void _touched(PointerEvent event) {
    if (event is PointerDownEvent && widget.show.ready) _end();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(ShowsOnce old) {
    super.didUpdateWidget(old);
    _look();
  }

  @override
  void dispose() {
    if (!_over) _leaves();
    super.dispose();
  }

  void _look() {
    if (_over) return;
    if (!widget.show.ready) {
      _next?.cancel();
      _next = null;
      if (!_shows) return;
      // (Not while the page is being built.)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _end();
      });
      return;
    }
    if (_next != null ||
        KnownGestures.current.has(widget.show.gesture) ||
        MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    _next = Timer(ExerciseTiming.showsAfter, () => _step(0));
  }

  void _step(int i) {
    if (i == widget.show.steps.length) return _end();
    _shows = true;
    KnownGestures.current.add(widget.show.gesture);
    widget.show.steps[i]();
    _next = Timer(ExerciseTiming.showsFor, () => _step(i + 1));
  }

  void _end() {
    if (_over) return;
    _over = true;
    _leaves();
    if (_shows) widget.show.ends();
  }

  void _leaves() {
    _next?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
