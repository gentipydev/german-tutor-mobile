import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  LearnerApi api(
    Future<http.Response> Function(http.Request request) answer, {
    String? token = 'tok',
    Duration timeout = const Duration(seconds: 5),
  }) => LearnerApi(
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    baseUrl: 'http://localhost:8000/',
    accessToken: () async => token,
    timeout: timeout,
  );

  http.Response me(Map<String, Object?> body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json'},
  );

  test(
    'asks /v1/me with the learner\'s token whether onboarding is done',
    () async {
      final learners = api(
        (_) async => me({'onboarded': false, 'display_name': 'Jürgen'}),
      );
      expect(await learners.onboarded(), isFalse);
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.toString(), 'http://localhost:8000/v1/me');
      expect(request.headers['Authorization'], 'Bearer tok');
      expect(
        await api((_) async => me({'onboarded': true})).onboarded(),
        isTrue,
      );
    },
  );

  test('saves the answers with PATCH /v1/me', () async {
    final learners = api((_) async => me({'onboarded': true}));
    await learners.saveOnboarding(
      LearnerProfile(
        cefrLevel: CefrLevel.a0,
        goals: [LearningGoal.curiosity],
        learningStyles: [LearningStyle.freeSpeaking],
      ),
    );
    final request = requests.single;
    expect(request.method, 'PATCH');
    expect(request.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(request.body), {
      'level': 'A0',
      'goals': ['curiosity'],
      'preferences': {
        'learning_styles': ['free_speaking'],
      },
      'onboarded': true,
    });
  });

  test(
    'deletes the account with DELETE /v1/me, and says when it could not',
    () async {
      await api((_) async => http.Response('', 204)).deleteAccount();
      final request = requests.single;
      expect(request.method, 'DELETE');
      expect(request.url.toString(), 'http://localhost:8000/v1/me');
      expect(request.headers['Authorization'], 'Bearer tok');
      for (final status in const [405, 500, 503]) {
        await expectLater(
          api((_) async => http.Response('no', status)).deleteAccount(),
          throwsA(isA<ApiException>()),
        );
      }
      await expectLater(
        api((_) async => throw http.ClientException('no network'))
            .deleteAccount(),
        throwsA(isA<ApiException>()),
      );
    },
  );

  test(
    'fails plainly: signed out, an error status, no answer in time',
    () async {
      await expectLater(
        api((_) async => me({}), token: null).onboarded(),
        throwsA(isA<ApiException>()),
      );
      expect(requests, isEmpty);
      await expectLater(
        api(
          (_) async => http.Response('{"detail":"database unavailable"}', 503),
        ).onboarded(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 503)),
      );
      await expectLater(
        api(
          (_) => Completer<http.Response>().future,
          timeout: const Duration(milliseconds: 10),
        ).onboarded(),
        throwsA(isA<ApiException>()),
      );
    },
  );

  test('reads the level with onboarding, for the mic page', () async {
    final a0 = await api((_) async => me({'onboarded': true, 'level': 'A0'}))
        .status();
    expect(a0.onboarded, isTrue);
    expect(a0.level, CefrLevel.a0);
    final c1 = await api((_) async => me({'level': 'C1'})).status();
    expect(c1.onboarded, isFalse);
    expect(c1.level, CefrLevel.c1);
    for (final odd in [null, 'X9', 3]) {
      expect((await api((_) async => me({'level': odd})).status()).level, null);
    }
  });
}
