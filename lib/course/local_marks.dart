/// What this phone has already shown the learner, so a small moment plays
/// once: the check that draws itself on a finished topic's card, and the
/// one-time peek of the next step. The learner's own, kept on the phone
/// (wiped with them), never sent.
abstract interface class LocalMarks {
  /// The topics whose check has been drawn.
  Set<String> get checksShown;

  /// Whether the next step has peeked in once.
  bool get peeked;

  Future<void> showChecks(Iterable<String> ids);
  Future<void> markPeeked();
}

/// The same for one run of the app: for a source that keeps nothing on the
/// phone (the backend alone, a stand-in in tests).
class MemoryMarks implements LocalMarks {
  MemoryMarks({Set<String>? checksShown, this.peeked = false})
    : checksShown = {...?checksShown};

  @override
  final Set<String> checksShown;

  @override
  bool peeked;

  @override
  Future<void> showChecks(Iterable<String> ids) async =>
      checksShown.addAll(ids);

  @override
  Future<void> markPeeked() async => peeked = true;
}
