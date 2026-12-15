import 'topic_models.dart';

/// One go at a topic, scored as the backend expects (`questions`): each
/// reply picked in the dialogue, each gap, article and sentence, each pair
/// matched counts once, right only if the first pick was right. "Weiß nicht"
/// counts as not right; the words are only met. Pure.
class TopicRun {
  TopicRun(this.total);

  /// The topic's questions.
  final int total;

  final _answers = <bool>[];

  /// The next question's answer: right at the first pick or not. More than
  /// [total] are ignored.
  void answer({required bool right}) {
    if (_answers.length < total) _answers.add(right);
  }

  /// [steps] weren't answered (a test that starts further on).
  void skip(Iterable<TopicStep> steps) {
    for (final step in steps) {
      for (var i = 0; i < step.questions; i++) {
        answer(right: false);
      }
    }
  }

  int get answered => _answers.length;
  int get correct => _answers.where((right) => right).length;
  bool get complete => _answers.length == total;

  /// Whether a build's tiles, by their place in the right order, were put in
  /// that order.
  static bool inOrder(List<int> placed) =>
      placed.indexed.every((e) => e.$1 == e.$2);
}
