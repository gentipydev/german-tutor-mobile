import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/backend/backend_wake.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

/// The one backend client (lib/data/api_client.dart): signed calls, ETags,
/// one error type, reads tried again within their time, writes never, a
/// refused token refreshed once, and the wait for a waking backend.
void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  http.Response json(
    Object body, [
    int status = 200,
    Map<String, String>? headers,
  ]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json', ...?headers},
  );

  ApiClient client(
    FutureOr<http.Response> Function(http.Request r) answer, {
    Future<String?> Function()? token,
    Future<String?> Function()? refresh,
    Duration readTimeout = const Duration(seconds: 8),
    List<Duration> pauses = const [
      Duration(milliseconds: 10),
      Duration(milliseconds: 20),
    ],
    BackendWake? wake,
    DateTime Function()? clock,
  }) => ApiClient(
    client: MockClient((request) async {
      requests.add(request);
      return answer(request);
    }),
    baseUrl: 'http://localhost:8000/',
    accessToken: token ?? () async => 'tok',
    refreshToken: refresh,
    readTimeout: readTimeout,
    retryPauses: pauses,
    wake: wake,
    clock: clock,
  );

  test(
    'a GET is signed, asks for JSON, and reads UTF-8 whatever the headers',
    () async {
      final api = client(
        (_) => http.Response.bytes(
          utf8.encode('{"name": "Müller"}'),
          200,
          headers: {'content-type': 'text/plain', 'etag': '"e1"'},
        ),
      );
      final answer = await api.get('/v1/me', query: {'a': 'b'});
      expect(answer.json, {'name': 'Müller'});
      expect(answer.etag, '"e1"');
      final r = requests.single;
      expect(r.url.toString(), 'http://localhost:8000/v1/me?a=b');
      expect(r.headers['Authorization'], 'Bearer tok');
      expect(r.headers['Accept'], 'application/json');
      expect(r.headers.containsKey('If-None-Match'), isFalse);
    },
  );

  test('with its ETag, an unchanged answer is a 304 and no body', () async {
    final api = client(
      (r) => r.headers['If-None-Match'] == '"e1"'
          ? http.Response('', 304, headers: {'etag': '"e1"'})
          : json({'x': 1}, 200, {'etag': '"e1"'}),
    );
    final first = await api.get('/v1/notebook');
    expect(first.notModified, isFalse);
    final again = await api.get('/v1/notebook', etag: first.etag);
    expect(again.notModified, isTrue);
    expect(again.json, isNull);
    expect(requests.last.headers['If-None-Match'], '"e1"');
  });

  test(
    'a write carries its key and when it was made, and is sent once',
    () async {
      var calls = 0;
      final api = client((_) {
        calls++;
        return http.Response('busy', 503);
      });
      final at = DateTime.utc(2026, 12, 16, 10, 30, 1, 250);
      await expectLater(
        api.send(
          'PATCH',
          '/v1/me',
          body: {'level': 'B1'},
          idempotencyKey: 'key-0001',
          editedAt: at,
        ),
        throwsA(
          isA<ApiException>().having((e) => e.retryable, 'retryable', isTrue),
        ),
      );
      expect(calls, 1, reason: 'a write is never sent twice here');
      final r = requests.single;
      expect(r.method, 'PATCH');
      expect(jsonDecode(r.body), {'level': 'B1'});
      expect(r.headers['Idempotency-Key'], 'key-0001');
      expect(r.headers['Edited-At'], '2026-12-16T10:30:01.250Z');
      expect(r.headers['Content-Type'], startsWith('application/json'));
    },
  );

  test('a read that fails quickly is tried again within its time', () async {
    var calls = 0;
    final api = client((_) {
      calls++;
      if (calls == 1) throw const SocketException('no route');
      if (calls == 2) return http.Response('', 502);
      return json({'ok': true});
    });
    expect((await api.get('/v1/me')).json, {'ok': true});
    expect(calls, 3);
  });

  test(
    'a read is not tried again past its time, nor after a timeout',
    () async {
      final api = client(
        (_) => Completer<http.Response>().future,
        readTimeout: const Duration(milliseconds: 30),
      );
      await expectLater(
        api.get('/v1/me'),
        throwsA(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.offline),
        ),
      );
      expect(requests, hasLength(1));
    },
  );

  test('failures say what kind they are, and whether to try again', () async {
    Future<ApiException> failure(
      FutureOr<http.Response> Function(http.Request) answer,
    ) async {
      try {
        await client(answer, pauses: const []).get('/v1/x');
      } on ApiException catch (e) {
        return e;
      }
      fail('no ApiException');
    }

    final cases = {
      401: (ApiFailure.signIn, false, false),
      403: (ApiFailure.signIn, false, false),
      404: (ApiFailure.notFound, false, true),
      409: (ApiFailure.server, true, false),
      422: (ApiFailure.server, false, true),
      429: (ApiFailure.server, true, false),
      500: (ApiFailure.server, true, false),
      503: (ApiFailure.server, true, false),
    };
    for (final MapEntry(key: code, value: (kind, retryable, refused))
        in cases.entries) {
      final e = await failure((_) => http.Response('no', code));
      expect(
        (e.kind, e.statusCode, e.retryable, e.refused),
        (kind, code, retryable, refused),
        reason: '$code',
      );
    }
    final notJson = await failure((_) => http.Response('<html>', 200));
    expect(notJson.kind, ApiFailure.server);
    final offline = await failure((_) => throw http.ClientException('down'));
    expect(
      (offline.kind, offline.retryable, offline.refused),
      (ApiFailure.offline, true, false),
    );
  });

  test(
    'a token the backend refuses is refreshed once, then it gives up',
    () async {
      var tokens = 0;
      final api = client(
        (r) => r.headers['Authorization'] == 'Bearer fresh'
            ? json({'me': 1})
            : http.Response('', 401),
        token: () async => 'old',
        refresh: () async {
          tokens++;
          return 'fresh';
        },
      );
      expect((await api.get('/v1/me')).json, {'me': 1});
      expect(tokens, 1);
      expect(requests.map((r) => r.headers['Authorization']), [
        'Bearer old',
        'Bearer fresh',
      ]);

      requests.clear();
      final refused = client(
        (_) => http.Response('', 401),
        refresh: () async => 'still-bad',
      );
      await expectLater(
        refused.get('/v1/me'),
        throwsA(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.signIn),
        ),
      );
      expect(requests, hasLength(2));
    },
  );

  test('no sign-in, or a refused refresh: nothing is sent', () async {
    await expectLater(
      client((_) => json({}), token: () async => null).get('/v1/me'),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.signIn),
      ),
    );
    await expectLater(
      client(
        (_) => json({}),
        token: () async => throw const AuthException('no', statusCode: '400'),
      ).get('/v1/me'),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.signIn),
      ),
    );
    expect(requests, isEmpty);
  });

  test('a guard that says no stops the call before it goes', () async {
    final api = client((_) => json({}));
    await expectLater(
      api.send('POST', '/v1/topics/x/words', body: {}, guard: () => false),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.signIn),
      ),
    );
    await expectLater(
      api.get('/v1/me', guard: () => false),
      throwsA(isA<ApiException>()),
    );
    expect(requests, isEmpty);
  });

  test(
    'the server\'s clock is read from Date, and each answer is heard',
    () async {
      final now = DateTime.utc(2026, 12, 16, 10);
      final api = client(
        (_) => json({}, 200, {
          'date': HttpDate.format(now.add(const Duration(seconds: 90))),
        }),
        clock: () => now,
      );
      final heard = <void>[];
      final sub = api.answers.listen(heard.add);
      await api.get('/v1/me');
      expect(api.serverOffset, const Duration(seconds: 90));
      expect(api.serverNow(), now.add(const Duration(seconds: 90)));
      await pumpEventQueue();
      expect(heard, hasLength(1));
      await sub.cancel();
    },
  );

  test(
    'while the backend wakes, a call waits for it rather than failing',
    () async {
      final waking = Completer<http.Response>();
      final wake = BackendWake(
        client: MockClient((_) => waking.future),
        baseUrl: 'http://localhost:8000',
        timeout: const Duration(minutes: 2),
      );
      unawaited(wake.ping());
      expect(wake.waking, isNotNull);
      // An answer that takes a while: the call's own time starts after the
      // wake, so it still has all of it.
      final api = client(
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return json({'awake': true});
        },
        wake: wake,
        readTimeout: const Duration(milliseconds: 80),
      );
      var done = false;
      final call = api.get('/v1/me').then((r) {
        done = true;
        return r;
      });
      // Longer than the call's own time: it waits for the ping, unsent.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(done, isFalse);
      expect(requests, isEmpty);
      waking.complete(http.Response('{"status":"ok"}', 200));
      expect((await call).json, {'awake': true});
      expect(wake.waking, isNull);
    },
  );

  group('an answer that comes while it is being written', () {
    late StreamController<List<int>> line;
    final sent = <http.BaseRequest>[];
    var codes = <int>[];

    setUp(() {
      line = StreamController();
      sent.clear();
      codes = [];
    });

    ApiClient live() => ApiClient(
      client: MockClient.streaming((request, _) async {
        sent.add(request);
        final code = codes.isEmpty ? 200 : codes.removeAt(0);
        return http.StreamedResponse(
          code == 200 ? line.stream : Stream.value(utf8.encode('{}')),
          code,
        );
      }),
      baseUrl: 'http://localhost:8000',
      accessToken: () async => 'tok',
      refreshToken: () async => 'fresh',
    );

    void says(String text) => line.add(utf8.encode(text));

    test('each event arrives as it is sent, whole, with its umlauts', () async {
      final events = await live().stream(
        '/v1/me/chat/messages',
        body: {'text': 'Hallo!'},
        idempotencyKey: 'message-1',
      );
      final got = <(String, Map<String, dynamic>)>[];
      final over = events.listen((e) => got.add((e.name, e.data))).asFuture();
      says('event: delta\ndata: {"text": "Sch');
      await pumpEventQueue();
      expect(got, isEmpty);
      final umlaut = utf8.encode('ö');
      line.add(umlaut.sublist(0, 1));
      line.add(umlaut.sublist(1));
      says('n!"}\n\nevent: done\n');
      await pumpEventQueue();
      expect(got.single.$2, {'text': 'Schön!'});
      says('data: {"left": 3}\n\n: still there\n\nevent: x\ndata: [\n\n');
      await line.close();
      await over;
      expect(got.last.$1, 'done');
      expect(got, hasLength(2));
      final r = sent.single as http.Request;
      expect(r.headers['Idempotency-Key'], 'message-1');
      expect(r.headers['Accept'], 'text/event-stream');
      expect(jsonDecode(r.body), {'text': 'Hallo!'});
    });

    test('a refusal is thrown before anything comes', () async {
      codes = [429];
      await expectLater(
        live().stream('/v1/x', body: const {}),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 429)),
      );
    });

    test('a refused token is refreshed once', () async {
      codes = [401];
      await live().stream('/v1/x', body: const {});
      expect(sent.map((r) => r.headers['Authorization']), [
        'Bearer tok',
        'Bearer fresh',
      ]);
    });

    test('a line that breaks off, or falls silent, says so', () async {
      final broken = await live().stream('/v1/x', body: const {});
      line.addError(const SocketException('gone'));
      await expectLater(
        broken,
        emitsError(
          isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.offline),
        ),
      );
      line = StreamController();
      final silent = await live().stream(
        '/v1/x',
        body: const {},
        quiet: const Duration(milliseconds: 20),
      );
      await expectLater(
        silent,
        emitsInOrder([emitsError(isA<ApiException>()), emitsDone]),
      );
    });

    test('nothing is sent once somebody else is signed in', () async {
      await expectLater(
        live().stream('/v1/x', body: const {}, guard: () => false),
        throwsA(isA<ApiException>()),
      );
      expect(sent, isEmpty);
    });
  });
}
