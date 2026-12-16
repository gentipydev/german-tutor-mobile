import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The backend as the app sees it (german-tutor-backend, branch `data`):
/// each learner's profile, notebook, topic results and kept words, by the
/// token they sign with (`token-<user>`); the content as the content route
/// serves it (test/topics/topics.json); ETags on every GET (304 when they
/// match); Idempotency-Key replays; Edited-At's latest edit wins.
///
/// [reachable] off: no connection. [status]: every call answers it. [hold]:
/// calls wait for it.
class FakeBackend {
  FakeBackend({this.legacy = false}) {
    final file = jsonDecode(
      File('test/topics/topics.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    contentVersion = file['version'] as String;
    content = (file['topics'] as List).cast<Map<String, dynamic>>();
  }

  /// An older backend: no start-up call, no content routes, no keys.
  final bool legacy;

  late String contentVersion;
  late List<Map<String, dynamic>> content;

  bool reachable = true;
  int? status;
  Completer<void>? hold;
  final requests = <http.Request>[];

  /// Each learner's profile (`/v1/me`), notebook parts and topic results.
  final me = <String, Map<String, dynamic>>{};
  final editedAt = <String, Map<String, DateTime>>{};
  final notebook = <String, Map<String, Map<String, dynamic>>>{};
  final progress = <String, Map<String, Map<String, dynamic>>>{};
  final kept = <String, Map<String, Set<String>>>{};
  final keys = <String, Map<String, (String, Map<String, dynamic>)>>{};

  /// How often each write was done (not replayed).
  final writes = <String>[];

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
    if (method == 'GET') {
      final body = _get(user, path, request.url.queryParameters);
      if (body == null) return http.Response('{"detail": "not found"}', 404);
      final etag = path == '/v1/content/topics'
          ? '"$contentVersion"'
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
          'content': {'topics': contentVersion, 'topics.v2': contentVersion},
        };
      case '/v1/me':
        return profile(user);
      case '/v1/content/manifest':
        return legacy
            ? null
            : {
                'sets': {'topics': contentVersion, 'topics.v2': contentVersion},
              };
      case '/v1/content/topics':
        return legacy ? null : {'version': contentVersion, 'topics': content};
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
              },
          ],
        };
      case '/v1/topics':
        return {
          'help': _help(user),
          'topics': [
            for (final t in content)
              {...t, 'progress': progress[user]?[t['id']]}..remove('steps'),
          ],
        };
    }
    if (path.startsWith('/v1/topics/')) {
      final id = path.substring('/v1/topics/'.length);
      final t = content.where((t) => t['id'] == id).firstOrNull;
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
      final key = path == '/v1/notebook/words' && query['saved'] == 'true'
          ? '/v1/notebook/words?saved'
          : query.containsKey('before')
          ? '$path?before=${query['before']}'
          : path;
      return parts[key];
    }
    return null;
  }

  Map<String, dynamic>? _write(
    String user,
    String method,
    String path,
    Map<String, dynamic> body,
    String? edited,
  ) {
    if (method == 'PATCH' && path == '/v1/me') {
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
      final updated = LearnerPatch.applyPatch(profile(user), kept);
      updated['automatic'] = LearnerPatch.automaticFor(updated);
      return me[user] = updated;
    }
    final m = RegExp(r'^/v1/topics/([^/]+)/(progress|words)$').firstMatch(path);
    if (method == 'POST' && m != null) {
      final id = m.group(1)!;
      final topic = content.where((t) => t['id'] == id).firstOrNull;
      if (topic == null) return null;
      if (m.group(2) == 'progress') {
        final correct = body['correct'] as int, total = body['total'] as int;
        if (total != topic['questions']) return {'refused': true};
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
