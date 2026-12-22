import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'db/app_database.dart';

/// What a change is.
abstract final class OpKind {
  /// A `PATCH /v1/me`: a setting, onboarding's answers, the placement check,
  /// the tutor.
  static const mePatch = 'me.patch';

  /// A finished topic training (`POST /v1/topics/{id}/progress`).
  static const topicFinish = 'topic.finish';

  /// "Merken" (`POST /v1/topics/{id}/words`). No longer made (the words of
  /// a finished topic go into the notebook by themselves); one still in a
  /// queue from before is sent as it was.
  static const topicKeep = 'topic.keep';

  /// A station of a topic done (`POST /v1/topics/{id}/stations`).
  static const stationDone = 'station.done';

  /// The course's cards as the phone has them now: the review's schedules,
  /// the grammar cards' marks (`POST /v1/me/course/cards`; the latest edit
  /// of a card wins).
  static const courseCards = 'course.cards';

  /// A day of practice (`POST /v1/me/course/days`; its count only grows).
  static const courseDay = 'course.day';
}

/// A change kept in the queue: its row, and its first try ([sent]: the
/// backend's answer, or the [ApiException] that kept it waiting or refused
/// it).
class Queued {
  const Queued(this.id, this.sent);

  final int id;
  final Future<Map<String, dynamic>> sent;
}

/// What became of a change: sent (with the backend's answer), or refused by
/// it (dropped; what the phone showed of it goes back to the backend's).
class Settled {
  const Settled(this.op, {this.answer, this.refused});

  final OutboxOp op;
  final Map<String, dynamic>? answer;
  final ApiException? refused;

  Map<String, dynamic> get body => jsonDecode(op.body) as Map<String, dynamic>;
}

