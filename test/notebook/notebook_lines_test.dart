import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/notebook_lines.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';

/// The notebook's quiet lines, German and English.
void main() {
  final now = DateTime(2026, 12, 9, 18, 30);
  ConversationSummary talk({
    int daysAgo = 1,
    int minutes = 14,
    bool written = false,
  }) => ConversationSummary(
    id: 't',
    startedAt: DateTime(2026, 12, 9 - daysAgo, 17),
    minutes: minutes,
    written: written,
  );

  test('a conversation: its day, how long, and with whom', () {
    expect(NotebookLines.talk(talk(), 'Emma', now: now), (
      de: 'Gestern, 14 Minuten mit Emma',
      en: 'Yesterday, 14 minutes with Emma',
    ));
    expect(NotebookLines.talk(talk(minutes: 1, daysAgo: 0), 'Nico', now: now), (
      de: 'Heute, 1 Minute mit Nico',
      en: 'Today, 1 minute with Nico',
    ));
    // Its title says the name already.
    expect(NotebookLines.talk(talk(daysAgo: 2), null, now: now), (
      de: 'Vorgestern, 14 Minuten',
      en: '2 days ago, 14 minutes',
    ));
    // Shorter than a minute; in writing.
    expect(NotebookLines.talk(talk(minutes: 0), 'Emma', now: now), (
      de: 'Gestern mit Emma',
      en: 'Yesterday with Emma',
    ));
    expect(NotebookLines.talk(talk(written: true), 'Emma', now: now), (
      de: 'Gestern, im Chat mit Emma',
      en: 'Yesterday, in the chat with Emma',
    ));
  });

  test('the heading over the words of a day; the topic they came from', () {
    expect(NotebookLines.dayWith(DateTime(2026, 12, 9), 'Emma', now: now), (
      de: 'Heute mit Emma',
      en: 'Today',
    ));
    expect(NotebookLines.dayWith(DateTime(2026, 11, 30), 'Nico', now: now), (
      de: 'Am 30. November mit Nico',
      en: 'On 30 November',
    ));
    expect(NotebookLines.from('Im Supermarkt').de, 'Aus „Im Supermarkt“');
  });

  test('how much there is', () {
    expect(NotebookLines.words(1), (de: '1 Wort', en: '1 word'));
    expect(NotebookLines.words(14), (de: '14 Wörter', en: '14 words'));
    expect(NotebookLines.talks(1, 1), (
      de: '1 Gespräch, 1 Minute',
      en: '1 conversation, 1 minute',
    ));
    expect(NotebookLines.talks(12, 190), (
      de: '12 Gespräche, 190 Minuten',
      en: '12 conversations, 190 minutes',
    ));
  });

  test('what is practised: only what there is, a line never breaks in one', () {
    String plain(String text) => text.replaceAll('\u00a0', ' ');
    final all = NotebookLines.practice(3, 2, 1);
    expect(plain(all.de), '3 zum Üben, 2 werden besser, 1 geschafft');
    expect(plain(all.en), '3 to practise, 2 getting better, 1 mastered');
    expect(all.de.split(' '), hasLength(3));
    expect(plain(NotebookLines.practice(0, 1, 0).de), '1 wird besser');
    expect(NotebookLines.practice(0, 0, 0).de, '');
  });

  test('the first sentence of a recap', () {
    expect(firstSentence('Du warst am Hafen. Schön!'), 'Du warst am Hafen.');
    expect(firstSentence(' Ohne Punkt '), 'Ohne Punkt');
    expect(
      firstSentence('Um 5.30 Uhr geht es los. Gut.'), //
      'Um 5.30 Uhr geht es los.',
    );
    expect(firstSentence(' '), isNull);
    expect(firstSentence(null), isNull);
  });
}
