import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import 'api_client.dart';
import 'content_store.dart';
import 'course_state_repository.dart';
import 'db/app_database.dart';
import 'db/database_opener.dart';
import 'doc_store.dart';
import 'learner_repository.dart';
import 'notebook_repository.dart';
import 'outbox.dart';
import 'topic_repository.dart';

/// The app's data: the phone's database, the backend client, the outbox,
/// and the repositories the pages read through. Opened in `main` without
/// holding up the first frame.
///
/// **One learner's at a time** (the notebook's owner rule, kept): [claim]
/// makes the database a learner's (a sign-in, a launch with a session); if
/// it held someone else's, their personal data (`docs`, `outbox`) is wiped
/// first. [release] wipes it (a sign-out, a session that ended). Content
/// (the topics) is the same for everyone and stays. Every personal row and
/// query also names its owner, and a write that comes after the owner
/// changed is dropped (DocStore).
///
/// A launch with no session (`SIGN_IN_ALWAYS`, or before anyone signed in)
/// wipes nothing: the data stays the last learner's, shown to nobody until
/// they sign in again; anyone else signing in wipes it first.
class AppData with WidgetsBindingObserver {
  AppData({
    required this.api,
    required Future<AppDatabase> database,
    String? Function()? currentUser,
    this._prefs,
    this.can = const {},
    DateTime Function()? clock,
  }) : _currentUser =
           currentUser ?? (() => AuthService.instance.session?.user.id),
       _clock = clock ?? DateTime.now {
    _opened = database.then((db) {
      _db = db;
      _outbox = Outbox(db, api, currentUser: _currentUser, clock: _clock);
      _content = ContentStore(db, clock: _clock);
      learners.attach(_outbox!);
      TopicRepository.attach(this, _outbox!);
    });
    // A database that can't be opened leaves the app as it was before it had
    // one: the pages go to the backend.
    unawaited(
      _opened.catchError((Object e) {
        _failed = true;
        debugPrint('AppData: the database didn\'t open: $e');
      }),
    );
  }

  /// The app's: the encrypted file, the client shared with the rest of the
  /// app. Call once, in `main`, after `Env.load`.
  factory AppData.open({required ApiClient api, Set<String> can = const {}}) {
    final data = AppData(
      api: api,
      database: AppDatabaseOpener().open(),
      can: can,
    );
    WidgetsBinding.instance.addObserver(data);
    return data;
  }

  final ApiClient api;

  /// The newer features this app has, by name: the backend says which of them
  /// are on ([LearnerRepository.features]).
  final Set<String> can;
  final String? Function() _currentUser;
  SharedPreferencesAsync? _prefs;
  final DateTime Function() _clock;

  late final Future<void> _opened;
  AppDatabase? _db;
  Outbox? _outbox;
  ContentStore? _content;

  String? _owner;
  DocStore? _docs;
  Future<void> _turn = Future.value();

  late final learners = LearnerRepository(this);

  /// Each content set's version, as the backend's manifest last said.
  final manifest = <String, String>{};
  final _manifestChanged = StreamController<void>.broadcast();
  Stream<void> get manifestChanged => _manifestChanged.stream;

  /// Done when the database is open (it may have failed: [usable]).
  Future<void> get opened => _opened.catchError((_) {});

  /// Whether the database opened.
  bool get usable => _db != null;

  /// Whether it couldn't be opened: the pages go to the backend alone.
  bool get failed => _failed;
  bool _failed = false;

  /// Sends what's waiting, for at most [timeout] (before a sign-out). Never
  /// throws; nothing to do without a database.
  Future<void> flush({Duration timeout = const Duration(seconds: 2)}) async {
    try {
      await _outbox?.flush(timeout: timeout);
    } catch (e) {
      debugPrint('AppData: flushing: $e');
    }
  }

  String? currentUser() => _currentUser();

  /// Whose the database is now; null: nobody's.
  String? get owner => _owner;

  Outbox get outbox =>
      _outbox ?? (throw StateError('the database is not open'));
  ContentStore get content =>
      _content ?? (throw StateError('the database is not open'));
  AppDatabase get database =>
      _db ?? (throw StateError('the database is not open'));

  /// [user]'s documents, if the database is theirs now.
  DocStore? docsFor(String user) => _owner == user ? _docs : null;

  /// Makes the database [user]'s, wiping anyone else's first; their
  /// documents, read into memory. Throws if the database isn't usable.
  Future<DocStore> claim(String user) => _serial(() async {
    await _opened;
    final db = database;
    if (_owner == user && _docs != null) return _docs!;
    final kept = await _storedOwner(db);
    if (kept != user) await _wipe(db, newOwner: user);
    _docs?.close();
    final docs = _docs = DocStore(db, user, clock: _clock);
    await docs.load();
    _owner = user;
    outbox.start(user);
    await _importLearnerCopy(user, docs);
    return docs;
  });

