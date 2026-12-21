import '../grammar/gap_build.dart';
import '../grammar/rule_task.dart';
import '../grammar/scene.dart';
import '../topics/topic_models.dart';

/// The ways one of the learner's own sentences can be asked (2026-12-21),
/// worked out from what they [said] and what is [correct]: built from its
/// words, written, said aloud. (Which of the two is right is always there.)
class OwnSentence {
  OwnSentence({required this.rule, required this.said, required this.correct});

  /// The pattern it is an example of.
  final String rule;
  final String said, correct;

  late final List<String> _right = sentenceWords(correct);
  late final List<String> _bare = [for (final w in _right) bareWord(w)];
  late final List<String> _wrong = [
    for (final w in sentenceWords(said)) bareWord(w),
  ];

  static bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  /// How many words are the same from the start, and from the end.
  late final int _before = () {
    var n = 0;
    while (n < _bare.length &&
        n < _wrong.length &&
        _same(_bare[n], _wrong[n])) {
      n++;
    }
    return n;
  }();
  late final int _after = () {
    var n = 0;
    while (n < _bare.length - _before &&
        n < _wrong.length - _before &&
        _same(_bare[_bare.length - 1 - n], _wrong[_wrong.length - 1 - n])) {
      n++;
    }
    return n;
  }();

  /// The one word that was another; null: more is different, or its place.
  late final ({int at, String wrong})? _word =
      _bare.length == _wrong.length && _before + _after == _bare.length - 1
      ? (at: _before, wrong: _wrong[_before])
      : null;

  /// Too short to ask for more than which one is right ("einen").
  bool get _whole => _bare.length >= 3;

  String _gapped(int from, int to) => [
    for (final (i, word) in _right.indexed)
      i < from || i >= to ? word : word.replaceFirst(_bare[i], '___'),
  ].join(' ');

  /// The words around what was different, to put in order; the wrong one among
  /// them. Null: there is no such part, or it is long.
  late final BuildStep? build = () {
    if (!_whole) return null;
    if (_word case (:final at, :final wrong)) {
      return buildFromGap(
        GapStep(sentence: _gapped(at, at + 1), options: [_bare[at], wrong]),
        rule: rule,
      );
    }
    var from = _before, to = _bare.length - _after;
    // (At least three: two words have only two orders.)
    while (to - from < 3 && (to < _bare.length || from > 0)) {
      to < _bare.length ? to++ : from--;
    }
    final tiles = _bare.sublist(from, to);
    // A word that was too many stands among them.
    final extra =
        _wrong.length == _bare.length + 1 && _before + _after >= _bare.length
        ? [_wrong[_before]]
        : const <String>[];
    final all = {
      for (final t in [...tiles, ...extra]) t.toLowerCase(),
    };
    return tiles.length < 3 ||
            tiles.length + extra.length > 5 ||
            all.length < tiles.length + extra.length
        ? null
        : BuildStep(sentence: _gapped(from, to), tiles: tiles, others: extra);
  }();

  /// To write or to say: the one word that was wrong, where its plain form can
  /// stand beside the gap; else the whole sentence, mended.
  late final RuleTask? task = () {
    if (!_whole) return null;
    if (_word case (:final at, :final wrong)) {
      final cue = RuleTask.cueOf(
        rule: rule,
        answer: _bare[at],
        options: [_bare[at], wrong],
      );
      if (cue != null) {
        return RuleTask(
          kind: TaskKind.word,
          shown: _gapped(at, at + 1),
          answer: _bare[at],
          full: correct,
          cue: cue,
          wrong: [wrong],
        );
      }
    }
    return RuleTask(
      kind: TaskKind.fix,
      shown: said,
      answer: correct,
      full: correct,
      wrong: [said],
    );
  }();
}
