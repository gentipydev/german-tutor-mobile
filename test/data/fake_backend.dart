import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'package:crypto/crypto.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The backend as the app sees it (german-tutor-backend, branch
/// `themen-kurs`): each learner's profile, notebook, topic results,
/// stations and kept words, by the token they sign with (`token-<user>`);
/// the content as the content route serves it (test/topics/topics.json is
/// the set `topics.v3`; the older sets hold its classic step kinds); the
/// course's switches with the start-up call; ETags on every GET (304 when
/// they match); Idempotency-Key replays; Edited-At's latest edit wins.
///
/// [reachable] off: no connection. [status]: every call answers it. [hold]:
/// calls wait for it.
class FakeBackend {
  FakeBackend({
    this.legacy = false,
    this.course = true,
    this.grammar = false,
    this.grammarStages = false,
    this.grammarPath,
    this.courseLevels = const ['A0', 'A1', 'A2'],
    this.limitLevels = const ['A0', 'A1', 'A2'],
  }) {
    final file = jsonDecode(
      File('test/topics/topics.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    contentVersion = file['version'] as String;
    content = (file['topics'] as List).cast<Map<String, dynamic>>();
  }

  /// An older backend: no start-up call, no content routes, no keys.
  final bool legacy;

  /// A backend that knows the course (the set `topics.v3`, stations, the
  /// switches). Off: the one of before it (2026-12-16), which answers
  /// `?v=3` with the classic kinds and says nothing of a course.
  final bool course;

  /// Whether it serves the grammar cards (the set `grammar`, the course's
  /// phase 4: test/grammar/grammar.json).
  final bool grammar;

  /// Whether it has them with their scenes and practice too (the set
  /// `grammar.v2`, 2026-12-21: test/pieces/grammar_v2.json).
  bool grammarStages;

  /// The grammar path as served (the set `grammar.path`, 2026-12-21); null:
  /// a backend from before it.
  Map<String, dynamic>? grammarPath;

  /// The grammar cards as served.
  late Map<String, dynamic> grammarSet = jsonDecode(
    File('test/grammar/grammar.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  late Map<String, dynamic> grammarSetV2 = jsonDecode(
    File('test/pieces/grammar_v2.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  /// The learners' course state (phase 4): cards by key (the latest edit
  /// wins), days (each count only grows), and what the brain knows.
  final courseCards = <String, Map<String, Map<String, dynamic>>>{};
  final courseDays = <String, Map<String, Map<String, dynamic>>>{};
  final courseWords = <String, List<Map<String, dynamic>>>{};
  final coursePatterns = <String, List<Map<String, dynamic>>>{};

  /// The course's switches, as the start-up call sends them.
  List<String> courseLevels, limitLevels;

  /// The newer features that are on: an app that asks (`?can=`) is told those
  /// of them it has. Null: a backend from before them, which says nothing.
  Set<String>? features;

  /// Another level it suggests ([levelOfferJson]), to an app that asks for
  /// `level` while that is on: with the start-up call and by itself. Gone once
  /// it is answered, or the level is another one.
  Map<String, dynamic>? levelOffer;

  static Map<String, dynamic> levelOfferJson(
    String kind,
    String level,
    String to, {
    int noes = 0,
  }) => {
    'kind': kind,
    'level': level,
    'to': to,
    'name': '$kind-$level-$to-1767139200-$noes',
  };

  /// A feature's own answers, asked before every other: by method and path
  /// ("GET /v1/me/appointments"), the JSON it answers; null: a 404.
  final also = <String, Map<String, dynamic>? Function(http.Request request)>{};

  /// Paths that can't be read now (503).
  final broken = <String>{};

  /// The step kinds every app knows.
  static const classic = {
    'words',
    'dialogue',
    'gap',
    'build',
    'article',
    'match',
    'reading',
    'expressions',
    'choice',
    'argue',
  };

  /// A topic as the sets from before the course hold it.
  static Map<String, dynamic> classicOf(Map<String, dynamic> topic) {
    final steps = [
      for (final s in topic['steps'] as List)
        if (classic.contains(s['kind'])) s,
    ];
    return {
      for (final MapEntry(:key, :value) in topic.entries)
        if (key != 'course') key: value,
      'steps': steps,
      'step_count': steps.length,
      'questions': steps.fold<int>(0, (n, s) => n + questionsIn(s as Map)),
    };
  }

  static int questionsIn(Map<dynamic, dynamic> step) => switch (step['kind']) {
    'words' || 'expressions' || 'listen' || 'grammar' => 0,
    'dialogue' =>
      (step['lines'] as List).where((l) => l['choices'] != null).length,
    'match' => (step['pairs'] as List).length,
    'reading' => (step['questions'] as List).length,
    'argue' => 5,
    _ => 1,
  };

  List<Map<String, dynamic>> get classicContent => [
    for (final t in content) classicOf(t),
  ];

  /// The version of the sets from before the course.
  String get classicVersion => 'classic-$contentVersion';

  late String contentVersion;
  late List<Map<String, dynamic>> content;

  bool reachable = true;
  int? status;
  Completer<void>? hold;
  final requests = <http.Request>[];

  /// The live minutes, as `/v1/me/allowance` says them; null: a backend
  /// from before them.
  Map<String, dynamic>? allowance;

  /// Each learner's profile (`/v1/me`), notebook parts and topic results.
  final me = <String, Map<String, dynamic>>{};
  final editedAt = <String, Map<String, DateTime>>{};
  final notebook = <String, Map<String, Map<String, dynamic>>>{};
  final progress = <String, Map<String, Map<String, dynamic>>>{};
  final kept = <String, Map<String, Set<String>>>{};
  final stations = <String, Map<String, Map<String, String>>>{};
  final keys = <String, Map<String, (String, Map<String, dynamic>)>>{};

  /// How often each write was done (not replayed).
  final writes = <String>[];

  /// Who has deleted their account: their token is refused from then on.
  final gone = <String>{};

  Map<String, dynamic> profile(
    String user, {
    String level = 'A2',
    bool onboarded = true,
  }) => me[user] ??= {
    'id': user,
    'display_name': user[0].toUpperCase() + user.substring(1),
    'level': level,
    'onboarded': onboarded,
    'topics': <String>[],
    'preferences': <String, dynamic>{},
    'automatic': LearnerPatch.automaticFor({'level': level}),
  };

  http.Client get client => MockClient(_answer);

  ApiClient api({DateTime Function()? clock, String? Function()? token}) =>
      ApiClient(
        client: client,
        baseUrl: 'http://backend.test',
        accessToken: () async => token == null
            ? 'token-mia'
            : switch (token()) {
                final user? => 'token-$user',
                null => null,
              },
        readTimeout: const Duration(seconds: 2),
        writeTimeout: const Duration(seconds: 2),
        retryPauses: const [],
        clock: clock,
      );

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    if (hold case final h?) await h.future;
    if (!reachable) throw const SocketException('No route to host');
    if (status case final code?) return http.Response('{"detail": "x"}', code);
    final user = request.headers['Authorization']?.replaceFirst(
      'Bearer token-',
      '',
    );
    if (user == null) return http.Response('', 401);
    final path = request.url.path;
    final method = request.method;
    if (method == 'DELETE' && path == '/v1/me') {
      gone.add(user);
      for (final theirs in <Map<String, Object?>>[
        me,
        notebook,
        progress,
        kept,
        stations,
        courseCards,
        courseDays,
      ]) {
        theirs.remove(user);
      }
      writes.add('$method $path');
      return http.Response('', 204);
    }
    if (gone.contains(user)) return http.Response('{"detail": "x"}', 401);
    if (broken.contains(path)) return http.Response('{"detail": "x"}', 503);
    if (also['$method $path'] case final answer?) {
      if (method != 'GET') writes.add('$method $path');
      return switch (answer(request)) {
        final body? => _json(body),
        null => http.Response('{"detail": "not found"}', 404),
      };
    }
    if (method == 'GET') {
      final body = _get(user, path, request.url.queryParameters);
      if (body == null) return http.Response('{"detail": "not found"}', 404);
      final etag = path.startsWith('/v1/content/') && body['version'] != null
          ? '"${body['version']}"'
          : '"${sha256.convert(utf8.encode(jsonEncode(body))).toString().substring(0, 32)}"';
      final asked = request.headers['If-None-Match'];
      if (asked != null && asked.replaceFirst('W/', '') == etag) {
        return http.Response('', 304, headers: {'etag': etag});
      }
      return _json(
        body,
        headers: {'etag': etag, 'date': HttpDate.format(DateTime.now())},
      );
    }
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    final key = legacy ? null : request.headers['Idempotency-Key'];
    final fingerprint = '$method $path ${jsonEncode(body)}';
    if (key != null) {
      final stored = keys[user]?[key];
      if (stored != null) {
        if (stored.$1 != fingerprint) {
          return http.Response('{"detail": "reused"}', 422);
        }
        return _json(stored.$2, headers: {'idempotent-replayed': 'true'});
      }
    }
    final answer = _write(
      user,
      method,
      path,
      body,
      request.headers['Edited-At'],
    );
    if (answer == null) return http.Response('{"detail": "no"}', 404);
    if (answer case {'refused': true}) {
      return http.Response('{"detail": "refused"}', 422);
    }
    writes.add('$method $path');
    if (key != null) (keys[user] ??= {})[key] = (fingerprint, answer);
    return _json(answer);
  }

  Map<String, dynamic>? _get(
    String user,
    String path,
    Map<String, String> query,
  ) {
    switch (path) {
      case '/v1/bootstrap':
        if (legacy) return null;
        final p = profile(user);
        return {
          'me': p,
          'tutor': (p['preferences'] as Map)['tutor'],
          'content': _sets,
          if (course)
            'course': {'levels': courseLevels, 'limit_levels': limitLevels},
          if (features case final on? when query['can'] != null)
            'features': [
              for (final name in query['can']!.split(','))
                if (on.contains(name)) name,
            ],
          if ((query['can'] ?? '').split(',').contains('level') && _levelOn)
            'level_offer': ?levelOffer,
        };
      case '/v1/me/level-offer':
        return _levelOn ? {'offer': levelOffer} : null;
      case '/v1/me':
        return profile(user);
      case '/v1/me/allowance':
        return allowance;
      case '/v1/content/manifest':
        return legacy ? null : {'sets': _sets};
      case '/v1/content/topics':
        if (legacy) return null;
        return course && (int.tryParse(query['v'] ?? '') ?? 1) >= 3
            ? {'version': contentVersion, 'topics': content}
            : {'version': classicVersion, 'topics': classicContent};
      case '/v1/content/grammar':
        return grammarStages && query['v'] == '2'
            ? grammarSetV2
            : grammar
            ? grammarSet
            : null;
      case '/v1/content/path':
        return grammarPath;
      case '/v1/me/course':
        if (legacy || !course) return null;
        final days = courseDays[user]?.values.toList() ?? [];
        return {
          'cards': courseCards[user]?.values.toList() ?? [],
          'days': days..sort((a, b) => '${a['day']}'.compareTo('${b['day']}')),
          'words': courseWords[user] ?? [],
          'patterns': coursePatterns[user] ?? [],
        };
      case '/v1/me/topics':
        if (legacy) return null;
        return {
          'help': _help(user),
          'topics': [
            for (final t in content)
              {
                'id': t['id'],
                'progress': progress[user]?[t['id']],
                'saved': _saved(user, t),
                if (course) 'stations': _stations(user, t),
              },
          ],
        };
      case '/v1/topics':
        return {
          'help': _help(user),
          'topics': [
            for (final t in classicContent)
              {...t, 'progress': progress[user]?[t['id']]}..remove('steps'),
          ],
        };
    }
    if (path.startsWith('/v1/topics/')) {
      final id = path.substring('/v1/topics/'.length);
      final t = classicContent.where((t) => t['id'] == id).firstOrNull;
      if (t == null) return null;
      return {
        ...t,
        'help': _help(user),
        'saved': _saved(user, t),
        'progress': progress[user]?[id],
      };
    }
    if (path.startsWith('/v1/notebook')) {
      final parts = notebook[user] ??= {};
      final key = query.containsKey('before')
          ? '$path?before=${query['before']}'
          : path;
      return parts[key];
    }
    return null;
  }

  bool get _levelOn => features?.contains('level') ?? false;

  Map<String, dynamic>? _write(
    String user,
    String method,
    String path,
    Map<String, dynamic> body,
    String? edited,
  ) {
    if (method == 'PATCH' && path == '/v1/me') {
      final said = switch (body['preferences']) {
        {'level_offer': final Map<String, dynamic> said} => said,
        _ => null,
      };
      if (said != null || body['level_source'] == 'tutor') {
        // (A backend from before it refuses what it doesn't know.)
        if (!_levelOn || said == null) return {'refused': true};
        if (said['offer'] != levelOffer?['name']) {
          // What it answers is gone: all stays as it is.
          return profile(user);
        }
      }
      if (said != null || body.containsKey('level')) levelOffer = null;
      final at =
          (edited == null ? null : DateTime.tryParse(edited)) ??
          DateTime.now().toUtc();
      final times = editedAt[user] ??= {};
      final kept = <String, Object?>{};
      for (final MapEntry(:key, :value) in body.entries) {
        if (key == 'preferences' && value is Map) {
          final prefs = <String, Object?>{};
          for (final MapEntry(key: name, value: choice) in value.entries) {
            final t = times['preferences.$name'];
            if (t != null && t.isAfter(at)) continue;
            prefs['$name'] = choice;
            times['preferences.$name'] = at;
          }
          if (prefs.isNotEmpty) kept['preferences'] = prefs;
        } else {
          final t = times[key];
          if (t != null && t.isAfter(at)) continue;
          kept[key] = value;
          times[key] = at;
        }
      }
      if (body['topics'] case final List topics
          when topics.contains('refuse-me')) {
        return {'refused': true};
      }
      if (body['timezone'] == 'Nowhere/Else') return {'refused': true};
      final updated = LearnerPatch.applyPatch(profile(user), kept);
      updated['automatic'] = LearnerPatch.automaticFor(updated);
      return me[user] = updated;
    }
    if (method == 'POST' && path == '/v1/me/course/cards') {
      final mine = courseCards[user] ??= {};
      var stored = 0;
      for (final c in (body['cards'] as List).cast<Map<String, dynamic>>()) {
        final was = mine[c['key']];
        if (was != null &&
            !DateTime.parse(was['edited_at'] as String)
                .isBefore(DateTime.parse(c['edited_at'] as String))) {
          continue;
        }
        mine[c['key'] as String] = c;
        stored++;
      }
      return {'stored': stored};
    }
    if (method == 'POST' && path == '/v1/me/course/days') {
      final mine = courseDays[user] ??= {};
      for (final d in (body['days'] as List).cast<Map<String, dynamic>>()) {
        final was = mine[d['day']];
        int most(String key) =>
            max((was?[key] as int?) ?? 0, (d[key] as int?) ?? 0);
        mine[d['day'] as String] = {
          'day': d['day'],
          'seconds': most('seconds'),
          'live_seconds': most('live_seconds'),
        };
      }
      return {'stored': (body['days'] as List).length};
    }
    final m = RegExp(r'^/v1/topics/([^/]+)/(progress|words|stations)$')
        .firstMatch(path);
    if (method == 'POST' && m != null) {
      final id = m.group(1)!;
      final topic = content.where((t) => t['id'] == id).firstOrNull;
      if (topic == null) return null;
      if (m.group(2) == 'stations') {
        if (!course) return null;
        final station = body['station'] as String;
        final own = {
          for (final s in topic['steps'] as List) _stationOf['${s['kind']}'],
          if (topic['course'] != null) 'probe',
        };
        if (!own.contains(station)) return {'refused': true};
        final at = body['at'] as String? ?? '2026-12-16T12:00:00Z';
        ((stations[user] ??= {})[id] ??= {})[station] = at;
        return {
          'station': station,
          'first_done_at': at,
          'done_at': at,
          'times': 1,
        };
      }
      if (m.group(2) == 'progress') {
        final correct = body['correct'] as int, total = body['total'] as int;
        // The classic count (an app from before the course) to the whole one.
        final least = classicOf(topic)['questions'] as int;
        final most = course ? topic['questions'] as int : least;
        if (total < least || total > most) return {'refused': true};
        final old = progress[user]?[id];
        final first = old == null;
        final up =
            old != null &&
            correct * (old['best_total'] as int) >
                (old['best_correct'] as int) * total;
        final now = DateTime.utc(2026, 12, 16, 12).toIso8601String();
        final p = (progress[user] ??= {})[id] = {
          'best_correct': first || up ? correct : old['best_correct'],
          'best_total': first || up ? total : old['best_total'],
          'last_correct': correct,
          'last_total': total,
          'times_done': first ? 1 : (old['times_done'] as int) + 1,
          'first_done_at': first ? now : old['first_done_at'],
          'last_done_at': now,
        };
        return {'progress': p, 'improved': up, 'first': first};
      }
      final lemma = body['lemma'] as String;
      final words = (kept[user] ??= {})[id] ??= {};
      final already = words.contains(lemma);
      words.add(lemma);
      return {
        'status': already ? 'already' : 'saved',
        'saved_at': '2026-12-16T12:00:00+00:00',
      };
    }
    return null;
  }

  Map<String, String> get _sets => {
    'topics': classicVersion,
    'topics.v2': classicVersion,
    if (course) 'topics.v3': contentVersion,
    if (grammar) 'grammar': grammarSet['version'] as String,
    if (grammarStages) 'grammar.v2': grammarSetV2['version'] as String,
    if (grammarPath case final path?) 'grammar.path': path['version'] as String,
  };

  static const _stationOf = {
    'words': 'words',
    'listen': 'listen',
    'dialogue': 'dialogue',
    'gap': 'exercises',
    'build': 'exercises',
    'article': 'exercises',
    'match': 'exercises',
    'choice': 'exercises',
    'hear_pick': 'exercises',
    'hear_build': 'exercises',
    'hear_word': 'exercises',
    'grammar': 'grammar',
    'reading': 'reading',
    'expressions': 'expressions',
    'argue': 'argue',
  };

  /// As the backend: what was reported, and for a training with a result
  /// its words, dialogue and exercises.
  Map<String, String> _stations(String user, Map<String, dynamic> topic) {
    final id = topic['id'];
    final result = progress[user]?[id];
    return {
      if (result != null && topic['format'] == 'training')
        for (final s in const ['words', 'dialogue', 'exercises'])
          s: result['first_done_at'] as String,
      ...?stations[user]?[id],
    };
  }

  bool _help(String user) =>
      const {'A0', 'A1'}.contains(profile(user)['level']);

  List<String> _saved(String user, Map<String, dynamic> topic) {
    final words = kept[user]?[topic['id']] ?? const <String>{};
    return [
      for (final step in topic['steps'] as List)
        if (step['kind'] == 'words')
          for (final w in step['words'] as List)
            if (words.contains(w['de'])) w['de'] as String,
    ];
  }

  static http.Response _json(
    Object body, {
    Map<String, String> headers = const {},
  }) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json', ...headers},
  );

  /// The requests made, as `METHOD path` (and `[304]` for a not-modified
  /// answer is up to the caller).
  List<String> get calls => [
    for (final r in requests) '${r.method} ${r.url.path}',
  ];
}
