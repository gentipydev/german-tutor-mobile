import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// What the backend sends: every topic as `GET /v1/topics/{id}` answers
/// (`test/topics/topics.json`, written from the backend's response models
/// by its scripts/topics_app_data.py), with the learner's own fields added.
List<Json> _topics() => [
  for (final t
      in (jsonDecode(File('test/topics/topics.json').readAsStringSync())
              as Json)['topics']
          as List)
    t as Json,
];

/// The four topics, with [help] and results as asked.
Json listJson({bool help = false, Map<String, Json> progress = const {}}) => {
  'help': help,
  'topics': [
    for (final t in _topics())
      {...t, 'progress': progress[t['id']]}..remove('steps'),
  ],
};

Json detailJson(
  String id, {
  bool help = false,
  List<String> saved = const [],
}) => {
  ..._topics().firstWhere((t) => t['id'] == id),
  'help': help,
  'saved': saved,
  'progress': null,
};

Json progressJson(int best, int last, {int total = 14, int times = 1}) => {
  'best_correct': best,
  'best_total': total,
  'last_correct': last,
  'last_total': total,
  'times_done': times,
  'first_done_at': '2026-12-15T10:00:00+00:00',
  'last_done_at': '2026-12-15T10:00:00+00:00',
};

/// Stands in for the backend: the fixtures, the results sent, the words
/// kept; it can fail on request and answer late.
class FakeTopics implements TopicSource {
  FakeTopics({this.help = false, this.delay = Duration.zero});

  final bool help;
  Duration delay;
  final Map<String, Json> progress = {};
  final Set<String> kept = {};
  final List<(String, int, int)> finished = [];
  final List<(String, String)> keeps = [];
  int listReads = 0;
  final Map<String, int> topicReads = {};
  TopicException? failing, failingFinish, failingKeep, failingTopic;
  bool closed = false;

  Future<T> _answer<T>(T Function() value, [TopicException? failure]) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (failure != null) throw failure;
    return value();
  }

  @override
  Future<TopicList> topics() {
    listReads++;
    return _answer(
      () => TopicList.fromJson(listJson(help: help, progress: progress)),
      failing,
    );
  }

  @override
  Future<TopicDetail> topic(String id) {
    topicReads[id] = (topicReads[id] ?? 0) + 1;
    return _answer(() {
      final json = detailJson(
        id,
        help: help,
        saved: [
          for (final k in kept)
            if (k.startsWith('$id/')) k.substring(id.length + 1),
        ],
      );
      json['progress'] = progress[id];
      return TopicDetail.fromJson(json);
    }, failing ?? failingTopic);
  }

  @override
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  }) => _answer(() {
    finished.add((id, correct, total));
    final old = progress[id];
    final oldBest = old == null ? -1 : old['best_correct'] as int;
    final best = correct > oldBest ? correct : oldBest;
    progress[id] = progressJson(
      best,
      correct,
      times: old == null ? 1 : (old['times_done'] as int) + 1,
    );
    return FinishResult.fromJson({
      'progress': progress[id],
      'improved': old != null && correct > oldBest,
      'first': old == null,
    });
  }, failing ?? failingFinish);

  @override
  Future<bool> keep(String id, String lemma) => _answer(() {
    keeps.add((id, lemma));
    return kept.add('$id/$lemma');
  }, failing ?? failingKeep);

  @override
  void close() => closed = true;
}
