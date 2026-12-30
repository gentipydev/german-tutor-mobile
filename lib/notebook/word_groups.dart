import 'package:flutter/foundation.dart';

import 'notebook_models.dart';

/// Words that came together: with a topic, or on one day in the conversations
/// with one tutor.
@immutable
class WordGroup {
  const WordGroup(this.words, {this.topic});

  /// The newest first; never none.
  final List<NotebookWord> words;

  /// The topic they came with; null: a conversation's.
  final String? topic;

  /// When they came, and with whom ([NotebookWord.tutor]).
  DateTime get day => words.first.firstSeenAt;
  String? get tutor => words.first.tutor;
}

/// [words] in the groups they came in, the newest first.
///
/// [more]: older ones aren't loaded yet. The backend sends the words by when
/// they last came up: a word still to come can belong to any group that isn't
/// newer than the last one that is here. Those groups wait for it, so that none
/// grows in the middle of the page later.
List<WordGroup> wordGroups(List<NotebookWord> words, {bool more = false}) {
  final newest = [...words]..sort(_newestFirst);
  final groups = <Object, List<NotebookWord>>{};
  for (final word in newest) {
    final topic = _topicOf(word);
    (groups[topic ?? (_dayOf(word.firstSeenAt), word.tutor)] ??= []).add(word);
  }
  final all = [
    for (final MapEntry(:key, :value) in groups.entries)
      WordGroup(value, topic: key is String ? key : null),
  ];
  if (!more || words.isEmpty) return all;
  final last = words
      .map((word) => word.lastSeenAt)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  return [
    for (final group in all)
      if (group.topic == null
          ? _dayOf(group.day).isAfter(_dayOf(last))
          : group.day.isAfter(last))
        group,
  ];
}

/// The topic a word came with. (One that came in a conversation belongs to that
/// day, whatever topic it is from.)
String? _topicOf(NotebookWord word) =>
    word.source == WordSource.topic || word.talkId == null
    ? word.topicTitle
    : null;

DateTime _dayOf(DateTime at) {
  final local = at.toLocal();
  return DateTime(local.year, local.month, local.day);
}

int _newestFirst(NotebookWord a, NotebookWord b) {
  final day = b.firstSeenAt.compareTo(a.firstSeenAt);
  return day != 0 ? day : b.id.compareTo(a.id);
}