  /// Nobody's: the personal data is wiped (a sign-out, a session that
  /// ended). Content stays.
  Future<void> release() => _serial(() async {
    try {
      await _opened;
    } catch (_) {
      return;
    }
    _outbox?.stop();
    _docs?.close();
    _docs = null;
    _owner = null;
    await _wipe(database, newOwner: null);
  });

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _turn.then((_) => work());
    _turn = result.then((_) {}, onError: (_) {});
    return result;
  }

  static Future<String?> _storedOwner(
    AppDatabase db,
  ) async => (await (db.select(
    db.metaEntries,
  )..where((m) => m.key.equals(DocStore.ownerKey))).getSingleOrNull())?.value;

  /// Deletes every learner's personal rows, then names the new owner (or
  /// none), in one transaction.
  static Future<void> _wipe(AppDatabase db, {required String? newOwner}) =>
      db.transaction(() async {
        await db.delete(db.docs).go();
        await db.delete(db.outboxEntries).go();
        if (newOwner == null) {
          await (db.delete(
            db.metaEntries,
          )..where((m) => m.key.equals(DocStore.ownerKey))).go();
        } else {
          await db
              .into(db.metaEntries)
              .insertOnConflictUpdate(
                MetaEntriesCompanion.insert(
                  key: DocStore.ownerKey,
                  value: newOwner,
                ),
              );
        }
      });

  /// The profile the app kept in SharedPreferences before it had a database
  /// (`LearnerCopy`, until 2026-12-16): [user]'s last `/v1/me` and their
  /// unsent changes move into the database and the outbox; every learner's
  /// old keys are deleted (they were plaintext, and never wiped).
  Future<void> _importLearnerCopy(String user, DocStore docs) async {
    try {
      final prefs = _prefs ??= SharedPreferencesAsync();
      final me = await prefs.getString('learner.$user.me');
      final pending = await prefs.getString('learner.$user.pending');
      if (me != null && docs.peek(LearnerRepository.meKey) == null) {
        final json = jsonDecode(me);
        if (json is Map<String, dynamic> && json.isNotEmpty) {
          await docs.write(LearnerRepository.meKey, json);
        }
      }
      if (pending != null) {
        final json = jsonDecode(pending);
        if (json is Map<String, dynamic> && json.isNotEmpty) {
          final queued = await outbox.add(
            kind: OpKind.mePatch,
            method: 'PATCH',
            path: LearnerRepository.mePath,
            body: json,
          );
          unawaited(queued.sent.then((_) {}, onError: (_) {}));
        }
      }
      for (final key in await prefs.getKeys()) {
        if (key.startsWith('learner.')) await prefs.remove(key);
      }
    } catch (e) {
      debugPrint('AppData: the old profile copy wasn\'t moved: $e');
    }
  }

  /// The backend's manifest (from the start-up call): each set's version.
  void noteManifest(Object? sets) {
    if (sets is! Map) return;
    var changed = false;
    for (final MapEntry(:key, :value) in sets.entries) {
      if (value is String && manifest['$key'] != value) {
        manifest['$key'] = value;
        changed = true;
      }
    }
    if (changed && !_manifestChanged.isClosed) _manifestChanged.add(null);
  }

  /// The notebook's data for [owner], kept on the phone.
  NotebookRepository notebookFor(String owner) =>
      NotebookRepository(this, owner);

  /// The topics, and [owner]'s part of them, kept on the phone.
  TopicRepository topicsFor(String owner) => TopicRepository(this, owner);

  /// [owner]'s review cards, grammar marks and days of practice.
  CourseStateRepository courseStateFor(String owner) =>
      CourseStateRepository(this, owner, clock: _clock);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _outbox?.bringForward();
  }

  Future<void> close() async {
    WidgetsBinding.instance.removeObserver(this);
    await _manifestChanged.close();
    await _outbox?.close();
    await _db?.close();
  }
}

/// A database in memory, for tests: the same rules, no file, no key.
@visibleForTesting
AppData memoryAppData({
  required ApiClient api,
  String? Function()? currentUser,
  SharedPreferencesAsync? prefs,
  DateTime Function()? clock,
  AppDatabase? database,
  Set<String> can = const {},
}) => AppData(
  api: api,
  can: can,
  database: Future.value(database ?? memoryDatabase()),
  currentUser: currentUser,
  prefs: prefs,
  clock: clock,
);
