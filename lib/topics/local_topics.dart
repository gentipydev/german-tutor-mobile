import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../tutors/tutor_choice.dart';
import 'topic_api.dart';
import 'topic_models.dart';

/// The topics from the app itself (`TOPICS_LOCAL=true` in `.env`), for a
/// phone whose backend doesn't have the topics yet: [asset], each topic as
/// `GET /v1/topics/{id}` sends it, written from the backend's content
/// (german-tutor-backend `scripts/topics_app_data.py`).
///
/// The learner's results and the words they keep stay on this device, per
/// learner ([ownerId]): "Merken" here doesn't reach their notebook. Results
/// are folded as the backend folds them ([TopicProgress.fold]); a total
/// that isn't the topic's own is refused, as the backend refuses it.
class LocalTopics implements TopicSource {
  LocalTopics({
    required this.ownerId,
    required this.help,
    ChoiceStore? store,
    AssetBundle? bundle,
    DateTime Function()? clock,
  }) : _given = store,
       _bundle = bundle ?? rootBundle,
       _clock = clock ?? DateTime.now;

  static const asset = 'assets/topics/topics.json';

  final String ownerId;

  /// English help lines (an A0–A1 learner), as the backend would say.
  final bool help;
  final ChoiceStore? _given;

  /// The device's store, made when first needed (inside [_read] and [_write],
  /// so a device without one still shows the topics).
  late final ChoiceStore _store = _given ?? DeviceChoiceStore();
  final AssetBundle _bundle;
  final DateTime Function() _clock;

  List<Json>? _topics;

  String get _progressKey => 'topics.progress.$ownerId';
  String get _keptKey => 'topics.kept.$ownerId';

  Future<List<Json>> _all() async {
    if (_topics case final topics?) return topics;
    try {
      final json = jsonDecode(await _bundle.loadString(asset)) as Json;
      return _topics = [for (final t in json['topics'] as List) t as Json];
    } on Object catch (e) {
      throw TopicException(TopicFailure.server, 'the app\'s topics: $e');
    }
  }

  /// What the device holds under [key]; null if nothing (or it can't be
  /// read: the topics still show, without the results).
  Future<String?> _read(String key) async {
    try {
      return await _store.read(key);
    } on Object catch (e) {
      debugPrint('LocalTopics: reading $key: $e');
      return null;
    }
  }

  Future<void> _write(String key, String value) async {
    try {
      await _store.write(key, value);
    } on Object catch (e) {
      debugPrint('LocalTopics: keeping $key: $e');
    }
  }

  Future<Map<String, Json>> _progress() async {
    final raw = await _read(_progressKey);
    if (raw == null) return {};
    try {
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Json).entries)
          key: value as Json,
      };
    } on Object {
      return {};
    }
  }

  Future<Set<String>> _kept() async {
    final raw = await _read(_keptKey);
    if (raw == null) return {};
    try {
      return {for (final k in jsonDecode(raw) as List) '$k'};
    } on Object {
      return {};
    }
  }

  @override
  Future<TopicList> topics() async {
    final all = await _all();
    final progress = await _progress();
    return TopicList(
      help: help,
      topics: [
        for (final t in all)
          Topic.fromJson({...t, 'progress': progress[t['id']]}),
      ],
    );
  }

  Future<Json> _one(String id) async {
    for (final t in await _all()) {
      if (t['id'] == id) return t;
    }
    throw TopicException(TopicFailure.notFound, 'no topic $id');
  }

  @override
  Future<TopicDetail> topic(String id) async {
    final t = await _one(id);
    final kept = await _kept();
    final progress = await _progress();
    try {
      return TopicDetail.fromJson({
        ...t,
        'help': help,
        'progress': progress[id],
        'saved': [
          for (final k in kept)
            if (k.startsWith('$id/')) k.substring(id.length + 1),
        ],
      });
    } on FormatException catch (e) {
      throw TopicException(TopicFailure.server, 'topic $id: $e');
    }
  }

  @override
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  }) async {
    final t = await _one(id);
    if (total != t['questions'] || correct < 0 || correct > total) {
      throw TopicException(TopicFailure.server, '$correct of $total for $id');
    }
    final all = await _progress();
    final old = switch (all[id]) {
      final Json p => TopicProgress.fromJson(p),
      _ => null,
    };
    final now = TopicProgress.fold(old, correct, total, _clock());
    all[id] = now.toJson();
    await _write(_progressKey, jsonEncode(all));
    return FinishResult(
      progress: now,
      improved:
          old != null &&
          TopicProgress.better(correct, total, old.bestCorrect, old.bestTotal),
      first: old == null,
    );
  }

  @override
  Future<bool> keep(String id, String lemma) async {
    final words = (await topic(id)).words.map((w) => w.de);
    if (!words.contains(lemma)) {
      throw TopicException(TopicFailure.notFound, '$lemma isn\'t in $id');
    }
    final kept = await _kept();
    final added = kept.add('$id/$lemma');
    if (added) await _write(_keptKey, jsonEncode(kept.toList()));
    return added;
  }

  @override
  void close() {}
}
