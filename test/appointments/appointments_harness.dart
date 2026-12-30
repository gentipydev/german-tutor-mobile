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

Map<String, String> both(String de, String en) => {'de': de, 'en': en};

Map<String, dynamic> _place(
  String id,
  String de,
  String en,
  List<Map<String, String>> phrases, {
  bool letter = false,
}) => {
  'id': id,
  'letter': letter,
  'name': both(de, en),
  'role': both('der Berater', 'the adviser'),
  'matters': [both('ein Konto eröffnen', 'opening an account')],
  'facts': [
    {
      ...both(
        'Ein Basiskonto darf die Bank nur in wenigen Fällen ablehnen.',
        'A bank may refuse a basic account in a few cases only.',
      ),
      'source': '§ 34 ZKG',
      'url': 'https://www.gesetze-im-internet.de/zkg/',
      'read': '2026-12-24',
    },
  ],
  'situation': both('Du hast einen Termin.', 'You have an appointment.'),
  'phrases': phrases,
};

final slower = both(
  'Können Sie das bitte langsamer sagen?',
  'Could you say that more slowly, please?',
);
final account = both(
  'Ich möchte ein Konto eröffnen.',
  "I'd like to open an account.",
);
final unwell = both("Es geht mir nicht gut.", "I'm not well.");

/// The backend's part of it (app/api/routes/appointments.py), with two places.
class AppointmentsBackend {
  bool reachable = true;

  /// It has a model that words the rehearsals.
  bool words = true;

  /// A date it refuses.
  bool refuses = false;

  /// Until this is completed nothing is answered: a slow line, or the model at
  /// work.
  Completer<void>? holds;
  final requests = <http.Request>[];
  final appointments = <String, Map<String, dynamic>>{};
  var facts = <Map<String, dynamic>>[];

  static final places = [
    _place('bank', 'Bank', 'Bank', [account, slower, unwell]),
    _place('arzt', 'Arztpraxis', "Doctor's surgery", [unwell, slower, account]),
  ];

  /// A backend from before the letters has none.
  bool hasLetters = true;
  static final letters = [
    _place('brief_termin', 'Ein Termin', 'An appointment', [
      unwell,
      slower,
      account,
    ], letter: true),
    _place('brief_zahlung', 'Eine Zahlung', 'A payment', [
      account,
      slower,
      unwell,
    ], letter: true),
  ];

  Iterable<Map<String, dynamic>> get puts => requests
      .where((r) => r.method == 'PUT')
      .map((r) => jsonDecode(r.body) as Map<String, dynamic>);

  ApiClient api() => ApiClient(
    client: MockClient(_answer),
    baseUrl: 'http://backend.test',
    accessToken: () async => 'token-mia',
    readTimeout: const Duration(seconds: 5),
    writeTimeout: const Duration(seconds: 5),
    retryPauses: const [],
  );

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    if (!reachable) throw http.ClientException('No route to host');
    await holds?.future;
    final path = request.url.path, id = request.url.pathSegments.last;
    switch ((request.method, path)) {
      case ('GET', '/v1/appointments/situations'):
        return _json({
          'situations': places,
          if (hasLetters) 'letters': letters,
        });
      case ('GET', '/v1/appointments'):
        List<Object?> all(bool letter) => [
          for (final a in appointments.values)
            if ((a['letter'] == true) == letter) a,
        ];
        return _json({'appointments': all(false), 'letters': all(true)});
      case ('GET', '/v1/me/facts'):
        return _json({'facts': facts});
      case ('DELETE', _) when path.startsWith('/v1/me/facts/'):
        facts = [
          for (final f in facts)
            if (f['id'] != id) f,
        ];
        return http.Response('', 204);
      case ('DELETE', _):
        return http.Response('', appointments.remove(id) == null ? 404 : 204);
      case ('PUT', _):
        if (refuses) return http.Response('{"detail": "no"}', 422);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return _json(appointments[id] = _made(id, body));
    }
    return http.Response('', 404);
  }

  Map<String, dynamic> _made(String id, Map<String, dynamic> body) {
    final place = [
      ...places,
      ...letters,
    ].firstWhere((p) => p['id'] == body['situation']);
    final at = DateTime.parse(body['at'] as String);
    final wording = body['wording'] as Map?;
    final before = appointments[id];
    final own = body['matter'] != null && words;
    final stays = body['matter'] == null && before?['personal'] == true;
    return {
      'id': id,
      'situation': body['situation'],
      'letter': place['letter'],
      'at': body['at'],
      'day_only': body['day_only'],
      'over_at': at
          .add(Duration(hours: body['day_only'] == true ? 6 : 1))
          .toIso8601String(),
      'asked': false,
      'personal': own || stays,
      'kept':
          (own || stays) &&
          body['situation'] != 'arzt' &&
          place['letter'] != true,
      'scene': wording?['scene'] ?? place['situation'],
      'phrases':
          wording?['phrases'] ??
          (own
              ? [both('Zu mir: ${body['matter']}.', 'My own.'), slower, account]
              : stays
              ? before!['phrases']
              : place['phrases']),
    };
  }

  static http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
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
      home: AmbientWash(child: page),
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
