import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/learner_repository.dart';
import 'package:german_tutor_mobile/data/outbox.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

/// The owner rule (lib/data/app_data.dart): the database is one learner's
/// at a time; another learner, a sign-out or a session that ends wipes the
/// last one's personal data; content stays; nothing of one ever shows to
/// another.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  late String? session;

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

  AppData data() => memoryAppData(
    api: backend.api(token: () => session),
    currentUser: () => session,
    database: db,
  );

  Future<int> personalRows() async =>
      (await db.select(db.docs).get()).length +
      (await db.select(db.outboxEntries).get()).length;

  test('another learner signing in wipes the last one\'s data first', () async {
    final app = data();
    final mia = await app.claim('mia');
    await mia.write('notebook.overview', {'name': 'Mia'});
    await app.content.put('topics', 'v1', [
      {'id': 'baecker'},
    ]);
    expect(await personalRows(), 1);

    session = 'leo';
    final leo = await app.claim('leo');
    expect(leo.peek('notebook.overview'), isNull);
    expect(
      await personalRows(),
      0,
      reason: 'Mia\'s data is gone from the phone',
    );
    expect(
      mia.peek('notebook.overview'),
      isNull,
      reason: 'her store shows nothing more',
    );
    expect(
      (await app.content.read('topics'))!.version,
      'v1',
      reason: 'content stays',
    );
  });

  test('the same learner again keeps their data (a relaunch)', () async {
    final first = data();
    final docs = await first.claim('mia');
    await docs.write('notebook.overview', {'name': 'Mia'});
    // A new run on the same database.
    final again = data();
    final kept = await again.claim('mia');
    expect(kept.peek('notebook.overview')!.json, {'name': 'Mia'});
  });

  test(
    'a sign-out (or a session that ended) wipes it; content stays',
    () async {
      final app = data();
      final docs = await app.claim('mia');
      await docs.write('me', {'id': 'mia'});
      backend.reachable = false;
      final queued = await app.outbox.add(
        kind: OpKind.mePatch,
        method: 'PATCH',
        path: '/v1/me',
        body: {'level': 'B1'},
      );
      await expectLater(queued.sent, throwsA(anything));
      await app.content.put('topics', 'v1', [
        {'id': 'baecker'},
      ]);
      await app.release();
      expect(await personalRows(), 0);
      expect(app.owner, isNull);
      final owner = await (db.select(
        db.metaEntries,
      )..where((m) => m.key.equals('owner'))).getSingleOrNull();
      expect(owner, isNull);
      expect(await app.content.read('topics'), isNotNull);
    },
  );

  test('an answer that lands after the owner changed is never kept', () async {
    final app = data();
    final mia = await app.claim('mia');
    session = 'leo';
    await app.claim('leo');
    // Mia's late answer (a refresh that was on its way).
    expect(await mia.write('notebook.overview', {'name': 'Mia'}), isFalse);
    expect(await personalRows(), 0);
  });

  test(
    'every personal query names its owner, even if a wipe were missed',
    () async {
      final app = data();
      await app.claim('mia');
      // Rows of someone else, as if left behind.
      await db
          .into(db.docs)
          .insert(
            DocsCompanion.insert(
              owner: 'leo',
              key: 'me',
              body: jsonEncode({'id': 'leo'}),
              fetchedAt: DateTime.utc(2026),
            ),
          );
      await db
          .into(db.outboxEntries)
          .insert(
            OutboxEntriesCompanion.insert(
              owner: 'leo',
              kind: OpKind.mePatch,
              method: 'PATCH',
              path: '/v1/me',
              body: '{}',
              idemKey: 'leo-key-1',
              editedAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
              nextAt: DateTime.utc(2026),
            ),
          );
      final again = data();
      final mia = await again.claim('mia');
      expect(mia.peek('me'), isNull);
      expect(await again.outbox.waiting('mia'), isEmpty);
      await pumpEventQueue();
      expect(
        backend.requests,
        isEmpty,
        reason: 'Leo\'s change is never sent as Mia',
      );
    },
  );

  test(
    'the old plaintext profile copy moves in, and every learner\'s goes',
    () async {
      final prefs = SharedPreferencesAsync();
      await prefs.setString(
        'learner.mia.me',
        jsonEncode({'id': 'mia', 'level': 'A2', 'onboarded': true}),
      );
      await prefs.setString('learner.mia.pending', jsonEncode({'level': 'B1'}));
      await prefs.setString('learner.leo.me', jsonEncode({'id': 'leo'}));
      await prefs.setString('tutors.chosen', 'emma');
      backend.reachable = false;
      final app = data();
      final docs = await app.claim('mia');
      expect(docs.peek(LearnerRepository.meKey)!.json['level'], 'A2');
      final [change] = await app.outbox.waiting('mia');
      expect(jsonDecode(change.body), {'level': 'B1'});
      expect(await prefs.getKeys(), {'tutors.chosen'});
      expect(
        app.learners.peek('mia')?['level'],
        isNull,
        reason: 'not read before the repository is ready',
      );
      expect(
        (await app.learners.kept('mia'))!['level'],
        'B1',
        reason: 'the change still waiting shows',
      );
    },
  );

  test(
    'a database that can\'t open leaves the pages on the backend alone',
    () async {
      final broken = AppData(
        api: backend.api(token: () => session),
        database: Future.error(StateError('no key store')),
        currentUser: () => session,
      );
      await broken.opened;
      expect(broken.failed, isTrue);
      expect(broken.usable, isFalse);
      await broken.flush(); // never throws
      final topics = TopicStore.forLearner('mia', data: broken);
      await topics.load();
      expect(
        topics.list!.topics,
        hasLength(backend.content.length),
        reason: 'straight from the backend',
      );
      topics.dispose();
      final learners = LearnerApi(
        api: broken.api,
        data: broken.learners,
        userId: () => session,
      );
      expect((await learners.status()).onboarded, isTrue);
      expect(backend.calls, contains('GET /v1/me'));
    },
  );
}
