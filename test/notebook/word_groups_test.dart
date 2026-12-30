import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/word_groups.dart';

/// The vocabulary's groups: what came together, by its day and tutor or by its
/// topic, the newest first.
void main() {
  NotebookWord word(
    int id,
    String lemma,
    DateTime first, {
    DateTime? last,
    String? tutor = 'emma',
    String? talk = 'talk',
    String? topic,
    WordSource source = WordSource.taught,
  }) => NotebookWord(
    id: id,
    lemma: lemma,
    firstSeenAt: first,
    lastSeenAt: last ?? first,
    tutor: tutor,
    talkId: talk,
    topicTitle: topic,
    source: source,
  );
  DateTime at(int day, [int hour = 18]) => DateTime(2026, 12, day, hour);
  List<List<String>> lemmas(List<WordGroup> groups) => [
    for (final group in groups) [for (final word in group.words) word.lemma],
  ];

  test('the words of a day with one tutor are a group, the newest first', () {
    final groups = wordGroups([
      word(1, 'Ofen', at(24, 9)),
      word(3, 'Kerze', at(25, 18)),
      word(2, 'Kuchen', at(24, 20)),
      word(4, 'Stern', at(25, 18)),
    ]);
    expect(lemmas(groups), [
      ['Stern', 'Kerze'],
      ['Kuchen', 'Ofen'], // two conversations of one day
    ]);
    expect(groups.map((group) => group.day.day), [25, 24]);
    expect(groups.map((group) => group.topic), [null, null]);
  });

  test('two tutors on one day are two groups', () {
    final groups = wordGroups([
      word(1, 'Ofen', at(24, 9), tutor: 'nico'),
      word(2, 'Kuchen', at(24, 20)),
    ]);
    expect(lemmas(groups), [
      ['Kuchen'],
      ['Ofen'],
    ]);
    expect(groups.map((group) => group.tutor), ['emma', 'nico']);
  });

  test('a topic\'s words are together, whatever day they came', () {
    final groups = wordGroups([
      word(
        1,
        'Tüte',
        at(20),
        talk: null,
        topic: 'Im Supermarkt',
        source: WordSource.topic,
      ),
      word(2, 'Ofen', at(22)),
      word(
        3,
        'Kasse',
        at(24),
        talk: null,
        topic: 'Im Supermarkt',
        source: WordSource.topic,
      ),
      // (Said in a conversation: it belongs to that day.)
      word(4, 'Brezel', at(22), topic: 'Beim Bäcker'),
    ]);
    expect(lemmas(groups), [
      ['Kasse', 'Tüte'],
      ['Brezel', 'Ofen'],
    ]);
    expect(groups.map((group) => group.topic), ['Im Supermarkt', null]);
  });

  test('while older words are to come, a group that may still grow waits', () {
    final words = [
      word(5, 'Stern', at(25)),
      word(4, 'Kerze', at(24, 20)),
      word(3, 'Ofen', at(24, 9)),
    ];
    expect(lemmas(wordGroups(words, more: true)), [
      ['Stern'],
    ]);
    expect(lemmas(wordGroups(words)), [
      ['Stern'],
      ['Kerze', 'Ofen'],
    ]);
    // An old word that came up again today: its first day may lack others.
    expect(
      lemmas(
        wordGroups([...words, word(1, 'Zug', at(3), last: at(25))], more: true),
      ),
      [
        ['Stern'],
      ],
    );
  });

  test('no words, no groups', () {
    expect(wordGroups(const []), isEmpty);
    expect(wordGroups(const [], more: true), isEmpty);
  });
}
