import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/outbox.dart';

import 'fake_backend.dart';

/// The outbox (lib/data/outbox.dart): changes kept first, sent in order
/// with their key, tried again with pauses, kept across restarts, done once.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  late DateTime now;
  String? user = 'mia';

  setUp(() {
    backend = FakeBackend();
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    now = DateTime.utc(2026, 12, 16, 10);
    user = 'mia';
  });
  tearDown(() => db.close());

  Outbox outbox({ApiClient? api}) => Outbox(
    db,
    api ?? backend.api(clock: () => now),
    currentUser: () => user,
    clock: () => now,
    firstPause: const Duration(seconds: 2),
  );

  Future<Queued> patch(Outbox box, Map<String, Object?> body) => box.add(
    kind: OpKind.mePatch,
    method: 'PATCH',
    path: '/v1/me',
    body: body,
  );

  Future<Queued> finish(Outbox box, String topic, int correct) => box.add(
    kind: OpKind.topicFinish,
    method: 'POST',
    path: '/v1/topics/$topic/progress',
    body: {'correct': correct, 'total': 14},
  );

  test('online, a change goes at once with its key and time', () async {
    final box = outbox()..start('mia');
    final queued = await patch(box, {'level': 'B1'});
    final answer = await queued.sent;
    expect(answer['level'], 'B1');
    final r = backend.requests.single;
    expect(r.method, 'PATCH');
    expect(
      r.headers['Idempotency-Key'],
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(DateTime.parse(r.headers['Edited-At']!), now);
    expect(await box.waiting('mia'), isEmpty);
    await box.close();
  });

  test('of two quick changes the later one counts, though the clock an answer '
      'tells is up to a second behind', () async {
    // (`Date` has whole seconds: from 10:00:00.900 on, it says 10:00:00.)
    now = DateTime.utc(2026, 12, 16, 10, 0, 0, 900);
    final api = backend.api(clock: () => now);
    final box = outbox(api: api)..start('mia');
    Future<void> set(String pace) async => (await patch(box, {
      'preferences': {'speaking_pace': pace},
    })).sent;
    await set('slow');
    api.serverOffset = const Duration(milliseconds: -900);
    now = now.add(const Duration(milliseconds: 400));
    await set('natural');
    final times = [
      for (final r in backend.requests) DateTime.parse(r.headers['Edited-At']!),
    ];
    expect(times.last.isBefore(times.first), isFalse, reason: '$times');
    expect(
      (backend.me['mia']!['preferences'] as Map)['speaking_pace'],
      'natural',
    );
    await box.close();
  });

  test('offline, it waits, and goes once the backend is back', () async {
    backend.reachable = false;
    final box = outbox()..start('mia');
    final queued = await patch(box, {'level': 'B1'});
    await expectLater(
      queued.sent,
      throwsA(
        isA<ApiException>().having((e) => e.retryable, 'retryable', isTrue),
      ),
    );
    final [waiting] = await box.waiting('mia');
    expect(waiting.attempts, 1);
    expect(waiting.nextAt.isAfter(now), isTrue);
    expect(backend.me['mia'], isNull, reason: 'nothing reached the backend');

    backend.reachable = true;
    now = now.add(const Duration(seconds: 3));
    box.kick();
    await _settled(box, 'mia');
    expect(backend.me['mia']!['level'], 'B1');
    expect(backend.writes, ['PATCH /v1/me']);
    await box.close();
  });

  test(
    'changes go in order; one waiting holds back the ones behind it',
    () async {
      backend.reachable = false;
      final box = outbox()..start('mia');
      final a = await patch(box, {'daily_goal_minutes': 5});
      await expectLater(a.sent, throwsA(isA<ApiException>()));
      final b = await finish(box, 'baecker', 10);
      final c = await patch(box, {'daily_goal_minutes': 10});
      // Behind a waiting change, their first try is "waiting" at once.
      await expectLater(b.sent, throwsA(isA<ApiException>()));
      await expectLater(c.sent, throwsA(isA<ApiException>()));
      backend.reachable = true;
      box.bringForward();
      await _settled(box, 'mia');
      expect(backend.writes, [
        'PATCH /v1/me',
        'POST /v1/topics/baecker/progress',
        'PATCH /v1/me',
      ]);
      expect(
        backend.me['mia']!['daily_goal_minutes'],
        10,
        reason: 'the last one decides',
      );
      await box.close();
    },
  );

  test('kept across a restart, and sent with the same key: done once', () async {
    backend.reachable = false;
    final first = outbox()..start('mia');
    await expectLater(
      (await finish(first, 'baecker', 10)).sent,
      throwsA(isA<ApiException>()),
    );
    final [op] = await first.waiting('mia');
    await first.close();

    // The app closes; the backend did the work but its answer was lost.
    backend.reachable = true;
    backend.keys['mia'] = {
      op.idemKey: (
        'POST /v1/topics/baecker/progress ${jsonEncode({'correct': 10, 'total': 14})}',
        {
          'progress': {'times_done': 1},
          'improved': false,
          'first': true,
        },
      ),
    };
    final again = outbox()..start('mia');
    await _settled(again, 'mia');
    final sent = backend.requests.where((r) => r.method == 'POST').toList();
    expect(sent.map((r) => r.headers['Idempotency-Key']).toSet(), {op.idemKey});
    expect(
      backend.writes,
      isEmpty,
      reason: 'the backend replayed its answer: done once',
    );
    await again.close();
  });

  test('a refused change is dropped and said so', () async {
    final box = outbox()..start('mia');
    final heard = <Settled>[];
    final sub = box.settled.listen(heard.add);
    await (await finish(box, 'baecker', 10)).sent;
    final bad = await box.add(
      kind: OpKind.topicFinish,
      method: 'POST',
      path: '/v1/topics/baecker/progress',
      body: {'correct': 1, 'total': 13},
    );
    await expectLater(
      bad.sent,
      throwsA(isA<ApiException>().having((e) => e.refused, 'refused', isTrue)),
    );
    expect(await box.waiting('mia'), isEmpty);
    await pumpEventQueue();
    expect(heard.last.refused, isNotNull);
    await sub.cancel();
    await box.close();
  });

  test(
    'the backend\'s answer is handed over before the change leaves the queue',
    () async {
      final box = outbox()..start('mia');
      var waitingWhenHanded = -1;
      box.onSent[OpKind.mePatch] = (s) async {
        waitingWhenHanded = (await box.waiting('mia')).length;
      };
      await (await patch(box, {'level': 'C1'})).sent;
      expect(waitingWhenHanded, 1);
      expect(await box.waiting('mia'), isEmpty);
      await box.close();
    },
  );

  test('never sent under another learner\'s session', () async {
    final box = outbox()..start('mia');
    user = 'leo'; // the session is someone else's now
    final queued = await patch(box, {'level': 'B2'});
    await expectLater(
      queued.sent,
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.signIn),
      ),
    );
    expect(backend.requests, isEmpty);
    expect(await box.waiting('mia'), hasLength(1), reason: 'kept for Mia');
    await box.close();
  });

  test('flush sends what waits, within its time, and never throws', () async {
    backend.reachable = false;
    final box = outbox()..start('mia');
    await expectLater(
      (await patch(box, {'level': 'B1'})).sent,
      throwsA(isA<ApiException>()),
    );
    await box.flush(timeout: const Duration(milliseconds: 100));
    expect(await box.waiting('mia'), hasLength(1));
    backend.reachable = true;
    await box.flush(timeout: const Duration(seconds: 2));
    expect(await box.waiting('mia'), isEmpty);
    await box.close();
  });

  test('pauses double, to five minutes at most, a little at random', () async {
    backend.reachable = false;
    final box = outbox()..start('mia');
    await expectLater(
      (await patch(box, {'level': 'B1'})).sent,
      throwsA(isA<ApiException>()),
    );
    final pauses = <Duration>[];
    for (var i = 0; i < 9; i++) {
      final [op] = await box.waiting('mia');
      pauses.add(op.nextAt.difference(now));
      now = op.nextAt;
      box.kick();
      await pumpEventQueue(times: 50);
    }
    expect(pauses.first.inMilliseconds, inInclusiveRange(1600, 2400));
    expect(pauses[1].inMilliseconds, inInclusiveRange(3200, 4800));
    expect(pauses.last.inSeconds, inInclusiveRange(240, 360));
    await box.close();
  });
}

/// Until [owner]'s queue is empty (a few rounds of the event loop).
Future<void> _settled(Outbox box, String owner) async {
  for (var i = 0; i < 200; i++) {
    if ((await box.waiting(owner)).isEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('the outbox never emptied');
}
