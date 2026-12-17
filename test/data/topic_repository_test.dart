import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

/// The topics on the phone (TopicRepository, TopicStore with it): the
/// content loaded on first use and again only when the manifest says, the
/// learner's part in one call, both kept; trainings and "Merken" through the
/// outbox, the backend's answer winning.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  String? session = 'mia';

  setUp(() {
    backend = FakeBackend();
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    session = 'mia';
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => db.close());

  AppData app() => memoryAppData(
    api: backend.api(token: () => session),
    currentUser: () => session,
    database: db,
  );

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 30));

  test('the test topics are this content: their version is their hash', () {
    // As the backend works it out (app/content/topics.py `version_of`):
    // sha256 over the canonical JSON, 16 hex digits. Keeping the fixture
    // equal to content.json is the backend's job (scripts/topics_app_data.py
    // --check, tests/test_content.py).
    final file =
        jsonDecode(File('test/topics/topics.json').readAsStringSync()) as Map;
    final canonical = _canonical(file['topics']);
    expect(
      sha256.convert(utf8.encode(canonical)).toString().substring(0, 16),
      file['version'],
    );
  });

  test('first use loads the content and the learner\'s part; then it opens offline', () async {
    final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await store.load();
    await idle();
    expect(store.list!.topics.map((t) => t.id), [
      for (final t in backend.content) t['id'],
    ]);
    expect(store.detailOf('arzt')!.steps, isNotEmpty);
    expect(backend.calls, [
      'GET /v1/content/topics',
      'GET /v1/me/topics',
    ], reason: 'two calls where there were five; each topic from the phone');
    store.dispose();

    backend.reachable = false;
    final offline = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await offline.load();
    expect(
      offline.error,
      isNull,
      reason: 'offline after a first load: no error',
    );
    expect(offline.list!.topics, hasLength(backend.content.length));
    expect((await offline.open('bahnhof'))!.steps, isNotEmpty);
    offline.dispose();
  });

  test('before any load, offline is the page\'s error state', () async {
    backend.reachable = false;
    final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await store.load();
    expect(store.list, isNull);
    expect(store.error!.kind, ApiFailure.offline);
    store.dispose();
  });

  test(
    'content comes again only when the manifest names a new version',
    () async {
      final data = app();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
      await store.load();
      backend.requests.clear();
      await store.load();
      expect(backend.calls, [
        'GET /v1/me/topics',
      ], reason: 'the content is kept');
      expect(backend.requests.single.headers['If-None-Match'], isNotNull);

      // The start-up call says the topics changed (the course's set).
      backend.content[0]['title_de'] = 'Beim Bäcker!';
      backend.contentVersion = 'v2';
      data.noteManifest({
        'topics': 'v1-other',
        'topics.v2': 'v1-other',
        'topics.v3': 'v2',
      });
      backend.requests.clear();
      await store.load();
      expect(backend.calls.first, 'GET /v1/content/topics');
      expect(store.list!.topics.first.titleDe, 'Beim Bäcker!');
      store.dispose();
    },
  );

  test('the content is asked for whole (v3); a topic in a format '
      'this app doesn\'t know is left out, the rest shown', () async {
    backend.content = [
      ...backend.content,
      {
        ...backend.content.first,
        'id': 'later',
        'format': 'roleplay',
        'title_de': 'Später',
      },
    ];
    final data = app();
    final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
    await store.load();
    final asked = backend.requests.firstWhere(
      (r) => r.url.path == '/v1/content/topics',
    );
    expect(asked.url.queryParameters['v'], '3');
    final ids = store.list!.topics.map((t) => t.id).toList();
    expect(ids, isNot(contains('later')));
    expect(ids, hasLength(backend.content.length - 1));
    // Kept on the phone and read back the same: still without it.
    store.dispose();
    backend.reachable = false;
    final later = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await later.load();
    expect(later.list!.topics.map((t) => t.id), ids);
    later.dispose();
  });

  test('a finished training shows at once, goes later offline, and the backend\'s fold wins', () async {
    final data = app();
    final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
    await store.load();
    backend.reachable = false;
    await store.finished('baecker', 10, 14);
    expect(store.topicOf('baecker')!.progress!.timesDone, 1);
    // Restart, still offline: still shown.
    store.dispose();
    final later = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await later.load();
    expect(later.topicOf('baecker')!.progress!.bestCorrect, 10);

    backend.reachable = true;
    // The backend already had one earlier go: its fold is the truth.
    (backend.progress['mia'] ??= {})['baecker'] = {
      'best_correct': 12,
      'best_total': 14,
      'last_correct': 12,
      'last_total': 14,
      'times_done': 1,
      'first_done_at': '2026-12-15T10:00:00+00:00',
      'last_done_at': '2026-12-15T10:00:00+00:00',
    };
    await later.load(); // the backend's answer, and the outbox goes
    for (
      var i = 0;
      i < 100 && (await db.select(db.outboxEntries).get()).isNotEmpty;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await idle();
    final p = later.topicOf('baecker')!.progress!;
    expect((p.bestCorrect, p.lastCorrect, p.timesDone), (12, 10, 2));
    expect(backend.writes, [
      'POST /v1/topics/baecker/progress',
    ], reason: 'sent once');
    later.dispose();
  });

  test(
    'Merken offline stays kept and goes later; a refused one is taken back',
    () async {
      final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await store.load();
      backend.reachable = false;
      expect(await store.keep('baecker', 'Brot'), isTrue);
      expect(store.kept('baecker', 'Brot'), isTrue);
      backend.reachable = true;
      await store.load();
      for (
        var i = 0;
        i < 100 && (await db.select(db.outboxEntries).get()).isNotEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(backend.kept['mia']!['baecker'], {'Brot'});
      expect(store.kept('baecker', 'Brot'), isTrue);

      backend.status = 422;
      expect(await store.keep('baecker', 'Tüte'), isFalse);
      await idle();
      expect(store.kept('baecker', 'Tüte'), isFalse);
      store.dispose();
    },
  );

  test('an older backend\'s routes are read and split the same way', () async {
    backend = FakeBackend(legacy: true);
    (backend.progress['mia'] ??= {})['arzt'] = {
      'best_correct': 9,
      'best_total': 14,
      'last_correct': 9,
      'last_total': 14,
      'times_done': 1,
      'first_done_at': '2026-12-15T10:00:00+00:00',
      'last_done_at': '2026-12-15T10:00:00+00:00',
    };
    final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await store.load();
    await idle();
    expect(store.error, isNull);
    expect(store.list!.topics, hasLength(backend.content.length));
    expect(store.topicOf('arzt')!.progress!.bestCorrect, 9);
    expect(store.detailOf('wochenende')!.steps, isNotEmpty);
    store.dispose();
  });

  test(
    'English help follows the backend, and the level before it answers',
    () async {
      backend.profile('mia', level: 'A1');
      final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await store.load();
      expect(store.help, isTrue);
      store.dispose();
    },
  );

  test(
    'another learner never sees this one\'s results or kept words',
    () async {
      final mia = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await mia.load();
      await mia.finished('arzt', 9, 14);
      await mia.keep('arzt', 'Rezept');
      await idle();
      mia.dispose();
      session = 'leo';
      final data = app();
      await data.claim('leo');
      backend.reachable = false;
      final leo = TopicStore(data.topicsFor('leo'), ownerId: 'leo');
      await leo.load();
      expect(
        leo.list!.topics.every((t) => t.progress == null),
        isTrue,
        reason: 'the content stays; Mia\'s results don\'t',
      );
      expect(leo.kept('arzt', 'Rezept'), isFalse);
      leo.dispose();
    },
  );
}

/// JSON as Python's json.dumps(sort_keys=True, separators=(",", ":"),
/// ensure_ascii=False) writes it.
String _canonical(Object? value) => switch (value) {
  final Map m =>
    '{${(m.keys.map((k) => '$k').toList()..sort()).map((k) => '${jsonEncode(k)}:${_canonical(m[k])}').join(',')}}',
  final List l => '[${l.map(_canonical).join(',')}]',
  _ => jsonEncode(value),
};
