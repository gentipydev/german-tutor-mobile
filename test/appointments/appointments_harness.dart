import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment_sound.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/live/mic_check.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Thursday, 24 December 2026, ten o'clock.
final now = DateTime(2026, 12, 24, 10);

Map<String, String> both(String de, String en) => {'de': de, 'en': en};

Map<String, dynamic> _fact(String de, String en, String source) => {
  ...both(de, en),
  'source': source,
  'url': 'https://www.gesetze-im-internet.de/zkg/',
  'read': '2026-12-24',
};

/// A reason people go to a place for, with its own rehearsal.
Map<String, dynamic> _reason(
  String id,
  Map<String, String> matter,
  List<Map<String, String>> phrases, {
  required Map<String, dynamic> fact,
}) => {
  'id': id,
  'matter': matter,
  'role': both('der Berater', 'the adviser'),
  'scene': both('Du bist da wegen: ${matter['de']}', 'You are there.'),
  'first_words': 'Guten Tag! Was kann ich für dich tun?',
  'phrases': [
    for (final p in phrases) {...p, 'other': <String>[]},
  ],
  'questions': <Object>[],
  'papers': <Object>[],
  'facts': [fact],
};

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
    _fact(
      'Ein Basiskonto darf die Bank nur in wenigen Fällen ablehnen.',
      'A bank may refuse a basic account in a few cases only.',
      '§ 34 ZKG',
    ),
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
final papers = both(
  'Welche Unterlagen brauchen Sie von mir?',
  'Which documents do you need from me?',
);
final lost = both('Ich habe meine Karte verloren.', "I've lost my card.");
final since = both(
  'Ich habe das seit drei Tagen.',
  "I've had it for three days.",
);

/// What the backend answers to `GET /v1/appointments/situations` since 1 January
/// 2027, every text of it. Written anew in the backend's folder, as JSON, from
/// `app.api.routes.appointments._all_of_them()`.
final real = jsonDecode(
  File('test/appointments/situations.json').readAsStringSync(),
) as Map<String, dynamic>;

/// The learner's own appointment for one of the real reasons, tomorrow at 9:30.
Map<String, dynamic> realOne(
  String place,
  String reason, {
  String id = 'a1',
  DateTime? at,
}) {
  final its = [
    ...(real['situations'] as List),
    ...(real['letters'] as List),
  ].cast<Map<String, dynamic>>().firstWhere((p) => p['id'] == place);
  final one = [
    ...(its['reasons'] as List),
    its['general'],
  ].cast<Map<String, dynamic>>().firstWhere((r) => r['id'] == reason);
  final letter = its['letter'] as bool;
  final when = at ?? DateTime(2026, 12, 25, letter ? 12 : 9, letter ? 0 : 30);
  return {
    'id': id,
    'situation': place,
    'letter': letter,
    'at': when.toUtc().toIso8601String(),
    'day_only': letter,
    'over_at': when
        .add(Duration(hours: letter ? 6 : 1))
        .toUtc()
        .toIso8601String(),
    'asked': false,
    'personal': reason != 'general',
    'kept': its['private'] != true,
    'reason': reason,
    'scene': one['scene'],
    'phrases': one['phrases'],
  };
}

/// The backend's part of it (app/api/routes/appointments.py), with two places.
class AppointmentsBackend {
  /// Instead of the two places: [real].
  Map<String, dynamic>? all;

  bool reachable = true;

  /// It has a model that words the rehearsals.
  bool words = true;

  /// A date it refuses.
  bool refuses = false;

  /// It has a scene for each reason and knows the three rounds of a rehearsal
  /// (since 2026-12-31).
  bool rounds = false;
  static final reasons = {
    'bank': [
      _reason(
        'konto_eroeffnen',
        both('Ich möchte ein Konto eröffnen.', 'Open an account'),
        [account, papers, slower],
        fact: _fact(
          'Für ein Konto brauchst du einen Ausweis.',
          'You need an ID for an account.',
          '§ 12 GwG',
        ),
      ),
      _reason(
        'karte_verloren',
        both('Ich habe meine Karte verloren.', "I've lost my card"),
        [lost, papers, slower],
        fact: _fact(
          'Sperr die Karte sofort.',
          'Block the card at once.',
          '§ 675l BGB',
        ),
      ),
    ],
    'arzt': [
      _reason(
        'schmerzen',
        both('Ich habe Schmerzen.', "I'm in pain"),
        [unwell, since, slower],
        fact: _fact(
          'Der Arzt sagt nichts weiter.',
          'The doctor tells nobody.',
          '§ 203 StGB',
        ),
      ),
    ],
  };

