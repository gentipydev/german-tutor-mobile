import 'dart:async';

import 'package:flutter/foundation.dart';

import '../course/local_marks.dart';
import '../course/station.dart';
import '../data/app_data.dart';
import '../data/topic_repository.dart';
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
/// - [stationDone] marks a station of a topic as done at once and sends it;
///   one that couldn't be sent is sent again at the next [load].
///
/// With a source that keeps the topics on the phone ([TopicCache]), the page
/// opens at once with what was kept (offline too), and follows what the
/// phone keeps as answers arrive; a source whose writes go through the
/// outbox ([QueuedWrites]) sends them again itself, so nothing waits here.
class TopicStore extends ChangeNotifier {
  TopicStore(this._source, {required this.ownerId, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    if (_source case final TopicCache cache) {
      _following = cache.changes.listen((_) => _fromCache());
    }
  }

  /// The backend's topics, with the learner's results and kept words, and
  /// English help for an A0–A1 learner as it decides; kept on the phone with
  /// [data] (without it, the backend's alone).
  factory TopicStore.forLearner(String ownerId, {AppData? data}) => TopicStore(
    data == null || data.failed
        ? TopicApi(api: data?.api)
        : data.topicsFor(ownerId),
    ownerId: ownerId,
  );

  final TopicSource _source;
  final DateTime Function() _clock;

  /// What this phone has already shown the learner (the checks drawn, the
  /// one-time peek): the phone's own with a source that keeps things there,
  /// else this run's.
  late final LocalMarks marks = switch (_source) {
    final LocalMarks kept => kept,
    _ => MemoryMarks(),
  };

  /// The units' goes kept between visits: on the phone with a source that
  /// keeps things there, else for this run.
  late final KeptRuns runs = switch (_source) {
    final KeptRuns kept => kept,
    _ => MemoryRuns(),
  };

  /// The signed-in user these belong to: never shown to another.
  final String ownerId;

  TopicList? _list;
  bool _loading = false;
  ApiException? _error;
  final _details = <String, TopicDetail>{};
  final _detailErrors = <String, ApiException>{};
  final _fetching = <String, Future<TopicDetail?>>{};
  final _pending = <String, ({int correct, int total})>{};

  /// Stations done that couldn't be sent yet (a source without a queue).
  final _stationsPending = <(String, Station), DateTime>{};
  bool _disposed = false;
  StreamSubscription<void>? _following;

  bool get _queued => _source is QueuedWrites;

  /// What the phone keeps, in place of what's shown (after a change went,
  /// was refused, or an answer came).
  void _fromCache() {
    if (_disposed) return;
    final cache = _source as TopicCache;
    final list = cache.keptList;
    if (list != null) _list = list;
    for (final id in [..._details.keys]) {
      if (cache.keptDetail(id) case final detail?) _details[id] = detail;
    }
    _notify();
  }

  /// Whether the learner gets the course (the backend's switch for their
  /// level; the gate says, and says again when the level changes). Without
  /// it the topics are as the app showed them before the course: their
  /// classic steps alone ([TopicDetail.outsideCourse]), no Hören, no
  /// listening exercises.
  bool get course => _course;
  bool _course = false;
  set course(bool on) => setCourse(on);

  /// [course], told; [notify] false from within a build that reads the
  /// store right after (its page is built anew anyway).
  void setCourse(bool on, {bool notify = true}) {
    if (on == _course) return;
    _course = on;
    if (notify) _notify();
  }

  /// The learner's tutor (the gate says): with the course, a unit's Probe
  /// is a station where this tutor has recorded its lines
  /// ([Topic.forTutor]).
  String? get tutor => _tutor;
  String? _tutor;

  /// [tutor], told; [notify] as for [setCourse].
  void setTutor(String? tutor, {bool notify = true}) {
    if (tutor == _tutor) return;
    _tutor = tutor;
    if (notify) _notify();
  }

  /// [_list] as shown, made once per list read, switch and tutor.
  TopicList? _shownList;
  TopicList? _shownFrom;
  bool? _shownCourse;
  String? _shownTutor;

  /// The topics, once read (kept while a refresh runs or fails).
  TopicList? get list {
    final list = _list;
    if (list == null) return list;
    if (!identical(list, _shownFrom) ||
        _shownCourse != _course ||
        _shownTutor != _tutor) {
      _shownFrom = list;
      _shownCourse = _course;
      _shownTutor = _tutor;
      _shownList = TopicList(
        help: list.help,
        topics: [
          for (final t in list.topics)
            _course ? t.forTutor(_tutor) : t.outsideCourse(),
        ],
      );
    }
    return _shownList;
  }

  bool get loading => _loading;

  /// The last list read's failure; null once one worked.
  ApiException? get error => _error;

  /// English help lines (A0–A1), as the backend says.
  bool get help => _list?.help ?? false;

  TopicDetail? detailOf(String id) => switch (_details[id]) {
    final detail? when !_course => detail.outsideCourse(),
    final detail => detail,
  };
  ApiException? detailError(String id) => _detailErrors[id];

  /// [id]'s steps as the phone has them, without asking the backend (the
  /// review, the level check): what was opened, else what's kept; null if
  /// neither.
  TopicDetail? stepsOf(String id) {
    if (detailOf(id) case final detail?) return detail;
    if (_source case final TopicCache cache) {
      if (cache.keptDetail(id) case final detail?) {
        _details[id] = detail;
        return detailOf(id);
      }
    }
    return null;
  }

  Topic? topicOf(String id) {
    for (final t in list?.topics ?? const <Topic>[]) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Gone (its learner signed out, or another signed in): nothing is sent
  /// through it any more.
  bool get isDisposed => _disposed;

  /// Reads the list (again), then the topics' steps behind it.
  Future<void> load() async {
    if (_loading || _disposed) return;
    _loading = true;
    _notify();
    if (_source case final TopicCache cache) {
      // What the phone kept, at once; the backend behind it.
      await cache.warm();
      if (_disposed) return;
      _list ??= cache.keptList;
      for (final t in _list?.topics ?? const <Topic>[]) {
        if (cache.keptDetail(t.id) case final detail?) {
          _details.putIfAbsent(t.id, () => detail);
        }
      }
      _notify();
    }
    try {
      final read = await _source.topics();
      if (_disposed) return;
      _error = null;
      _list = _withPending(read);
    } on ApiException catch (e) {
      _error = e;
    } finally {
      _loading = false;
      _notify();
    }
    if (_list == null || _disposed) return;
    if (!_queued) unawaited(_sendPending());
    for (final topic in _list!.topics) {
      if (!_details.containsKey(topic.id)) await open(topic.id);
      if (_disposed) return;
    }
  }

  /// [id]'s steps: kept, or read now (null if that failed: [detailError]).
  Future<TopicDetail?> open(String id) {
    if (_details.containsKey(id)) return Future.value(detailOf(id));
    return _fetching[id] ??= () async {
      try {
        final detail = await _source.topic(id);
        if (_disposed) return null;
        _details[id] = detail;
        _detailErrors.remove(id);
        return detailOf(id);
      } on ApiException catch (e) {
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
    if (_queued) return _sendQueued(id, correct, total);
    _pending[id] = (correct: correct, total: total);
    _notify();
    return _send(id);
  }

  /// Through the outbox: its answer, or null while it waits there (the fold
  /// stays shown) or if the backend refused it (taken back).
  Future<FinishResult?> _sendQueued(String id, int correct, int total) async {
    _notify();
    try {
      final result = await _source.finish(id, correct: correct, total: total);
      if (!_disposed) _setProgress(id, result.progress);
      return result;
    } on ApiException catch (e) {
      debugPrint('TopicStore: $id goes later or not at all: $e');
      if (_source is TopicCache) _fromCache();
      return null;
    }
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
    } on ApiException catch (e) {
      debugPrint('TopicStore: sending $id failed: $e');
      // Refused (it can't be right): sending it again wouldn't help.
      if (e.kind == ApiFailure.notFound || e.kind == ApiFailure.server) {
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
    for (final MapEntry(key: (id, station), value: at)
        in _stationsPending.entries.toList()) {
      await _sendStation(id, station, at);
      if (_disposed) return;
    }
  }

  // ---- Stations -------------------------------------------------------------------

  /// [station] of [id] is done: its mark shows at once, and it is sent (a
  /// source with a queue sends it again itself; otherwise the next [load]
  /// does). One already reported isn't sent again.
  Future<void> stationDone(String id, Station station) async {
    final topic = topicOf(id) ?? _details[id]?.topic;
    if (_disposed || topic == null || topic.reported.contains(station)) return;
    final at = _clock();
    _setReported(id, {...topic.reported, station});
    if (!_queued) _stationsPending[(id, station)] = at;
    await _sendStation(id, station, at);
  }

  Future<void> _sendStation(String id, Station station, DateTime at) async {
    try {
      await _source.stationDone(id, station, at);
      _stationsPending.remove((id, station));
    } on ApiException catch (e) {
      debugPrint(
        'TopicStore: $id ${station.wire} goes later or not at all: $e',
      );
      // Refused (it can't be right): sending it again wouldn't help.
      if (e.kind == ApiFailure.notFound || e.refused) {
        _stationsPending.remove((id, station));
      }
    }
  }

  void _setReported(String id, Set<Station> reported) {
    final list = _list;
    if (list != null) {
      _list = TopicList(
        help: list.help,
        topics: [
          for (final t in list.topics)
            t.id == id ? t.withReported(reported) : t,
        ],
      );
    }
    if (_details[id] case final detail?) {
      _details[id] = TopicDetail(
        topic: detail.topic.withReported(reported),
        help: detail.help,
        steps: detail.steps,
        saved: detail.saved,
      );
    }
    _notify();
  }

  /// A fresh list with what's still to be sent folded in, so a result never
  /// disappears from the page while it waits.
  TopicList _withPending(TopicList read) {
    if (_pending.isEmpty && _stationsPending.isEmpty) return read;
    Topic withStations(Topic t) {
      final waiting = {
        for (final (id, station) in _stationsPending.keys)
          if (id == t.id) station,
      };
      return waiting.isEmpty ? t : t.withReported({...t.reported, ...waiting});
    }

    return TopicList(
      help: read.help,
      topics: [
        for (final t in read.topics)
          if (_pending[t.id] case final p?)
            withStations(
              t.withProgress(
                TopicProgress.fold(t.progress, p.correct, p.total, _clock()),
              ),
            )
          else
            withStations(t),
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
    if (_details[id] case final detail?) {
      _details[id] = TopicDetail(
        topic: detail.topic.withProgress(progress),
        help: detail.help,
        steps: detail.steps,
        saved: detail.saved,
      );
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_following?.cancel());
    _source.close();
    super.dispose();
  }
}