/// The learner's changes on their way to the backend: kept in the database
/// first, so a change made offline, or lost with its answer, or cut off by
/// the app closing, still goes, and goes once.
///
/// - One learner's changes go **in order**, one at a time: a change waits
///   for the ones before it.
/// - Each has an **idempotency key** from the moment it's made, kept with it:
///   the backend does it once however often it's sent (a lost answer, a
///   restart).
/// - Each says **when it was made** (`Edited-At`, by the server's clock as
///   far as the phone knows it): for the profile the latest edit wins.
/// - A change that couldn't go (no connection, a backend that failed or was
///   busy) is **tried again** after 2 s, 4 s, 8 s … at most 5 min apart, a
///   little at random; sooner when the backend answers anything else or the
///   app comes back to the foreground.
/// - A change the backend **refuses** (a 4xx) is dropped: [settled] says so,
///   and the phone shows the backend's state again.
/// - What the backend answered is handed to the change's [onSent] handler
///   before the change leaves the queue, so the page never shows it undone
///   in between.
class Outbox {
  Outbox(
    this._db,
    this._api, {
    required this._currentUser,
    DateTime Function()? clock,
    Random? random,
    this.firstPause = const Duration(seconds: 2),
    this.longestPause = const Duration(minutes: 5),
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random() {
    _answers = _api.answers.listen((_) {
      if (!_sending && _waitingOffline) bringForward();
    });
  }

  final AppDatabase _db;
  final ApiClient _api;
  final String? Function() _currentUser;
  final DateTime Function() _clock;
  final Random _random;
  final Duration firstPause, longestPause;
  late final StreamSubscription<void> _answers;

  String? _owner;
  bool _draining = false, _sending = false, _waitingOffline = false;
  bool _again = false;
  Timer? _timer;

  /// Each change's first try, for the one who made it.
  final _first = <int, Completer<Map<String, dynamic>>>{};

  /// What to do with the backend's answer, by kind (the repositories').
  final onSent = <String, Future<void> Function(Settled)>{};

  final _settled = StreamController<Settled>.broadcast();
  final _changes = StreamController<void>.broadcast();

  /// A change was sent or refused.
  Stream<Settled> get settled => _settled.stream;

  /// The queue changed (a change added, sent or dropped).
  Stream<void> get changes => _changes.stream;

  /// Whose changes go now; null: nobody's.
  String? get owner => _owner;

  /// [owner]'s changes go from now (a sign-in, a launch with a session):
  /// what waited from before is tried at once.
  void start(String owner) {
    _owner = owner;
    bringForward();
  }

  /// Nobody's changes go (signed out; the database is being wiped).
  void stop() {
    _owner = null;
    _timer?.cancel();
    _failFirsts(const ApiException(ApiFailure.signIn, 'Signed out.'));
  }

  /// [owner]'s changes still waiting, oldest first (all kinds, or [kind]).
  Future<List<OutboxOp>> waiting(String owner, {String? kind}) =>
      (_db.select(_db.outboxEntries)
            ..where(
              (o) =>
                  o.owner.equals(owner) &
                  (kind == null ? const Constant(true) : o.kind.equals(kind)),
            )
            ..orderBy([(o) => OrderingTerm.asc(o.id)]))
          .get();

  /// Keeps a change and sends it when its turn comes. [Queued.sent]
  /// completes after its first try: with the backend's answer; or with the
  /// [ApiException] that kept it waiting (it goes later, nothing to undo), or
  /// that refused it ([ApiException.refused]: it's dropped).
  Future<Queued> add({
    required String kind,
    required String method,
    required String path,
    required Map<String, Object?> body,
  }) async {
    final owner = _owner;
    if (owner == null) {
      throw const ApiException(ApiFailure.signIn, 'Not signed in.');
    }
    final now = _clock();
    final id = await _db
        .into(_db.outboxEntries)
        .insert(
          OutboxEntriesCompanion.insert(
            owner: owner,
            kind: kind,
            method: method,
            path: path,
            body: jsonEncode(body),
            idemKey: _uuid(),
            editedAt: _editedNow(),
            createdAt: now,
            nextAt: now,
          ),
        );
    final first = Completer<Map<String, dynamic>>();
    _first[id] = first;
    _changed();
    // Behind a change that is waiting to be tried again, it waits too.
    final ahead =
        await (_db.select(_db.outboxEntries)
              ..where(
                (o) => o.owner.equals(owner) & o.id.isSmallerThanValue(id),
              )
              ..where((o) => o.attempts.isBiggerThanValue(0)))
            .get();
    // Nobody needs to hear about a first try that never comes.
    unawaited(first.future.then((_) {}, onError: (_) {}));
    if (ahead.isNotEmpty) {
      _settle(id, error: const ApiException(ApiFailure.offline, 'Waiting.'));
    }
    kick();
    return Queued(id, first.future);
  }

  DateTime? _lastEdit;

  /// When a change made now was made, by the server's clock; never before the
  /// change before it. (An answer tells that clock in whole seconds, so it
  /// can seem to go back by up to one, and of two quick changes the backend
  /// would keep the first.)
  DateTime _editedNow() {
    final now = _api.serverNow();
    final last = _lastEdit;
    return _lastEdit = last == null || now.isAfter(last)
        ? now
        : last.add(const Duration(milliseconds: 1));
  }

  /// Looks at the queue now (a new change, the app back in the foreground).
  void kick() {
    if (_draining) {
      _again = true;
      return;
    }
    unawaited(_drain());
  }

  /// Tries the first waiting change now rather than at its time.
  void bringForward() {
    final owner = _owner;
    if (owner == null) return;
    unawaited(() async {
      await (_db.update(_db.outboxEntries)..where((o) => o.owner.equals(owner)))
          .write(OutboxEntriesCompanion(nextAt: Value(_clock())));
      kick();
    }());
  }

  /// Sends what is waiting (of [kinds], or all), for at most [timeout]:
  /// before a conversation, at sign-out. Never throws.
  Future<void> flush({
    Duration timeout = const Duration(seconds: 5),
    Set<String>? kinds,
  }) async {
    final owner = _owner;
    if (owner == null) return;
    final elapsed = Stopwatch()..start();
    var brought = false;
    while (elapsed.elapsed < timeout && _owner == owner) {
      final left = (await waiting(owner))
          .where((o) => kinds == null || kinds.contains(o.kind))
          .toList();
      if (left.isEmpty) return;
      if (!brought) {
        brought = true;
        bringForward();
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> _drain() async {
    _draining = true;
    _timer?.cancel();
    try {
      do {
        _again = false;
        await _drainOnce();
      } while (_again);
    } catch (e) {
      debugPrint('Outbox: $e');
    } finally {
      _draining = false;
    }
  }

  Future<void> _drainOnce() async {
    while (true) {
      final owner = _owner;
      if (owner == null) return;
      final op =
          await (_db.select(_db.outboxEntries)
                ..where((o) => o.owner.equals(owner))
                ..orderBy([(o) => OrderingTerm.asc(o.id)])
                ..limit(1))
              .getSingleOrNull();
      if (op == null) return;
      final wait = op.nextAt.difference(_clock());
      if (wait > Duration.zero) {
        _timer = Timer(wait, kick);
        return;
      }
      _sending = true;
      try {
        final answer = await _api.send(
          op.method,
          op.path,
          body: jsonDecode(op.body),
          idempotencyKey: op.idemKey,
          editedAt: op.editedAt,
          // Only with its own learner's session: never another's.
          guard: () => _owner == op.owner && _currentUser() == op.owner,
        );
        _sending = false;
        if (_owner != op.owner) return;
        final settled = Settled(op, answer: answer.json ?? const {});
        await onSent[op.kind]?.call(settled);
        await _remove(op);
        _waitingOffline = false;
        _emit(settled);
        _settle(op.id, answer: settled.answer);
      } on ApiException catch (e) {
        _sending = false;
        if (_owner != op.owner) return;
        if (e.refused) {
          debugPrint('Outbox: ${op.kind} refused: $e');
          await _remove(op);
          _emit(Settled(op, refused: e));
          _settle(op.id, error: e);
          continue;
        }
        // Not now: no connection, a backend failing or busy, or a session
        // that isn't this learner's yet. It, and every change behind it,
        // waits.
        final attempts = op.attempts + 1;
        final pause = _pause(attempts);
        await (_db.update(
          _db.outboxEntries,
        )..where((o) => o.id.equals(op.id))).write(
          OutboxEntriesCompanion(
            attempts: Value(attempts),
            nextAt: Value(_clock().add(pause)),
            lastError: Value(e.message),
          ),
        );
        _waitingOffline = e.kind == ApiFailure.offline;
        _failFirsts(e);
        if (e.kind != ApiFailure.signIn) _timer = Timer(pause, kick);
        return;
      }
    }
  }

  Duration _pause(int attempts) {
    final doubled = firstPause * pow(2, min(attempts - 1, 16)).toInt();
    final capped = doubled > longestPause ? longestPause : doubled;
    return capped * (0.8 + 0.4 * _random.nextDouble());
  }

  Future<void> _remove(OutboxOp op) async {
    await (_db.delete(
      _db.outboxEntries,
    )..where((o) => o.id.equals(op.id))).go();
    _changed();
  }

  void _settle(int id, {Map<String, dynamic>? answer, ApiException? error}) {
    final first = _first.remove(id);
    if (first == null || first.isCompleted) return;
    if (error != null) {
      first.completeError(error);
    } else {
      first.complete(answer ?? const {});
    }
  }

  void _failFirsts(ApiException e) {
    for (final id in _first.keys.toList()) {
      _settle(id, error: e);
    }
  }

  void _emit(Settled s) {
    if (!_settled.isClosed) _settled.add(s);
  }

  void _changed() {
    if (!_changes.isClosed) _changes.add(null);
  }

  /// A random (version 4) UUID.
  String _uuid() {
    final b = List<int>.generate(16, (_) => _secure.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static final _secure = Random.secure();

  Future<void> close() async {
    _timer?.cancel();
    _owner = null;
    await _answers.cancel();
    _failFirsts(const ApiException(ApiFailure.offline, 'Closed.'));
    await _settled.close();
    await _changes.close();
  }
}
