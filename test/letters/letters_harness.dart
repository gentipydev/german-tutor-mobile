import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

export '../chat/chat_harness.dart' show phone, settle, show;

/// Thursday, 24 December 2026, ten o'clock.
final now = DateTime(2026, 12, 24, 10);

const course = {
  'id': 'kurs',
  'to': 'Frau Berger',
  'situation':
      'Sie besuchen einen Deutschkurs. Nächste Woche können Sie an zwei Tagen '
      'nicht kommen.',
  'write': 'Schreiben Sie Ihrer Lehrerin, Frau Berger, eine E-Mail.',
  'points': [
    'Grund für Ihr Schreiben',
    'warum Sie nicht kommen können',
    'Hausaufgaben',
    'wann Sie wieder da sind',
  ],
};

const jacket = {
  'id': 'jacke',
  'to': 'das Geschäft',
  'situation':
      'Sie haben im Internet eine Jacke gekauft. Die Jacke passt nicht.',
  'write': 'Schreiben Sie dem Geschäft eine E-Mail.',
  'points': [
    'Grund für Ihr Schreiben',
    'was Sie gekauft haben',
    'was nicht passt',
    'was Sie möchten',
  ],
};

/// What a learner at A2 wrote to the first task.
const written =
    'Hallo Frau Berger,\n\n'
    'ich kann nächste Woche nicht kommen. Am Montag ich habe einen Termin mit '
    'mein Sohn. Er ist seit einer Woche krank.\n\n'
    'Bitte können Sie mir die Hausaufgaben schicken?\n\n'
    'Viele Grüße\nFatima';

Map<String, dynamic> _mark(String said, String correct, String label) => {
  'turn_seq': 0,
  'start': written.indexOf(said),
  'end': written.indexOf(said) + said.length,
  'said': said,
  'correct': correct,
  'key': label,
  'label_de': label,
  'description_de': 'So steht es in den Regeln.',
  'description_en': 'That is the rule.',
  'tutor_corrected': false,
};

/// The backend's part of it (app/api/routes/letters.py).
class LettersBackend {
  bool reachable = true;
  int left = 1, maxChars = 3000;

  /// As a letter comes in, before it is answered.
  void Function()? onHandIn;

  /// What the next letters get instead of being taken.
  final refusals = <int>[];

  /// Where the letter is, each time it is asked for; the last one stays.
  List<String> way = ['waiting', 'marking', 'marked'];
  int _asked = 0;

  List<Map<String, dynamic>> letters = [];

  /// Each letter as it came: its key and its body.
  final handedIn = <(String?, Map<String, dynamic>)>[];
  final requests = <String>[];

  Map<String, dynamic> get page => {
    'tasks': [course, jacket],
    'left': left,
    'letters': letters,
    'minutes': 30,
    'min_words': 10,
    'max_chars': maxChars,
    'most': 20,
    'b1_from': 15,
    'a2_from': 7,
  };

  static Map<String, dynamic> brief(String status) => {
    'id': 'l1',
    'to': 'Frau Berger',
    'status': status,
    'handed_in_at': now.toUtc().toIso8601String(),
    'points': status == 'marked' ? 12.0 : null,
    'roughly': status == 'marked' ? 'ungefähr A2' : null,
  };

  static Map<String, dynamic> letter(String status, {String text = written}) =>
      {
        ...brief(status),
        'task': 'kurs',
        'text': text,
        'seconds': 1200,
        'again': status == 'failed',
        'sheet': status != 'marked'
            ? null
            : {
                'exam': 'dtz',
                'part': 'letter',
                'criteria': [
                  for (final (key, title, points, said, better) in const [
                    ('task', 'Aufgabenbewältigung', 4.0, null, null),
                    (
                      'communication',
                      'Kommunikative Gestaltung',
                      3.0,
                      'Bitte können Sie mir die Hausaufgaben schicken?',
                      'Könnten Sie mir bitte die Hausaufgaben schicken?',
                    ),
                    (
                      'correctness',
                      'Korrektheit',
                      2.0,
                      'Am Montag ich habe einen Termin mit mein Sohn.',
                      'Am Montag habe ich einen Termin mit meinem Sohn.',
                    ),
                    (
                      'vocabulary',
                      'Wortschatz',
                      3.0,
                      'Er ist seit einer Woche krank.',
                      null,
                    ),
                  ])
                    {
                      'key': key,
                      'title': title,
                      'points': points,
                      'most': 5.0,
                      'said': said,
                      'better': better,
                    },
                ],
                'roughly': 'ungefähr A2',
                'next_steps': [
                  {
                    'kind': 'grammar',
                    'key': 'verb_second',
                    'line': 'Das Verb steht an Position 2',
                  },
                  {
                    'kind': 'review',
                    'key': 'letters',
                    'line': 'Die Fehler aus dem Brief wiederholen',
                  },
                ],
              },
        'task_points': [
          if (status == 'marked')
            for (final (i, done) in const [
              'clear',
              'clear',
              'clear',
              'missing',
            ].indexed)
              {
                'point': (course['points']! as List)[i],
                'done': done,
                'said': null,
                'better': done == 'missing'
                    ? 'Am Mittwoch bin ich wieder da.'
                    : null,
              },
        ],
        'marks': [
          if (status == 'marked' && text.isNotEmpty) ...[
            _mark('ich habe', 'habe ich', 'Das Verb steht an Position 2'),
            _mark('mein Sohn', 'meinem Sohn', 'Dativ nach „mit“'),
          ],
        ],
      };

  ApiClient api() => ApiClient(
    client: MockClient(answer),
    baseUrl: 'http://backend.test',
    accessToken: () async => 'token-mia',
    readTimeout: const Duration(seconds: 2),
    writeTimeout: const Duration(seconds: 2),
    retryPauses: const [],
  );

  Future<http.Response> answer(http.Request request) async {
    requests.add('${request.method} ${request.url.path}');
    if (!reachable) throw const SocketException('No route to host');
    switch ((request.method, request.url.path)) {
      case ('GET', '/v1/me/letters'):
        return _json(page, 200);
      case ('POST', '/v1/me/letters'):
        handedIn.add((
          request.headers['Idempotency-Key'],
          jsonDecode(request.body) as Map<String, dynamic>,
        ));
        onHandIn?.call();
        if (refusals.isNotEmpty) {
          return _json({'detail': 'x'}, refusals.removeAt(0));
        }
        _asked = 0;
        letters = [brief('waiting')];
        return _json(letter('waiting'), 202);
      case ('POST', '/v1/me/letters/l1/again'):
        _asked = 0;
        way = ['marking', 'marked'];
        return _json(letter('waiting'), 202);
      case ('GET', '/v1/me/letters/l1'):
        final status = way[_asked < way.length ? _asked : way.length - 1];
        _asked++;
        letters = [brief(status)];
        if (status == 'marked') left = 0;
        return _json(letter(status), 200);
      case ('PATCH', '/v1/me'):
        return _json({}, 200);
    }
    return _json({'detail': 'x'}, 404);
  }

  static http.Response _json(Object body, int status) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

/// What stands on the page, as one text.
String onPage(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join('\n');
