import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// [sentence], with its line from the first of [words] to the others; what they
/// light in [brackets]. Each is the one that stands there first, or, written
/// "2:sie", the second.
TopicStep line(
  String sentence,
  List<String> words, {
  String de = 'Die Regel',
}) => _gap(sentence, words, sign: 'link', de: de);

/// [sentence], whose sign is about places: with tags ("weil=0", "bin=Ende"),
/// those stand under [words]; without, a bracket goes from the first to the
/// last.
TopicStep order(
  String sentence,
  List<String> words, {
  String de = 'Die Regel',
  String means = 'What it means.',
}) => _gap(sentence, words, sign: _signOf(words), de: de, means: means);

/// The sentence [from] is to become [to], with its sign as for [order]. A word
/// is the same one in both where it is written the same, or where [same] has one
/// name for it ({'esse': 'v', 'essen': 'v'}).
TopicStep change(
  String from,
  String to,
  List<String> words, {
  Map<String, String> same = const {},
}) {
  String idOf(String word) {
    final bare = bareWord(word);
    return same[bare] ?? bare.toLowerCase();
  }

  List<Map<String, String>> all(String sentence) => [
    for (final word in sentenceWords(sentence)) {'id': idOf(word), 't': word},
  ];
  return Pieces.parse({
    'type': 'grammar.change',
    'prompt': 'Was passiert?',
    'from': all(from),
    'to': all(to),
    'tap': all(from).firstWhere(
      (word) => all(to).any((other) => other['id'] == word['id']),
    )['id'],
    'en': 'What it means.',
    'show': _show(to, words, sign: _signOf(words)),
  });
}

String _signOf(List<String> words) =>
    words.any((word) => word.contains('=')) ? 'place' : 'bracket';

TopicStep _gap(
  String sentence,
  List<String> words, {
  required String sign,
  String de = 'Die Regel',
  String means = 'What it means.',
}) {
  final all = [for (final w in sentenceWords(sentence)) bareWord(w)];
  final show = _show(sentence, words, sign: sign, de: de);
  final gap = (show['words'] as List).last['at'] as int;
  return Pieces.parse({
    'type': 'gap',
    'sentence': [
      for (final (i, w) in sentenceWords(sentence).indexed)
        i == gap ? w.replaceFirst(all[i], '___') : w,
    ].join(' '),
    'options': [all[gap], 'x', 'y'],
    'en': means,
    'show': show,
  });
}

Map<String, dynamic> _show(
  String sentence,
  List<String> words, {
  required String sign,
  String de = 'Die Regel',
}) {
  final all = [for (final w in sentenceWords(sentence)) bareWord(w)];
  Map<String, dynamic> shown(String word) {
    final [text, ...tags] = word.split('=');
    final parts = text.split(':');
    var from = -1;
    for (var n = parts.length < 2 ? 1 : int.parse(parts.first); n > 0; n--) {
      from = all.indexOf(
        parts.last.replaceAll(RegExp(r'[\[\]]'), ''),
        from + 1,
      );
      expect(from, greaterThanOrEqualTo(0), reason: '$word: $sentence');
    }
    return {'at': from, 'word': parts.last, 'tag': ?tags.firstOrNull};
  }

  return {
    'sign': sign,
    'words': [for (final word in words) shown(word)],
    'de': de,
    'en': 'the rule',
  };
}
