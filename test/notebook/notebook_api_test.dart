import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  NotebookApi api(
    Future<http.Response> Function(http.Request request) answer, {
    Future<String?> Function()? token,
    Duration timeout = const Duration(seconds: 8),
  }) => NotebookApi(
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    baseUrl: 'http://localhost:8000/',
    accessToken: token ?? () async => 'tok',
    timeout: timeout,
  );

  http.Response json(Object body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json'},
  );

  test('each route is a signed GET under /v1/notebook', () async {
    final notebook = api(
      (request) async => json(switch (request.url.path) {
        '/v1/notebook' => {'level': 'A1', 'help': true, 'name': 'Jürgen'},
        '/v1/notebook/practice' => {'practising': []},
        _ => {'items': [], 'next': null},
      }),
    );
    final overview = await notebook.overview();
    expect(
      (overview.level, overview.help, overview.name),
      ('A1', true, 'Jürgen'),
    );
    await notebook.words();
    await notebook.words(before: 'abc', savedOnly: true);
    await notebook.practice();
    await notebook.conversations(before: 'x/y');
    expect(requests.map((r) => r.url.toString()), [
      'http://localhost:8000/v1/notebook',
      'http://localhost:8000/v1/notebook/words',
      'http://localhost:8000/v1/notebook/words?saved=true&before=abc',
      'http://localhost:8000/v1/notebook/practice',
      'http://localhost:8000/v1/notebook/conversations?before=x%2Fy',
    ]);
    for (final r in requests) {
      expect(r.method, 'GET');
      expect(r.headers['Authorization'], 'Bearer tok');
    }
  });

  test('a conversation by id, its id kept out of the path\'s way', () async {
    final notebook = api(
      (_) async => json({
        'id': 'a/b',
        'started_at': '2026-12-08T18:10:00+00:00',
        'status': 'done',
        'turns': [
          {'seq': 0, 'speaker': 'tutor', 'text': 'Hallo!'},
        ],
      }),
    );
    final detail = await notebook.conversation('a/b');
    expect(requests.single.url.path, '/v1/notebook/conversations/a%2Fb');
    expect(detail.status, ReviewStatus.done);
    expect(detail.turns.single.speaker, Speaker.tutor);
  });

  Future<NotebookFailure> failure(Future<void> call) async {
    try {
      await call;
    } on NotebookException catch (e) {
      return e.kind;
    }
    fail('no NotebookException');
  }

  test('failures say what kind they are', () async {
    expect(
      await failure(api((_) async => json({}, 401)).overview()),
      NotebookFailure.signIn,
    );
    expect(
      await failure(api((_) async => json({}, 403)).overview()),
      NotebookFailure.signIn,
    );
    expect(
      await failure(api((_) async => json({}, 404)).conversation('x')),
      NotebookFailure.notFound,
    );
    expect(
      await failure(api((_) async => json({}, 503)).overview()),
      NotebookFailure.server,
    );
    expect(
      await failure(api((_) async => http.Response('<html>', 200)).overview()),
      NotebookFailure.server,
    );
    expect(
      await failure(
        api((_) async => throw http.ClientException('no route')).overview(),
      ),
      NotebookFailure.offline,
    );
    expect(
      await failure(
        api(
          (_) => Completer<http.Response>().future,
          timeout: const Duration(milliseconds: 10),
        ).overview(),
      ),
      NotebookFailure.offline,
    );
  });

  test('without a sign-in it never asks', () async {
    expect(
      await failure(
        api((_) async => json({}), token: () async => null).overview(),
      ),
      NotebookFailure.signIn,
    );
    expect(requests, isEmpty);
    // A refresh the auth server refused is a sign-in gone; no network is offline.
    expect(
      await failure(
        api(
          (_) async => json({}),
          token: () async =>
              throw const AuthException('bad', statusCode: '400'),
        ).overview(),
      ),
      NotebookFailure.signIn,
    );
    expect(
      await failure(
        api(
          (_) async => json({}),
          token: () async => throw const AuthException('fetch failed'),
        ).overview(),
      ),
      NotebookFailure.offline,
    );
    expect(
      await failure(
        api(
          (_) async => json({}),
          token: () async => throw StateError('no network'),
        ).overview(),
      ),
      NotebookFailure.offline,
    );
    expect(requests, isEmpty);
  });
}
