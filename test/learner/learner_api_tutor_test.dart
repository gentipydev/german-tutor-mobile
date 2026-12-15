import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  LearnerApi api(Map<String, Object?> me) => LearnerApi(
    client: MockClient((request) async {
      requests.add(request);
      return http.Response.bytes(utf8.encode(jsonEncode(me)), 200);
    }),
    baseUrl: 'http://localhost:8000',
    accessToken: () async => 'tok',
  );

  test(
    'the backend says who the learner chose; nothing before they did',
    () async {
      expect(
        (await api({
          'preferences': {'tutor': 'emma'},
        }).status()).tutor,
        'emma',
      );
      expect((await api({'preferences': {}}).status()).tutor, isNull);
      expect((await api({}).status()).tutor, isNull);
      expect(
        (await api({
          'preferences': {'tutor': 7},
        }).status()).tutor,
        isNull,
      );
    },
  );

  test('saving who teaches sends only that, as a preference', () async {
    await api({}).saveTutor(Tutors.emma);
    final request = requests.single;
    expect(request.method, 'PATCH');
    expect(request.url.toString(), 'http://localhost:8000/v1/me');
    expect(jsonDecode(request.body), {
      'preferences': {'tutor': 'emma'},
    });
  });
}
