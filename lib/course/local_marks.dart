/// What this phone has already shown the learner, so a small moment plays
/// once: the check that draws itself on a finished topic's card, and Heute's
/// "Tagesziel geschafft" (once a day, 2026-12-18). The learner's own, kept
/// on the phone (wiped with them), never sent.
abstract interface class LocalMarks {
  /// The topics whose check has been drawn.
  Set<String> get checksShown;

  /// Whether the learner has swiped from one step of a topic to the next: from
  /// then on the sign that shows it needs no words (2026-12-27).
  bool get swiped;

  /// The day ("2026-12-18") Heute last showed the daily goal reached; null:
  /// never.
  String? get goalDay;

  Future<void> showChecks(Iterable<String> ids);
  Future<void> markSwiped();
  Future<void> markGoalDay(String day);
}

/// The same for one run of the app: for a source that keeps nothing on the
/// phone (the backend alone, a stand-in in tests).
class MemoryMarks implements LocalMarks {
  MemoryMarks({Set<String>? checksShown, this.swiped = false, this.goalDay})
    : checksShown = {...?checksShown};

  @override
  final Set<String> checksShown;

  @override
  bool swiped;

  @override
  String? goalDay;

  @override
  Future<void> showChecks(Iterable<String> ids) async =>
      checksShown.addAll(ids);

  @override
  Future<void> markSwiped() async => swiped = true;

  @override
  Future<void> markGoalDay(String day) async => goalDay = day;
}

/// A unit's go, kept on the phone between visits (`TopicRun.toJson`), so the
/// learner takes it up where they left it. The learner's own (wiped with
/// them), never sent: the backend gets the stations done and, once the go
/// is complete, its result.
abstract interface class KeptRuns {
  /// The go kept for [topic]; null: none.
  Map<String, dynamic>? runOf(String topic);

  /// Keeps [run] for [topic]; null forgets it (the go is over).
  Future<void> keepRun(String topic, Map<String, dynamic>? run);
}

/// The same for one run of the app.
class MemoryRuns implements KeptRuns {
  final _runs = <String, Map<String, dynamic>>{};

  @override
  Map<String, dynamic>? runOf(String topic) => _runs[topic];

  @override
  Future<void> keepRun(String topic, Map<String, dynamic>? run) async {
    if (run == null) {
      _runs.remove(topic);
    } else {
      _runs[topic] = run;
    }
  }
}
