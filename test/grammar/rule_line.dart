import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// [sentence], with its line from the first of [words] to the others; what they
/// light in [brackets]. Each is the one that stands there first, or, written
/// "2:sie", the second.
TopicStep line(String sentence, List<String> words, {String de = 'Die Regel'}) {
  final all = [for (final w in sentenceWords(sentence)) bareWord(w)];
  int at(String word) {
    final parts = word.split(':');
    var from = -1;
    for (var n = parts.length < 2 ? 1 : int.parse(parts.first); n > 0; n--) {
      from = all.indexOf(
        parts.last.replaceAll(RegExp(r'[\[\]]'), ''),
        from + 1,
      );
      expect(from, greaterThanOrEqualTo(0), reason: '$word: $sentence');
    }
    return from;
  }

  final gap = at(words.last);
  return Pieces.parse({
    'type': 'gap',
    'sentence': [
      for (final (i, w) in sentenceWords(sentence).indexed)
        i == gap ? w.replaceFirst(all[i], '___') : w,
    ].join(' '),
    'options': [all[gap], 'x', 'y'],
    'en': 'What it means.',
    'show': {
      'sign': 'link',
      'words': [
        for (final word in words)
          {'at': at(word), 'word': word.split(':').last},
      ],
      'de': de,
      'en': 'the rule',
    },
  });
}
