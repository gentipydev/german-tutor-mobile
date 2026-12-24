/// How a wrong sentence becomes the right one in front of the learner
/// (2026-12-23): their own sentence stands on the paper, and every word of it is
/// known again in the right one. A word that stands in the wrong place is
/// carried to its own, one that is another form turns into the right one.
///
/// Only where the two are one sentence: the same words in another order, or all
/// but one of them. Everything else is another sentence.
library;

import 'scene.dart';

abstract final class SentenceRepair {
  /// [wrong] as the state before [right], as `SceneFrame.of(right)` counts its
  /// words: each has the id of the one it is there, or turns into. Null: they
  /// are two sentences (or the same one).
  static SceneFrame? of(String wrong, String right) {
    final mine = sentenceWords(wrong), its = sentenceWords(right);
    if (mine.length != its.length) return null;
    final open = [for (var i = 0; i < its.length; i++) i];
    final places = <int?>[];
    for (final word in mine) {
      final at = open.indexWhere((i) => _plain(its[i]) == _plain(word));
      places.add(at < 0 ? null : open.removeAt(at));
    }
    // (Of a single word nothing would be left of what the learner said.)
    if (open.length > 1 || open.length == mine.length) return null;
    final moves = places.indexed.any((p) => p.$2 != null && p.$2 != p.$1);
    if (open.isEmpty && !moves) return null;
    return SceneFrame(
      words: [
        for (final (i, word) in mine.indexed)
          SceneWord('w${places[i] ?? open.single}', word),
      ],
    );
  }

  /// A word by its letters: "Heute," is "heute", and "fuer" is "für".
  static String _plain(String word) =>
      bareWord(word)
          .toLowerCase()
          .replaceAll('ä', 'ae')
          .replaceAll('ö', 'oe')
          .replaceAll('ü', 'ue')
          .replaceAll('ß', 'ss')
          .replaceAll('’', "'");
}
