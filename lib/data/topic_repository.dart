import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../course/local_marks.dart';
import '../course/station.dart';
import '../grammar/grammar.dart';
import '../grammar/path.dart';
import '../learner/learner_profile.dart';
import '../topics/topic_api.dart';
import '../topics/topic_models.dart';
import 'app_data.dart';
import 'content_store.dart';
import 'doc_store.dart';
import 'learner_repository.dart';
import 'outbox.dart';

/// What the topics keep on the phone, for their store to show at once
/// (TopicStore): the list and each topic's steps as last seen, with the
/// learner's results and kept words, changes on their way included.
abstract interface class TopicCache {
  /// Reads what's kept into memory (the first time).
  Future<void> warm();

  TopicList? get keptList;
  TopicDetail? keptDetail(String id);

  /// What's kept changed (an answer came, a change went or was refused).
  Stream<void> get changes;
}

/// A source whose writes go through the outbox: it sends them again
/// itself, so its store keeps none waiting.
abstract interface class QueuedWrites {}

/// The topics through the phone's database.
///
/// - **The topics themselves** are content, the same for everyone
///   (`GET /v1/content/topics`, versioned): loaded on first use, then only
///   when the backend's manifest (from the start-up call) names a new
///   version, with the version as its ETag.
/// - **The learner's part** (results, kept words, English help) is one call,
///   `GET /v1/me/topics`, kept with its ETag.
/// - **A finished training, a station done and "Merken"** go through the
///   outbox: shown at once (folded as the backend folds it), sent with a
///   key; the backend's answer replaces the phone's fold (the server wins),
///   a refusal takes it back.
///
/// The content is the set `topics.v3` (the course, 2026-12-17: every step
/// kind and each unit's `course`). Until the phone has it (the first start
/// after an update, offline), what it kept as `topics.v2` is shown.
///
/// With an older backend (no content routes), the old ones are read
/// (`GET /v1/topics`, then each topic) and split the same way.
class TopicRepository
    implements TopicSource, TopicCache, QueuedWrites, LocalMarks, KeptRuns {
  TopicRepository(this._data, this.owner);

  final AppData _data;

  /// Whose results and kept words: never another's.
  final String owner;

  /// The content set the phone keeps: everything (the course), as the
  /// manifest names it.
  static const set = 'topics.v3';

  /// The set an app from before the course kept: shown until [set] is here.
  static const setBefore = 'topics.v2';

  /// The grammar cards (the course's phase 4), kept like the topics: read
  /// into [GrammarSet.current] as the topics are warmed (a unit's Grammatik
  /// is a station only with its card on the phone), fetched again when the
  /// manifest names a new version. Since 2026-12-21 with each rule's scene
  /// and practice ([grammarQuery]).
  static const grammarSet = 'grammar.v2';
  static const grammarPath = '/v1/content/grammar';
  static const grammarQuery = {'v': '2'};

  /// The set before it: shown until [grammarSet] is here, and all there is
  /// from a backend that doesn't name that yet.
  static const grammarSetBefore = 'grammar';

  /// Which rule each unit exercise tests (2026-12-21), kept and fetched the
  /// same way, into [GrammarPath.current]: a few kilobytes, one item.
  static const pathSet = 'grammar.path';
  static const pathPath = '/v1/content/path';
  static const mineKey = 'topics.mine';

  /// What this phone has shown the learner ([LocalMarks]): theirs, never
  /// sent.
  static const localKey = 'course.local';
  static const _legacy = 'legacy';

  /// The learner's topic changes still waiting, oldest first.
  var _pending = <_Change>[];
  final _changes = StreamController<void>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];
  Future<void>? _warming;

  DocStore? get _docs => _data.docsFor(owner);
  bool _guard() => _data.currentUser() == owner && _data.owner == owner;
  TopicApi get _api => TopicApi(api: _data.api);

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> warm() => _warming ??= () async {
    try {
      await _data.claim(owner);
      if (await _data.content.read(set) == null) {
        await _data.content.read(setBefore);
      }
      _useGrammar(await _keptGrammar());
      _usePath(await _data.content.read(pathSet));
      await _loadPending();
      _subscriptions.add(
        _data.outbox.changes.listen((_) async {
          await _loadPending();
          _changed();
        }),
      );
      _subscriptions.add(
        _data.manifestChanged.listen((_) {
          unawaited(_ensureGrammar());
          unawaited(_ensurePath());
        }),
      );
      final docs = _docs;
      if (docs != null) {
        _subscriptions.add(
          docs.changes.listen((key) {
            if (key == mineKey) _changed();
          }),
        );
      }
    } catch (e) {
      debugPrint('TopicRepository: nothing kept on the phone ($e)');
    }
  }();

  Future<void> _loadPending() async {
    if (_data.owner != owner) return;
    final ops = await _data.outbox.waiting(owner);
    _pending = [
      for (final o in ops)
        if (o.kind == OpKind.topicFinish ||
            o.kind == OpKind.topicKeep ||
            o.kind == OpKind.stationDone)
          _Change.of(o.id, o.kind, o.path, o.body, o.createdAt),
    ];
  }

  /// Wired once the database is open: the backend's answer to a topic
  /// change becomes what the phone keeps.
  static void attach(AppData data, Outbox outbox) {
    outbox.onSent[OpKind.topicFinish] = (settled) async {
      final docs = data.docsFor(settled.op.owner);
      final id = _Change.topicOf(settled.op.path);
      final progress = settled.answer?['progress'];
      if (docs == null || id == null || progress is! Map) return;
      await _updateMine(docs, id, (t) => t['progress'] = progress);
    };
    outbox.onSent[OpKind.topicKeep] = (settled) async {
      final docs = data.docsFor(settled.op.owner);
      final id = _Change.topicOf(settled.op.path);
      final lemma = settled.body['lemma'];
      if (docs == null || id == null || lemma is! String) return;
      await _updateMine(docs, id, (t) {
        final saved = [...?(t['saved'] as List?)];
        if (!saved.contains(lemma)) saved.add(lemma);
        t['saved'] = saved;
      });
    };
    outbox.onSent[OpKind.stationDone] = (settled) async {
      final docs = data.docsFor(settled.op.owner);
      final id = _Change.topicOf(settled.op.path);
      final station = settled.body['station'];
      if (docs == null || id == null || station is! String) return;
      await _updateMine(docs, id, (t) {
        final stations = <String, dynamic>{...?(t['stations'] as Map?)};
        stations[station] = settled.answer?['done_at'] ?? settled.body['at'];
        t['stations'] = stations;
      });
    };
  }

  static Future<void> _updateMine(
    DocStore docs,
    String id,
    void Function(Json topic) change,
  ) async {
    final kept = docs.peek(mineKey);
    final mine = kept == null
        ? <String, dynamic>{'help': false, 'topics': <dynamic>[]}
        : jsonDecode(jsonEncode(kept.json)) as Json;
    final topics = (mine['topics'] as List).cast<Json>();
    var topic = topics.where((t) => t['id'] == id).firstOrNull;
    if (topic == null) {
      topic = <String, dynamic>{
        'id': id,
        'progress': null,
        'saved': <dynamic>[],
      };
      topics.add(topic);
    }
    change(topic);
    // Changed here: its ETag no longer says what the phone has.
    await docs.write(mineKey, mine);
  }

  // ---- Reading -------------------------------------------------------------------

  /// Without a database (it couldn't open): straight to the backend.
  bool get _direct => !_data.usable;

  @override
  Future<TopicList> topics() async {
    await warm();
    if (_direct) return _api.topics();
    await _ensureContent();
    await _ensureGrammar();
    await _ensurePath();
    try {
      await _refreshMine();
    } on ApiException catch (e) {
      if (keptList == null || e.kind == ApiFailure.signIn) rethrow;
      debugPrint('TopicRepository: the learner\'s part as kept ($e)');
    }
    return keptList ??
        (throw const ApiException(ApiFailure.server, 'No topics.'));
  }

  @override
  Future<TopicDetail> topic(String id) async {
    await warm();
    if (_direct) return _api.topic(id);
    if (_data.content.peek(set) == null) await _ensureContent();
    return keptDetail(id) ??
        (throw ApiException(ApiFailure.notFound, 'No topic $id.'));
  }

  /// The topics, loaded on first use and again when the manifest names a
  /// newer version.
  Future<void> _ensureContent() async {
    final kept = _data.content.peek(set) ?? await _data.content.read(set);
    final wanted = _data.manifest[set];
    if (kept != null && (wanted == null || wanted == kept.version)) return;
    if (kept?.version == _legacy && wanted == null) return;
    try {
      final answer = await _api.api.get(
        TopicApi.contentPath,
        query: TopicApi.contentQuery,
        etag: kept == null || kept.version == _legacy
            ? null
            : '"${kept.version}"',
        guard: _guard,
      );
      if (answer.notModified && kept != null) {
        await _data.content.checked(set);
        return;
      }
      final json = answer.json!;
      await _data.content.put(set, '${json['version']}', [
        for (final t in json['topics'] as List) t as Json,
      ]);
    } on ApiException catch (e) {
      if (e.kind == ApiFailure.notFound) return _readOldRoutes();
      if (kept != null) {
        debugPrint('TopicRepository: the topics as kept ($e)');
        return;
      }
      rethrow;
    }
  }

  /// The grammar cards, loaded on first use and again when the manifest
  /// names a newer version. Never in the way of the topics: without them
  /// (offline the first time, an older backend) the Grammatik stations are
  /// left out until they come.
  Future<void> _ensureGrammar() => _grammarComing ??= _readGrammar()
      .whenComplete(() => _grammarComing = null);
  Future<void>? _grammarComing;

  Future<void> _readGrammar() async {
    try {
      final kept = await _keptGrammar();
      if (kept != null && _useGrammar(kept)) _changed();
      // (A manifest that names neither: an older backend, or not asked yet;
      // its coming brings us back here. One without the newer set, when the
      // phone has it already: that stays.)
      final manifest = _data.manifest;
      final set = manifest.containsKey(grammarSet)
          ? grammarSet
          : grammarSetBefore;
      if (set != grammarSet && _data.content.peek(grammarSet) != null) return;
      final wanted = manifest[set];
      final had = _data.content.peek(set);
      if (wanted == null || wanted == had?.version) return;
      final answer = await _data.api.get(
        grammarPath,
        query: set == grammarSet ? grammarQuery : null,
        etag: had == null ? null : '"${had.version}"',
        guard: _guard,
      );
      if (answer.notModified && had != null) {
        return await _data.content.checked(set);
      }
      final json = answer.json!;
      final put = await _data.content.put(set, '${json['version']}', [
        for (final c in json['cards'] as List) c as Json,
      ], idOf: (c) => '${c['key']}');
      if (_useGrammar(put)) _changed();
    } catch (e) {
      debugPrint('TopicRepository: the grammar cards as kept ($e)');
    }
  }

  /// The grammar cards the phone has: with their scenes, else as before.
  Future<ContentSnapshot?> _keptGrammar() async =>
      await _data.content.read(grammarSet) ??
      await _data.content.read(grammarSetBefore);

  /// Makes [kept] the app's grammar cards; true if they changed.
  static bool _useGrammar(ContentSnapshot? kept) {
    if (kept == null || GrammarSet.current.version == kept.version) {
      return false;
    }
    GrammarSet.current = GrammarSet.fromItems(kept.version, kept.items);
    return true;
  }

  /// The grammar path, as the cards: fetched when the manifest names a
  /// version the phone doesn't have, never in the way of anything. A backend
  /// that names none leaves what is there.
  Future<void> _ensurePath() =>
      _pathComing ??= _readPath().whenComplete(() => _pathComing = null);
  Future<void>? _pathComing;

  Future<void> _readPath() async {
    try {
      final had = await _data.content.read(pathSet);
      if (_usePath(had)) _changed();
      final wanted = _data.manifest[pathSet];
      if (wanted == null || wanted == had?.version) return;
      final answer = await _data.api.get(
        pathPath,
        etag: had == null ? null : '"${had.version}"',
        guard: _guard,
      );
      if (answer.notModified && had != null) {
        return await _data.content.checked(pathSet);
      }
      final json = answer.json!;
      final put = await _data.content.put(pathSet, '${json['version']}', [
        json,
      ], idOf: (_) => 'path');
      if (_usePath(put)) _changed();
    } catch (e) {
      debugPrint('TopicRepository: the grammar path as kept ($e)');
    }
  }

  /// Makes [kept] the app's path; true if it changed.
  static bool _usePath(ContentSnapshot? kept) {
    final json = kept?.items.firstOrNull;
    if (json == null || GrammarPath.current.version == kept!.version) {
      return false;
    }
    GrammarPath.current = GrammarPath.fromJson(json);
    return true;
  }

  Future<void> _refreshMine() async {
    final docs = _docs;
    if (docs == null) return;
    if (_data.content.peek(set)?.version == _legacy) return _readOldRoutes();
    final kept = docs.peek(mineKey);
    try {
      final answer = await _data.api.get(
        TopicApi.minePath,
        etag: kept?.etag,
        guard: _guard,
      );
      if (!answer.notModified) {
        await docs.write(mineKey, answer.json!, etag: answer.etag);
      }
    } on ApiException catch (e) {
      if (e.kind == ApiFailure.notFound) return _readOldRoutes();
      rethrow;
    }
  }

  /// An older backend: the list (with the learner's results and help), then
  /// each topic (with its steps and kept words), split into content and the
  /// learner's part.
  Future<void> _readOldRoutes() async {
    final list = (await _data.api.get(TopicApi.listPath, guard: _guard)).json!;
    final items = <Json>[];
    final mine = <Json>[];
    for (final t in list['topics'] as List) {
      final id = '${(t as Json)['id']}';
      final detail = (await _data.api.get(
        TopicApi.path(id),
        guard: _guard,
      )).json!;
      items.add({
        for (final MapEntry(:key, :value) in detail.entries)
          if (!const {'help', 'saved', 'progress'}.contains(key)) key: value,
      });
      mine.add({
        'id': id,
        'progress': t['progress'],
        'saved': detail['saved'] ?? [],
      });
    }
    await _data.content.put(set, _legacy, items);
    await _docs?.write(mineKey, {'help': list['help'] == true, 'topics': mine});
  }

  // ---- What's kept, at once ------------------------------------------------------

  /// The learner's part with the changes still waiting folded in.
  ({
    bool help,
    Map<String, TopicProgress> progress,
    Map<String, Set<String>> saved,
    Map<String, Set<Station>> stations,
  })
  _mine() {
    final json = _docs?.peek(mineKey)?.json;
    final progress = <String, TopicProgress>{};
    final saved = <String, Set<String>>{};
    final stations = <String, Set<Station>>{};
    for (final t in switch (json?['topics']) {
      final List<dynamic> l => l,
      _ => const <dynamic>[],
    }) {
      if (t is! Json) continue;
      final id = '${t['id']}';
      if (t['progress'] case final Json p) {
        progress[id] = TopicProgress.fromJson(p);
      }
      saved[id] = {
        for (final w in switch (t['saved']) {
          final List<dynamic> l => l,
          _ => const <dynamic>[],
        })
          '$w',
      };
      if (t['stations'] case final Map<dynamic, dynamic> done) {
        stations[id] = {for (final key in done.keys) ?Station.fromWire(key)};
      }
    }
    for (final change in _pending) {
      switch (change) {
        case _Change(
          kind: OpKind.topicFinish,
          :final topic,
          :final body,
          :final at,
        ):
          final correct = body['correct'], total = body['total'];
          if (correct is int && total is int) {
            progress[topic] = TopicProgress.fold(
              progress[topic],
              correct,
              total,
              at,
            );
          }
        case _Change(kind: OpKind.topicKeep, :final topic, :final body):
          if (body['lemma'] case final String lemma) {
            (saved[topic] ??= {}).add(lemma);
          }
        case _Change(kind: OpKind.stationDone, :final topic, :final body):
          if (Station.fromWire(body['station']) case final station?) {
            (stations[topic] ??= {}).add(station);
          }
        default:
      }
    }
    return (
      help: _help(json),
      progress: progress,
      saved: saved,
      stations: stations,
    );
  }

  /// English help, as the backend says; before it has said, as it decides
  /// (A0 and A1) from the profile the phone has.
  /// The topics as the phone has them: the course's set, or until that is
  /// here what an app from before the course kept.
  ContentSnapshot? get _content =>
      _data.content.peek(set) ?? _data.content.peek(setBefore);

  bool _help(Json? mine) {
    if (mine?['help'] case final bool help) return help;
    final level = CefrLevel.fromWire(
      _docs?.peek(LearnerRepository.meKey)?.json['level'],
    );
    return level == CefrLevel.a0 || level == CefrLevel.a1;
  }

  @override
  TopicList? get keptList {
    final content = _data.usable ? _content : null;
    if (content == null) return null;
    final mine = _mine();
    return TopicList(
      help: mine.help,
      topics: [
        for (final item in content.items)
          if (_readable(item) case final topic?)
            topic
                .withProgress(mine.progress['${item['id']}'])
                .withReported(mine.stations['${item['id']}'] ?? const {}),
      ],
    );
  }

  /// A kept topic, or null for one this app can't show (a later format, a
  /// broken one): it's left out, the rest still show.
  static Topic? _readable(Json item) {
    if (TopicFormat.parse(item['format']) == null) return null;
    try {
      return Topic.fromJson(item);
    } on FormatException {
      return null;
    }
  }

  @override
  TopicDetail? keptDetail(String id) {
    final content = _data.usable ? _content : null;
    final item = content?.items.where((t) => t['id'] == id).firstOrNull;
    if (item == null) return null;
    final mine = _mine();
    try {
      final detail = TopicDetail.fromJson({
        ...item,
        'help': mine.help,
        'saved': [...?mine.saved[id]],
      });
      return detail.withTopic(
        detail.topic
            .withProgress(mine.progress[id])
            .withReported(mine.stations[id] ?? const {}),
      );
    } on FormatException {
      return null;
    }
  }

  // ---- What this phone has shown (never sent) ------------------------------------

  Json get _local => _docs?.peek(localKey)?.json ?? const {};

  @override
  Set<String> get checksShown => {
    if (_local['checks'] case final List<dynamic> ids)
      for (final id in ids) '$id',
  };

  @override
  bool get peeked => _local['peeked'] == true;

  @override
  Future<void> showChecks(Iterable<String> ids) async {
    final all = {...checksShown, ...ids};
    if (all.length == checksShown.length) return;
    await _docs?.write(localKey, {..._local, 'checks': all.toList()});
  }

  @override
  Future<void> markPeeked() async {
    if (peeked) return;
    await _docs?.write(localKey, {..._local, 'peeked': true});
  }

  @override
  String? get goalDay => switch (_local['goal']) {
    final String day => day,
    _ => null,
  };

  @override
  Future<void> markGoalDay(String day) async {
    if (goalDay == day) return;
    await _docs?.write(localKey, {..._local, 'goal': day});
  }

  @override
  Json? runOf(String topic) => switch (_local['runs']) {
    final Map<dynamic, dynamic> runs => switch (runs[topic]) {
      final Json run => run,
      _ => null,
    },
    _ => null,
  };

  @override
  Future<void> keepRun(String topic, Json? run) async {
    final runs = <String, dynamic>{
      if (_local['runs'] case final Map<dynamic, dynamic> kept)
        for (final MapEntry(:key, :value) in kept.entries) '$key': value,
    };
    if (run == null) {
      if (runs.remove(topic) == null) return;
    } else {
      runs[topic] = run;
    }
    await _docs?.write(localKey, {..._local, 'runs': runs});
  }

  // ---- Writing -------------------------------------------------------------------

  /// Kept and shown at once (folded as the backend folds it), sent through
  /// the outbox. Its first try: the backend's answer; or an [ApiException]
  /// that keeps it waiting (it goes later) or refused it (taken back).
  @override
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  }) async {
    await warm();
    if (_direct) return _api.finish(id, correct: correct, total: total);
    final queued = await _queue(OpKind.topicFinish, TopicApi.progressPath(id), {
      'correct': correct,
      'total': total,
    });
    return FinishResult.fromJson(await queued.sent);
  }

  /// Kept and shown at once, sent through the outbox; never throws (one the
  /// backend refuses is taken back by the queue).
  @override
  Future<void> stationDone(String id, Station station, DateTime at) async {
    await warm();
    if (_direct) return _api.stationDone(id, station, at);
    final queued = await _queue(
      OpKind.stationDone,
      TopicApi.stationsPath(id),
      TopicApi.stationBody(station, at),
    );
    unawaited(queued.sent.then((_) {}, onError: (_) {}));
  }

  Future<Queued> _queue(String kind, String path, Json body) async {
    await warm();
    final queued = await _data.outbox.add(
      kind: kind,
      method: 'POST',
      path: path,
      body: body,
    );
    await _loadPending();
    _changed();
    return queued;
  }

  void _changed() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  void close() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    unawaited(_changes.close());
  }
}

/// A topic change waiting in the outbox.
class _Change {
  const _Change(this.kind, this.topic, this.body, this.at);

  static _Change of(
    int id,
    String kind,
    String path,
    String body,
    DateTime at,
  ) => _Change(kind, topicOf(path) ?? '', jsonDecode(body) as Json, at);

  final String kind, topic;
  final Json body;
  final DateTime at;

  /// The topic a `/v1/topics/{id}/…` path is about.
  static String? topicOf(String path) {
    final parts = path.split('/');
    final i = parts.indexOf('topics');
    if (i < 0 || i + 1 >= parts.length) return null;
    return Uri.decodeComponent(parts[i + 1]);
  }
}
