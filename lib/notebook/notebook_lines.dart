/// The quiet lines of the notebook's pages, in German and in English: a page
/// shows one of the two (English at A0 and A1).
library;

import 'german_dates.dart';
import 'notebook_models.dart';

typedef InBoth = ({String de, String en});

/// The recap's first sentence, for a row.
String? firstSentence(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final end = RegExp(r'[.!?](\s|$)').firstMatch(text);
  return end == null ? text.trim() : text.substring(0, end.start + 1).trim();
}

abstract final class NotebookLines {
  /// "Heute mit Emma": the heading over the words of a conversation. (The
  /// English beside it doesn't say the name again.)
  static InBoth dayWith(DateTime day, String tutor, {DateTime? now}) => (
    de: '${capitalized(germanDay(day, now: now))} mit $tutor',
    en: capitalized(englishDay(day, now: now)),
  );

  /// "Gestern, 14 Minuten mit Emma"; in writing "Gestern, im Chat mit Emma".
  /// Without [tutor] where the title names them already.
  static InBoth talk(TalkHead talk, String? tutor, {DateTime? now}) {
    final n = talk.minutes;
    final how = talk.written
        ? (de: ', im Chat', en: ', in the chat')
        : switch (n) {
            <= 0 => (de: '', en: ''),
            1 => (de: ', 1 Minute', en: ', 1 minute'),
            _ => (de: ', $n Minuten', en: ', $n minutes'),
          };
    final day = talk.startedAt;
    final (de, en) = tutor == null ? ('', '') : (' mit $tutor', ' with $tutor');
    return (
      de: '${capitalized(germanDay(day, now: now))}${how.de}$de',
      en: '${capitalized(englishDay(day, now: now))}${how.en}$en',
    );
  }

  /// "Aus „Im Supermarkt“": what a word came with.
  static InBoth from(String title) => (de: 'Aus „$title“', en: 'From „$title“');

  static InBoth words(int n) =>
      n == 1 ? (de: '1 Wort', en: '1 word') : (de: '$n Wörter', en: '$n words');

  /// "12 Gespräche, 190 Minuten".
  static InBoth talks(int n, int minutes) => (
    de:
        '${n == 1 ? '1 Gespräch' : '$n Gespräche'}, '
        '${minutes == 1 ? '1 Minute' : '$minutes Minuten'}',
    en:
        '${n == 1 ? '1 conversation' : '$n conversations'}, '
        '${minutes == 1 ? '1 minute' : '$minutes minutes'}',
  );

  /// "3 zum Üben, 2 werden besser, 1 geschafft": only what there is. A line
  /// breaks between two of them, never in one.
  static InBoth practice(int practising, int improving, int mastered) => (
    de: _together([
      if (practising > 0) '$practising zum Üben',
      if (improving > 0)
        improving == 1 ? '1 wird besser' : '$improving werden besser',
      if (mastered > 0) '$mastered geschafft',
    ]),
    en: _together([
      if (practising > 0) '$practising to practise',
      if (improving > 0) '$improving getting better',
      if (mastered > 0) '$mastered mastered',
    ]),
  );

  static String _together(List<String> parts) =>
      parts.map((part) => part.replaceAll(' ', '\u00a0')).join(', ');
}
