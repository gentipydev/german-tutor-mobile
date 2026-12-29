// The ids learners' data points at (the backend session's IDS.md), on the
// app's side: with the content as pieces, every recording still finds its
// word or line, and every review card keeps its key.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';

List<TopicDetail> _details(String path) => [
  for (final t
      in (jsonDecode(File(path).readAsStringSync()) as Json)['topics'] as List)
    TopicDetail.fromJson(t as Json),
];

/// Every review key the content gives a learner who did everything.
List<String> _keys(List<TopicDetail> details) => [
  for (final item in reviewItems(
    units: [
      for (final d in details)
        if (d.topic.course != null)
          (topic: d.topic.withReported(Station.values.toSet()), detail: d),
    ],
  ))
    item.key,
];

void main() {
  setUp(() {
    useSound();
    GrammarSet.current = fixtureGrammar();
    addTearDown(() => GrammarSet.current = GrammarSet.none);
  });

  test('every recording is of a word or a line the content still has', () {
    final index = jsonDecode(
      File('assets/audio/units/emma/index.json').readAsStringSync(),
    ) as Json;
    final clips = (index['clips'] as Json).keys.toSet();
    expect(clips, hasLength(196)); // Emma's 92 words and 104 lines
    final wanted = <String>{};
    for (final detail in _details('test/pieces/topics.json')) {
      final id = detail.topic.id;
      if (notRecorded.contains(id)) continue;
      for (final word in detail.words) {
        if (word.id != null) wanted.add(UnitClips.wordKey(id, word.id!));
      }
      for (final line in detail.dialogue?.lines ?? const <DialogueLine>[]) {
        if (line.id != null) wanted.add(UnitClips.lineKey(id, line.id!));
      }
    }
    expect(wanted, clips);
  });

  test('a review card\'s key is what it was', () {
    final before = _keys(_details('test/topics/topics.json'));
    final after = _keys(_details('test/pieces/topics.json'));
    expect(after, before);
    expect(after.toSet().length, after.length);
    final kinds = <String, int>{};
    for (final key in after) {
      kinds.update(key.split(':').first, (n) => n + 1, ifAbsent: () => 1);
    }
    // The units' words, their learner's lines, their gaps and builds.
    expect(kinds['word'], 184);
    expect(kinds.keys.toSet(), {'word', 'line', 'gap', 'build'});
    // As the backend's tests compute it for the same content (FNV-1a of
    // "sentence|right option"): the hash is of the text, which didn't move.
    expect(after, contains('gap:hallo/00abb918'));
    expect(after, contains('word:hallo/name'));
    expect(after, contains('line:hallo/l2'));
  });

  test('a unit\'s grammar step still finds its card by its pattern', () {
    final patterns = <String>{};
    for (final detail in _details('test/pieces/topics.json')) {
      for (final step in detail.steps.whereType<GrammarStep>()) {
        expect(step.card, isNotNull, reason: detail.topic.id);
        patterns.add(step.card!.key);
      }
    }
    expect(patterns, hasLength(17));
  });
}
