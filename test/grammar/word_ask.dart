import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';

/// [word] is to be built for the `___` of [sentence], for [rule]: the letters
/// that its sign lights are in brackets. [others]: the gap's wrong answers.
/// Null: it can't be asked.
WordParts? wordOf(
  String rule,
  String sentence,
  String word,
  List<String> others, {
  String de = 'Die Regel',
  String means = 'What it means.',
}) => WordParts.of(
  Pieces.parse({
    'type': 'gap',
    'sentence': sentence,
    'options': [word.replaceAll(RegExp(r'[\[\]]'), ''), ...others],
    'en': means,
    'show': {
      'sign': 'light',
      'words': [
        {
          'at': sentenceWords(sentence).indexWhere((w) => w.contains('___')),
          'word': word,
        },
      ],
      'de': de,
      'en': 'the rule',
    },
  }),
  rule: rule,
);
