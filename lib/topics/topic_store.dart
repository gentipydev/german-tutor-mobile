import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../learner/learner_profile.dart';
import 'local_topics.dart';
import 'topic_api.dart';
import 'topic_models.dart';

/// The topics page's data, for one signed-in learner ([ownerId]), kept for
/// the app run so the page opens at once the next time and refreshes behind.
///
/// - [load] reads the list, then each topic's steps in the background, so a
///   topic opens without a wait.
/// - [finished] shows a finished training's result at once (folded as the
///   backend folds it) and sends it; one that couldn't be sent is sent again
///   at the next [load].
/// - [keep] ("Merken") shows the word as kept at once, and takes it back if
///   the backend couldn't keep it.
class TopicStore extends ChangeNotifier {
  TopicStore(this._source, {required this.ownerId, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// The backend's topics; with `TOPICS_LOCAL=true` in `.env`, the app's own,
  /// results kept on the device ([LocalTopics]), with English help for an
  /// A0–A1 [level] as the backend would give it.
  factory TopicStore.forLearner(String ownerId, {CefrLevel? level}) =>
      TopicStore(
        Env.topicsLocal
            ? LocalTopics(
                ownerId: ownerId,
                help: level == CefrLevel.a0 || level == CefrLevel.a1,
              )
            : TopicApi(),
        ownerId: ownerId,
      );

  final TopicSource _source;
  final DateTime Function() _clock;

  /// The signed-in user these belong to: never shown to another.
  final String ownerId;

  TopicList? _list;
  bool _loading = false;
  TopicException? _error;
  final _details = <String, TopicDetail>{};
  final _detailErrors = <String, TopicException>{};
  final _fetching = <String, Future<TopicDetail?>>{};
  final _pending = <String, ({int correct, int total})>{};
  bool _disposed = false;

  /// The topics, once read (kept while a refresh runs or fails).
  TopicList? get list => _list;
  bool get loading => _loading;

  /// The last list read's failure; null once one worked.
  TopicException? get error => _error;

  /// English help lines (A0–A1), as the backend says.
  bool get help => _list?.help ?? false;

  TopicDetail? detailOf(String id) => _details[id];
  TopicException? detailError(String id) => _detailErrors[id];

  Topic? topicOf(String id) {
    for (final t in _list?.topics ?? const <Topic>[]) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Reads the list (again), then the topics' steps behind it.
  Future<void> load() async {
    if (_loading || _disposed) return;
    _loading = true;
    _notify();
    try {
      final read = await _source.topics();
      if (_disposed) return;
      _error = null;
      _list = _withPending(read);
    } on TopicException catch (e) {
      _error = e;
    } finally {
      _loading = false;
      _notify();
    }
    if (_list == null || _disposed) return;
    unawaited(_sendPending());
    for (final topic in _list!.topics) {
      if (!_details.containsKey(topic.id)) await open(topic.id);
      if (_disposed) return;
    }
  }

  /// [id]'s steps: kept, or read now (null if that failed: [detailError]).
  Future<TopicDetail?> open(String id) {
    if (_details[id] case final detail?) return Future.value(detail);
    return _fetching[id] ??= () async {
      try {
        final detail = await _source.topic(id);
        if (_disposed) return null;
        _details[id] = detail;
        _detailErrors.remove(id);
        return detail;
      } on TopicException catch (e) {
        _detailErrors[id] = e;
        return null;
      } finally {
        _fetching.remove(id);
        _notify();
      }
    }();
  }

  /// A training of [id] was finished with [correct] of [total]: the list
  /// shows it at once; the backend's answer, or null if it couldn't be
  /// sent (then it's sent again at the next [load]).
  Future<FinishResult?> finished(String id, int correct, int total) async {
    _fold(id, correct, total);
    _pending[id] = (correct: correct, total: total);
    _notify();
    return _send(id);
  }

  Future<FinishResult?> _send(String id) async {
    final score = _pending[id];
    if (score == null) return null;
    try {
      final result = await _source.finish(
        id,
        correct: score.correct,
        total: score.total,
      );
      if (_disposed) return result;
      if (identical(_pending[id], score)) _pending.remove(id);
      _setProgress(id, result.progress);
      return result;
    } on TopicException catch (e) {
      debugPrint('TopicStore: sending $id failed: $e');
      // Refused (it can't be right): sending it again wouldn't help.
      if (e.kind == TopicFailure.notFound || e.kind == TopicFailure.server) {
        if (identical(_pending[id], score)) _pending.remove(id);
      }
      return null;
    }
  }

  Future<void> _sendPending() async {
    for (final id in _pending.keys.toList()) {
      await _send(id);
      if (_disposed) return;
    }
  }

  /// A fresh list with what's still to be sent folded in, so a result never
  /// disappears from the page while it waits.
  TopicList _withPending(TopicList read) {
    if (_pending.isEmpty) return read;
    return TopicList(
      help: read.help,
      topics: [
        for (final t in read.topics)
          if (_pending[t.id] case final p?)
            t.withProgress(
              TopicProgress.fold(t.progress, p.correct, p.total, _clock()),
            )
          else
            t,
      ],
    );
  }

  void _fold(String id, int correct, int total) {
    final topic = topicOf(id);
    if (topic == null) return;
    _setProgress(
      id,
      TopicProgress.fold(topic.progress, correct, total, _clock()),
    );
  }

  void _setProgress(String id, TopicProgress progress) {
    final list = _list;
    if (list == null) return;
    _list = TopicList(
      help: list.help,
      topics: [
        for (final t in list.topics) t.id == id ? t.withProgress(progress) : t,
      ],
    );
    _notify();
  }

  /// Whether [lemma] of [id] is kept in the learner's notebook.
  bool kept(String id, String lemma) =>
      _details[id]?.saved.contains(lemma) ?? false;

  /// "Merken": [lemma] of [id] shows as kept at once. True once the backend
  /// has it (or had it already); false if it couldn't, and it's taken back.
  Future<bool> keep(String id, String lemma) async {
    final detail = _details[id];
    if (detail == null) return false;
    if (detail.saved.contains(lemma)) return true;
    _setSaved(id, {...detail.saved, lemma});
    try {
      await _source.keep(id, lemma);
      return true;
    } on TopicException catch (e) {
      debugPrint('TopicStore: keeping $lemma failed: $e');
      final now = _details[id];
      if (now != null) _setSaved(id, {...now.saved}..remove(lemma));
      return false;
    }
  }

  void _setSaved(String id, Set<String> saved) {
    final detail = _details[id];
    if (detail == null || _disposed) return;
    _details[id] = TopicDetail(
      topic: detail.topic,
      help: detail.help,
      steps: detail.steps,
      saved: saved,
    );
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _source.close();
    super.dispose();
  }
}
