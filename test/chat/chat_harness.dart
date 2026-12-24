import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Thursday, 24 December 2026, ten o'clock.
final now = DateTime(2026, 12, 24, 10);

Map<String, dynamic> line(
  int seq,
  String speaker,
  String text, {
  String conversation = 'c1',
  DateTime? at,
  List<Map<String, dynamic>> marks = const [],
  bool reported = false,
}) => {
  'conversation': conversation,
  'seq': seq,
  'speaker': speaker,
  'text': text,
  'at': (at ?? now).toUtc().toIso8601String(),
  'marks': marks,
  'reported': reported,
};

/// "mit der Bus" in [text], corrected.
Map<String, dynamic> busMark(String text, {int seq = 1}) => {
  'turn_seq': seq,
  'start': text.indexOf('der Bus'),
  'end': text.indexOf('der Bus') + 'der Bus'.length,
  'said': 'der Bus',
  'correct': 'dem Bus',
  'key': 'case.dative_preposition',
  'label_de': 'Dativ nach „mit“',
  'description_de': 'Nach „mit“ steht immer der Dativ.',
  'description_en': 'After “mit” comes the dative, always.',
  'tutor_corrected': false,
};

const hello = {'key': 'middle1', 'text': 'Na, was hast du heute vor?'};

/// The backend's part of it (app/api/routes/chat.py). What a message gets is
/// said by the test: [says], [answers], [ends], [breaks].
class ChatBackend {
  bool reachable = true;

  /// The page hasn't changed since it was read (a 304).
  bool unchanged = false;

  /// What the next messages get instead of an answer.
  final refusals = <int>[];

  Map<String, dynamic> page = {
    'tutor': 'nico',
    'lines': <Map<String, dynamic>>[],
    'opening': hello,
    'left': 100,
    'max_chars': 1000,
  };

  final requests = <http.BaseRequest>[];
  final reports = <(String, Object?)>[];
  int? reportStatus;
  StreamController<List<int>> _open = StreamController();

  /// Each message as it came: its key and its body.
  List<(String?, Map<String, dynamic>)> get messages => [
    for (final r in requests)
      if (r.url.path == '/v1/me/chat/messages')
        (
          r.headers['Idempotency-Key'],
          jsonDecode((r as http.Request).body) as Map<String, dynamic>,
        ),
  ];

  void says(String name, Map<String, dynamic> data) =>
      _open.add(utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n'));

  /// The answer's end: both lines, as they are stored.
  void answers(
    String text,
    String answer, {
    int seq = 1,
    int left = 99,
    String conversation = 'c1',
  }) => says('done', {
    'message': line(seq, 'learner', text, conversation: conversation),
    'answer': line(seq + 1, 'tutor', answer, conversation: conversation),
    'left': left,
  });

  void ends() => unawaited(_open.close());

  void breaks() => _open.addError(http.ClientException('broken'));

  ApiClient api() => ApiClient(
    client: MockClient.streaming((request, body) async {
      final whole = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = await body.toBytes();
      requests.add(whole);
      if (!reachable) throw http.ClientException('No route to host');
      final path = request.url.path;
      if (path.endsWith('/report')) {
        reports.add((path, (jsonDecode(whole.body) as Map)['reason']));
        return _whole('', reportStatus ?? 204);
      }
      switch ((request.method, path)) {
        case ('GET', '/v1/me/chat'):
          return unchanged ? _whole('', 304) : _whole(jsonEncode(page), 200);
        case ('PATCH', '/v1/me'):
          return _whole('{}', 200);
        case ('POST', '/v1/me/chat/messages'):
          if (refusals.isNotEmpty) {
            return _whole('{"detail": "x"}', refusals.removeAt(0));
          }
          _open = StreamController();
          return http.StreamedResponse(_open.stream, 200);
      }
      return _whole('', 404);
    }),
    baseUrl: 'http://backend.test',
    accessToken: () async => 'token-mia',
    readTimeout: const Duration(seconds: 2),
    writeTimeout: const Duration(seconds: 2),
    retryPauses: const [],
  );

  static http.StreamedResponse _whole(String body, int status) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(body)),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
}

/// The phone's own store, Mia's.
Future<(AppDatabase, DocStore)> phone() async {
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  await db
      .into(db.metaEntries)
      .insert(
        MetaEntriesCompanion.insert(key: DocStore.ownerKey, value: 'mia'),
      );
  return (db, DocStore(db, 'mia'));
}

/// [page] on a phone of [size].
Future<void> show(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: AmbientWash(
        child: Material(type: MaterialType.transparency, child: page),
      ),
    ),
  );
  await settle(tester);
}

/// The backend's answers come in, and what they change is drawn.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
