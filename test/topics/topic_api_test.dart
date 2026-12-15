import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'fake_topics.dart';

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  TopicApi api(
    Future<http.Response> Function(http.Request request) answer, {
    Future<String?> Function()? token,
    Duration timeout = const Duration(seconds: 8),
  }) => TopicApi(
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    baseUrl: 'http://localhost:8000/',
    accessToken: token ?? () async => 'tok',
    timeout: timeout,
  );

  // Bytes, with no charset: German words must still come through.
  http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  test('the list and a topic are signed GETs under /v1/topics', () async {
    final topics = api(
      (request) async => json(switch (request.url.path) {
        '/v1/topics' => listJson(help: true),
        _ => detailJson('baecker'),
      }),
    );
    final list = await topics.topics();
    expect(list.help, isTrue);
    expect(list.topics.first.titleDe, 'Beim Bäcker');
    final detail = await topics.topic('baecker');
    expect(detail.steps, hasLength(9));
    expect(requests.map((r) => '${r.method} ${r.url}'), [
      'GET http://localhost:8000/v1/topics',
      'GET http://localhost:8000/v1/topics/baecker',
    ]);
    for (final r in requests) {
      expect(r.headers['Authorization'], 'Bearer tok');
    }
  });

  test(
    'a finished go is POSTed, and the backend\'s results come back',
    () async {
      final topics = api(
        (_) async => json({
          'progress': progressJson(12, 12, times: 2),
          'improved': true,
          'first': false,
        }),
      );
      final result = await topics.finish('arzt', correct: 12, total: 14);
      final sent = requests.single;
      expect(sent.method, 'POST');
      expect(sent.url.path, '/v1/topics/arzt/progress');
      expect(sent.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(sent.body), {'correct': 12, 'total': 14});
      expect((result.improved, result.first), (true, false));
      expect(result.progress.bestCorrect, 12);
    },
  );

  test('Merken: the word is POSTed; kept now, or already', () async {
    var status = 'saved';
    final topics = api(
      (_) async => json({'status': status, 'saved_at': '2026-12-15T10:00:00Z'}),
    );
    expect(await topics.keep('wochenende', 'Zeit haben'), isTrue);
    status = 'already';
    expect(await topics.keep('wochenende', 'Zeit haben'), isFalse);
    expect(requests.first.url.path, '/v1/topics/wochenende/words');
    expect(jsonDecode(requests.first.body), {'lemma': 'Zeit haben'});
  });

  test('an id is kept out of the path\'s way', () async {
    final topics = api((_) async => json(detailJson('baecker')));
    await topics.topic('a/b');
    expect(requests.single.url.path, '/v1/topics/a%2Fb');
  });

  group('failures', () {
    Future<TopicFailure> failure(Future<Object?> Function() call) async {
      try {
        await call();
      } on TopicException catch (e) {
        return e.kind;
      }
      fail('no TopicException');
    }

    test('by status', () async {
      for (final (status, kind) in [
        (401, TopicFailure.signIn),
        (403, TopicFailure.signIn),
        (404, TopicFailure.notFound),
        (422, TopicFailure.server),
        (503, TopicFailure.server),
      ]) {
        final topics = api((_) async => http.Response('no', status));
        expect(await failure(topics.topics), kind, reason: '$status');
      }
    });

    test('no token, a refused refresh, no network, too slow', () async {
      expect(
        await failure(
          api((_) async => json({}), token: () async => null).topics,
        ),
        TopicFailure.signIn,
      );
      expect(
        await failure(
          api(
            (_) async => json({}),
            token: () async =>
                throw const AuthException('refused', statusCode: '401'),
          ).topics,
        ),
        TopicFailure.signIn,
      );
      expect(
        await failure(
          api((_) async => throw http.ClientException('offline')).topics,
        ),
        TopicFailure.offline,
      );
      expect(
        await failure(
          api(
            (_) => Completer<http.Response>().future,
            timeout: const Duration(milliseconds: 10),
          ).topics,
        ),
        TopicFailure.offline,
      );
    });

    test('a topic the app can\'t show is the backend\'s failure', () async {
      final broken = detailJson('baecker');
      (broken['steps'] as List).add({'kind': 'essay'});
      final topics = api((_) async => json(broken));
      expect(await failure(() => topics.topic('baecker')), TopicFailure.server);
    });

    test('a body that isn\'t JSON', () async {
      final topics = api((_) async => http.Response('<html>', 200));
      expect(await failure(topics.topics), TopicFailure.server);
    });
  });
}
