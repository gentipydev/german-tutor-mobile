import 'topic_models.dart';

/// One go at a topic, scored as the backend expects (`questions`): every
/// answer its steps ask for (each reply picked in the dialogue, each gap,
/// article, sentence and choice, each pair, each question on the text, the
/// arguments' five) counts once, right only if the first pick was right.
///
/// The learner swipes between the steps freely, so answers are kept by step
/// and question as they're given, in any order; one never given counts as
/// not right (practice, not a test). A step without questions (the words,
/// the expressions) is done once it has been shown. Pure.
///
/// A unit of the course is done over several visits: its go is kept on the
/// phone ([toJson]) and taken up again where it was left ([restore]), until
/// every step is done and its result is sent.
class TopicRun {
  TopicRun(List<int> questionsPerStep)
    : _per = List.unmodifiable(questionsPerStep),
      _answers = [
        for (final n in questionsPerStep) List<bool?>.filled(n, null),
      ];

  factory TopicRun.of(TopicDetail detail) =>
      TopicRun([for (final s in detail.steps) s.questions]);

  /// A go as [toJson] kept it, if it is a go at these steps
  /// ([questionsPerStep], as the topic has them now); null otherwise (the
  /// topic changed since, or what was kept can't be read): a fresh go then.
  static TopicRun? restore(Object? kept, List<int> questionsPerStep) {
    if (kept is! Map) return null;
    final per = kept['per'], answers = kept['answers'], shown = kept['shown'];
    if (per is! List || answers is! List || shown is! List) return null;
    if (per.length != questionsPerStep.length || answers.length != per.length) {
      return null;
    }
    final run = TopicRun(questionsPerStep);
    for (var i = 0; i < per.length; i++) {
      final given = answers[i];
      if (per[i] != questionsPerStep[i] ||
          given is! List ||
          given.length != questionsPerStep[i]) {
        return null;
      }
      for (var q = 0; q < given.length; q++) {
        if (given[q] case final bool right) run.answer(i, q, right: right);
      }
    }
    for (final step in shown) {
      if (step is int && step >= 0 && step < per.length) run.show(step);
    }
    return run;
  }

  /// The go as the phone keeps it between visits.
  Map<String, dynamic> toJson() => {
    'per': _per,
    'answers': [
      for (final step in _answers) [...step],
    ],
    'shown': _shown.toList()..sort(),
  };

  /// Whether anything of it is done yet.
  bool get begun => _shown.isNotEmpty || answered > 0;

  /// The first step not done; null once all are.
  int? get firstOpen => open.firstOrNull;

  final List<int> _per;
  final List<List<bool?>> _answers;
  final _shown = <int>{};

  /// The topic's questions, answered or not.
  int get total => _per.fold(0, (a, b) => a + b);

  /// How many steps it has (Fertig not counted).
  int get steps => _per.length;

  /// How many questions step [step] asks.
  int questionsIn(int step) => _per[step];

  /// Question [q] of step [step] is answered, right at the first pick or
  /// not. Only the first answer counts: false for any later one (and for a
  /// question the step doesn't have).
  bool answer(int step, int q, {required bool right}) {
    if (step < 0 || step >= _per.length || q < 0 || q >= _per[step]) {
      return false;
    }
    if (_answers[step][q] != null) return false;
    _answers[step][q] = right;
    return true;
  }

  /// The answer to question [q] of step [step]; null while not given.
  bool? answerOf(int step, int q) => _answers[step][q];

  /// Step [step] has been on the page.
  void show(int step) => _shown.add(step);

  bool wasShown(int step) => _shown.contains(step);

  /// Whether step [step] is done: all its questions answered, or, with
  /// none, shown.
  bool done(int step) => _per[step] == 0
      ? _shown.contains(step)
      : _answers[step].every((a) => a != null);

  /// The steps not done, in order: their dots stay open, their questions
  /// count as not answered.
  List<int> get open => [
    for (var i = 0; i < _per.length; i++)
      if (!done(i)) i,
  ];

  bool get complete => open.isEmpty;

  /// Whether the go is over when the steps [elsewhere] were done before it
  /// (on another phone: their answers aren't here): every other step is
  /// done, and something was answered.
  bool completeWith(Set<int> elsewhere) =>
      open.every(elsewhere.contains) && (complete || answered > 0);

  /// The score of a go whose steps [elsewhere] were done before it: the
  /// share right of what was asked here, over the whole topic's questions
  /// (never counted as wrong, never invented as right).
  int correctWith(Set<int> elsewhere) {
    final gone = [
      for (final i in elsewhere)
        if (!done(i)) i,
    ];
    if (gone.isEmpty) return correct;
    final asked = total - gone.fold(0, (n, i) => n + _per[i]);
    return asked <= 0 ? correct : (correct * total / asked).round();
  }

  int get answered =>
      _answers.fold(0, (n, step) => n + step.where((a) => a != null).length);

  int get correct =>
      _answers.fold(0, (n, step) => n + step.where((a) => a == true).length);

  /// Whether a build's tiles, by their place in the right order, were put in
  /// that order.
  static bool inOrder(List<int> placed) =>
      placed.indexed.every((e) => e.$1 == e.$2);
}
