@Tags(['e2e'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The app's client, outbox and repositories against a real backend of the
/// `data` branch (never the hosted one): bootstrap and its 304, the content
/// version equal to the app's fixture, the learner's topics, keyed writes
/// done once, the latest edit winning, one learner never reaching another's.
///
/// Skipped unless pointed at a backend with two signed-in learners:
///
///     E2E_BACKEND=http://127.0.0.1:8771 E2E_TOKENS=<json file {"a": …, "b": …}> \
///       flutter test test/e2e --tags e2e
void main() {
  final base = Platform.environment['E2E_BACKEND'];
  final tokensFile = Platform.environment['E2E_TOKENS'];
  final skip = base == null || tokensFile == null
      ? 'no E2E_BACKEND / E2E_TOKENS: a backend of the data branch is needed'
      : null;
  late Map<String, dynamic> tokens;
  late AppDatabase db;
  late String fixtureVersion;

  setUpAll(() {
    if (skip != null) return;
    // flutter_test answers every real HTTP request with 400; this test means
    // to reach the backend.
    HttpOverrides.global = null;
    tokens = jsonDecode(
      File(tokensFile!).readAsStringSync(),
    ) as Map<String, dynamic>;
    fixtureVersion =
        (jsonDecode(File('test/topics/topics.json').readAsStringSync())
                as Map<String, dynamic>)['version']
            as String;
  });
  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => db.close());

  ApiClient api(String who) => ApiClient(
    baseUrl: base,
    accessToken: () async => tokens[who] as String,
    readTimeout: const Duration(seconds: 10),
  );

  AppData app(String who) =>
      memoryAppData(api: api(who), currentUser: () => who, database: db);

  test(
    'the start-up call, its 304, and the content version the app\'s tests use',
    () async {
      final client = api('a');
      final first = await client.get('/v1/bootstrap');
      expect((first.json!['me'] as Map)['id'], isNotEmpty);
      expect(
        (first.json!['content'] as Map)['topics'],
        fixtureVersion,
        reason:
            'the database\'s topics are content.json are the app\'s fixture',
      );
      final again = await client.get('/v1/bootstrap', etag: first.etag);
      expect(again.notModified, isTrue);
      expect(
        client.serverOffset.inMinutes.abs(),
        lessThan(5),
        reason: 'Date was read',
      );
    },
    skip: skip,
  );

  test(
    'the profile through the outbox: a key done once, the latest edit winning',
    () async {
      final data = app('a');
      final learners = LearnerApi(
        api: data.api,
        data: data.learners,
        userId: () => 'a',
      );
      final before = await learners.readSettings();
      final pace = before[Setting.pace] == 'slow' ? 'natural' : 'slow';
      final saved = await learners.saveSetting(Setting.pace.patch(pace));
      expect(saved[Setting.pace], pace);

      // The same key again (a resend after a lost answer): the same answer,
      // nothing written (updated_at unchanged).
      final body = {
        'preferences': {'corrections': 'light'},
      };
      final one = await data.api.send(
        'PATCH',
        '/v1/me',
        body: body,
        idempotencyKey: 'e2e-key-${DateTime.now().microsecondsSinceEpoch}',
      );
      final key = 'e2e-key-${DateTime.now().microsecondsSinceEpoch}';
      final first = await data.api.send(
        'PATCH',
        '/v1/me',
        body: body,
        idempotencyKey: key,
      );
      final second = await data.api.send(
        'PATCH',
        '/v1/me',
        body: body,
        idempotencyKey: key,
      );
      expect(second.json, first.json);
      expect(one.json!['preferences'], isNotNull);
      // The same key for another request: refused.
      await expectLater(
        data.api.send(
          'PATCH',
          '/v1/me',
          body: {'level': 'C2'},
          idempotencyKey: key,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 422)),
      );

      // An edit made earlier than the newest one leaves the newer value.
      final now = data.api.serverNow();
      await data.api.send(
        'PATCH',
        '/v1/me',
        body: {
          'preferences': {'address': 'sie'},
        },
        editedAt: now,
      );
      final late = await data.api.send(
        'PATCH',
        '/v1/me',
        body: {
          'preferences': {'address': 'du'},
        },
        editedAt: now.subtract(const Duration(minutes: 5)),
      );
      expect((late.json!['preferences'] as Map)['address'], 'sie');
    },
    skip: skip,
  );

  test('Themen: content and the learner\'s part, a finish counted once, '
      'and the other learner\'s results never shown', () async {
    final store = TopicStore(app('a').topicsFor('a'), ownerId: 'a');
    await store.load();
    expect(store.list!.topics.map((t) => t.id), [
      'baecker',
      'arzt',
      'wochenende',
      'bahnhof',
    ]);
    final before = store.topicOf('wochenende')!.progress?.timesDone ?? 0;
    final result = await store.finished('wochenende', 7, 14);
    expect(result!.progress.timesDone, before + 1);

    final client = api('a');
    final key = 'e2e-finish-${DateTime.now().microsecondsSinceEpoch}';
    final body = {'correct': 8, 'total': 14};
    final one = await client.send(
      'POST',
      '/v1/topics/wochenende/progress',
      body: body,
      idempotencyKey: key,
    );
    final two = await client.send(
      'POST',
      '/v1/topics/wochenende/progress',
      body: body,
      idempotencyKey: key,
    );
    expect(two.json, one.json);
    final mine = (await client.get('/v1/me/topics')).json!;
    final w = (mine['topics'] as List).firstWhere(
      (t) => t['id'] == 'wochenende',
    ) as Map;
    expect(
      (w['progress'] as Map)['times_done'],
      before + 2,
      reason: 'the repeat counted once',
    );
    store.dispose();

    final theirs = (await api('b').get('/v1/me/topics')).json!;
    final b = (theirs['topics'] as List).firstWhere(
      (t) => t['id'] == 'wochenende',
    ) as Map;
    expect(b['progress'], isNull, reason: 'B never sees A\'s results');
  }, skip: skip);
}
