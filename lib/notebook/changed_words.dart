import 'dart:math' as math;

/// The words of [correct] that weren't in [said], or stood elsewhere: what was
/// put right ("Ich habe gefahren", "Ich **bin** gefahren"). By their places in
/// [correct]; none if the two have no word in common.
List<({int start, int end})> changedWords(String said, String correct) {
  final before = [for (final m in _word.allMatches(said)) m[0]!.toLowerCase()];
  final after = _word.allMatches(correct).toList();
  final words = [for (final m in after) m[0]!.toLowerCase()];
  // How many words both have in the same order, from each place on.
  final common = List.generate(
    before.length + 1,
    (_) => List.filled(words.length + 1, 0),
  );
  for (var i = before.length - 1; i >= 0; i--) {
    for (var j = words.length - 1; j >= 0; j--) {
      common[i][j] = before[i] == words[j]
          ? common[i + 1][j + 1] + 1
          : math.max(common[i + 1][j], common[i][j + 1]);
    }
  }
  if (common[0][0] == 0) return const [];
  final changed = <({int start, int end})>[];
  var i = 0;
  for (var j = 0; j < words.length; j++) {
    while (i < before.length &&
        before[i] != words[j] &&
        common[i + 1][j] == common[i][j]) {
      i++;
    }
    if (i < before.length &&
        before[i] == words[j] &&
        common[i][j] == common[i + 1][j + 1] + 1) {
      i++;
    } else {
      changed.add((start: after[j].start, end: after[j].end));
    }
  }
  return changed;
}

final _word = RegExp(r"[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*", unicode: true);
