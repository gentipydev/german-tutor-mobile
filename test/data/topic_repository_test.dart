import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/outbox.dart';
import 'package:german_tutor_mobile/data/topic_repository.dart';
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

  // (The polish of 2026-12-17: no "Merken" any more; a finished topic's
  // words go into the notebook by themselves, on the backend.)
  test('a Merken still in the queue from before is sent as it was', () async {
    final data = app();
    final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
    await store.load();
    backend.reachable = false;
    final queued = await data.outbox.add(
      kind: OpKind.topicKeep,
      method: 'POST',
      path: TopicApi.wordsPath('baecker'),
      body: {'lemma': 'Brot'},
    );
    unawaited(queued.sent.then((_) {}, onError: (_) {}));
    backend.reachable = true;
    data.outbox.bringForward();
    for (
      var i = 0;
      i < 100 && (await db.select(db.outboxEntries).get()).isNotEmpty;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(backend.kept['mia']!['baecker'], {'Brot'});
    store.dispose();
  });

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

  test('another learner never sees this one\'s results or stations', () async {
    final mia = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
    await mia.load();
    // (15: a go's total in the kinds this app shows.)
    await mia.finished('arzt', 9, 15);
    await mia.stationDone('cafe', Station.words);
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
    expect(leo.list!.topics.every((t) => t.done.isEmpty), isTrue);
    leo.dispose();
  });

  // (The check that draws itself once, 2026-12-17, and that the learner has
  // swiped from step to step, 2026-12-27.)
  group('what the phone has shown the learner', () {
    test('is kept on the phone for the next start, and never sent', () async {
      final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await store.load();
      await idle();
      expect(store.marks, isA<TopicRepository>(), reason: 'the phone\'s own');
      expect(store.marks.checksShown, isEmpty);
      expect(store.marks.swiped, isFalse);
      backend.requests.clear();

      await store.marks.showChecks(['baecker']);
      expect(store.marks.checksShown, {'baecker'});
      expect(store.marks.swiped, isFalse);
      await store.marks.markSwiped();
      await store.marks.showChecks(['arzt', 'baecker']);
      await store.marks.markSwiped();
      expect(store.marks.checksShown, {'baecker', 'arzt'});
      expect(store.marks.swiped, isTrue);
      await idle();
      expect(backend.calls, isEmpty, reason: 'the phone\'s alone');
      expect(await db.select(db.outboxEntries).get(), isEmpty);
      final kept = await (db.select(
        db.docs,
      )..where((d) => d.key.equals(TopicRepository.localKey))).getSingle();
      expect(kept.owner, 'mia');
      expect(jsonDecode(kept.body), {
        'checks': ['baecker', 'arzt'],
        'swiped': true,
      });
      store.dispose();

      // The next start, offline: still known.
      backend.reachable = false;
      final later = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await later.load();
      expect(later.marks.checksShown, {'baecker', 'arzt'});
      expect(later.marks.swiped, isTrue);
      later.dispose();
    });

    test('a phone from before 2026-12-27 has a mark nobody reads any more: '
        'the sign of a swipe still has its words there', () async {
      final mia = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await mia.load();
      await mia.marks.showChecks(['baecker']);
      mia.dispose();
      await (db.update(
        db.docs,
      )..where((d) => d.key.equals(TopicRepository.localKey))).write(
        DocsCompanion(
          body: Value(
            jsonEncode({
              'checks': ['baecker'],
              'peeked': true,
            }),
          ),
        ),
      );
      final later = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await later.load();
      expect(later.marks.checksShown, {'baecker'});
      expect(later.marks.swiped, isFalse);
      await later.marks.markSwiped();
      expect(later.marks.swiped, isTrue);
      expect(later.marks.checksShown, {'baecker'});
      later.dispose();
    });

    test('is the learner\'s own: wiped with them', () async {
      final mia = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await mia.load();
      await mia.marks.showChecks(['baecker']);
      await mia.marks.markSwiped();
      mia.dispose();
      session = 'leo';
      final data = app();
      await data.claim('leo');
      final leo = TopicStore(data.topicsFor('leo'), ownerId: 'leo');
      await leo.load();
      expect(leo.marks.checksShown, isEmpty);
      expect(leo.marks.swiped, isFalse);
      leo.dispose();
    });

    // (The course polish of 2026-12-18: Heute's "Tagesziel geschafft", once
    // a day.)
    test('the day Heute showed the goal reached: kept on the phone, never '
        'sent, the learner\'s own', () async {
      final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await store.load();
      await idle();
      expect(store.marks.goalDay, isNull);
      backend.requests.clear();
      await store.marks.showChecks(['baecker']);
      await store.marks.markGoalDay('2026-12-17');
      await store.marks.markGoalDay('2026-12-18');
      expect(store.marks.goalDay, '2026-12-18');
      // The other marks stay as they were.
      expect(store.marks.checksShown, {'baecker'});
      await idle();
      expect(backend.calls, isEmpty, reason: 'the phone\'s alone');
      expect(await db.select(db.outboxEntries).get(), isEmpty);
      store.dispose();

      backend.reachable = false;
      final later = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await later.load();
      expect(later.marks.goalDay, '2026-12-18');
      later.dispose();

      session = 'leo';
      final data = app();
      await data.claim('leo');
      final leo = TopicStore(data.topicsFor('leo'), ownerId: 'leo');
      await leo.load();
      expect(leo.marks.goalDay, isNull);
      leo.dispose();
    });
  });
}

/// JSON as Python's json.dumps(sort_keys=True, separators=(",", ":"),
/// ensure_ascii=False) writes it.
String _canonical(Object? value) => switch (value) {
  final Map m =>
    '{${(m.keys.map((k) => '$k').toList()..sort()).map((k) => '${jsonEncode(k)}:${_canonical(m[k])}').join(',')}}',
  final List l => '[${l.map(_canonical).join(',')}]',
  _ => jsonEncode(value),
};