  /// Of these places the tutor is told no reason, and nothing of it is kept.
  static const private = {'arzt', 'brief_termin', 'brief_zahlung'};

  /// How the calls went, by their ids (`/v1/me/calls/{id}`).
  final calls = <String, Map<String, dynamic>>{};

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
        return _json(situations);
      case ('GET', _) when path.startsWith('/v1/me/calls/'):
        final call = calls[id];
        return call == null ? http.Response('', 404) : _json(call);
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

  /// The answer to `GET /v1/appointments/situations`.
  Map<String, dynamic> get situations =>
      all ??
      {
        'situations': [for (final p in places) _asItIsNow(p)],
        if (hasLetters) 'letters': [for (final l in letters) _asItIsNow(l)],
        if (rounds) 'rounds': 3,
      };

  Map<String, dynamic> _asItIsNow(Map<String, dynamic> place) => !rounds
      ? place
      : {
          ...place,
          if (reasons[place['id']] case final its?)
            'matters': [for (final r in its) r['matter']],
          'reasons': reasons[place['id']] ?? const <Object>[],
          'private': private.contains(place['id']),
        };

  Map<String, dynamic> _made(String id, Map<String, dynamic> body) {
    final place =
        [
          ...(all?['situations'] ?? places) as List,
          ...(all?['letters'] ?? letters) as List,
        ].cast<Map<String, dynamic>>().firstWhere(
          (p) => p['id'] == body['situation'],
        );
    final rounds = this.rounds || all != null;
    final isPrivate = all == null
        ? private.contains(place['id'])
        : place['private'] == true;
    final its = all == null
        ? reasons[place['id']]
        : (place['reasons'] as List).cast<Map<String, dynamic>>();
    final at = DateTime.parse(body['at'] as String);
    final wording = body['wording'] as Map?;
    final before = appointments[id];
    final offered = !rounds
        ? null
        : its
              ?.where((r) => (r['matter'] as Map)['de'] == body['matter'])
              .firstOrNull;
    final own = offered != null || body['matter'] != null && words;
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
      'kept': (own || stays) && !isPrivate,
      if (rounds)
        'reason':
            wording?['reason'] ??
            offered?['id'] ??
            (stays ? before!['reason'] : 'general'),
      'scene': wording?['scene'] ?? offered?['scene'] ?? place['situation'],
      'phrases':
          wording?['phrases'] ??
          offered?['phrases'] ??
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

/// The sentences with these [names] are recorded in this test, a second and a half
/// each ([useSound] plays them).
void recorded(Iterable<String> names) {
  final before = AppointmentClips.current;
  addTearDown(() => AppointmentClips.current = before);
  AppointmentClips.current = AppointmentClips({
    for (final name in names)
      name: AppointmentClip(name, const Duration(milliseconds: 1500)),
  });
}

/// A microphone that hears what the test says.
class FakeTakes implements TakeRecorder {
  StreamController<MicChunk>? mic;
  final asked = <String>[];
  bool fails = false;

  /// So long it takes to open, and a take to be written.
  Duration opens = Duration.zero, writes = Duration.zero;

  @override
  Future<Stream<MicChunk>> start() async {
    asked.add('start');
    if (opens > Duration.zero) await Future<void>.delayed(opens);
    if (fails) throw StateError('no mic');
    return (mic = StreamController<MicChunk>()).stream;
  }

  @override
  Future<Take?> stop() async {
    asked.add('stop');
    unawaited(mic?.close());
    if (writes > Duration.zero) await Future<void>.delayed(writes);
    return (play: 'take');
  }

  @override
  Future<void> discard() async => asked.add('discard');

  /// So much speech, then a pause that ends the take.
  void speak({int loudMs = 800, int quietMs = 1300}) {
    for (var t = 0; t < loudMs + quietMs; t += 100) {
      mic!.add((
        rms: t < loudMs ? 0.2 : 0.005,
        length: const Duration(milliseconds: 100),
      ));
    }
  }
}

/// Plays a take for most of a second.
class FakeTakePlayer implements TakePlayer {
  final played = <String>[];
  Completer<void>? _plays;

  @override
  Future<void> play(String path) {
    played.add(path);
    final done = _plays = Completer<void>();
    Timer(const Duration(milliseconds: 900), () {
      if (!done.isCompleted) done.complete();
    });
    return done.future;
  }

  @override
  Future<void> stop() async {
    if (_plays case final now? when !now.isCompleted) now.complete();
  }

  @override
  Future<void> dispose() => stop();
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

/// The same with the phone's own store ([phone]), which answers in real time.
Future<void> store(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await settle(tester);
  }
}
