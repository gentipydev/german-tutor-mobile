import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../auth/auth_service.dart';
import '../config/env.dart';
import 'topic_models.dart';

/// Why a topic call failed: no connection (or no answer in time), the
/// sign-in isn't accepted, the backend failed or refused, or there is no
/// such topic (or word).
enum TopicFailure { offline, signIn, server, notFound }

class TopicException implements Exception {
  const TopicException(this.kind, [this.message = '']);

  final TopicFailure kind;
  final String message;

  @override
  String toString() => 'TopicException(${kind.name}): $message';
}

/// Where the topics come from: the backend ([TopicApi]), or a stand-in in
/// tests.
abstract interface class TopicSource {
  Future<TopicList> topics();
  Future<TopicDetail> topic(String id);

  /// The learner finished [id] with [correct] of its [total] questions.
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  });

  /// "Merken": [lemma], one of [id]'s words, into the learner's notebook.
  /// True if it's kept now, false if it was kept already.
  Future<bool> keep(String id, String lemma);

  void close();
}

/// The backend's topic routes (`/v1/topics…`), signed with the learner's
/// Supabase access token as the notebook's are (`NotebookApi`).
class TopicApi implements TopicSource {
  TopicApi({
    http.Client? client,
    this._baseUrl,
    Future<String?> Function()? accessToken,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client(),
       _accessToken = accessToken ?? AuthService.instance.accessToken;

  final http.Client _client;

  /// The backend's HTTP base URL; null uses [Env.backendHttpUrl].
  final String? _baseUrl;
  final Future<String?> Function() _accessToken;

  /// How long each call may take.
  final Duration timeout;

  String get _base => (_baseUrl ?? Env.backendHttpUrl.toString()).replaceFirst(
    RegExp(r'/+$'),
    '',
  );

  static String _path(String id) => '/v1/topics/${Uri.encodeComponent(id)}';

  @override
  Future<TopicList> topics() async =>
      TopicList.fromJson(await _send('GET', '/v1/topics'));

  @override
  Future<TopicDetail> topic(String id) async {
    final json = await _send('GET', _path(id));
    try {
      return TopicDetail.fromJson(json);
    } on FormatException catch (e) {
      throw TopicException(TopicFailure.server, 'GET ${_path(id)}: $e');
    }
  }

  @override
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  }) async => FinishResult.fromJson(
    await _send('POST', '${_path(id)}/progress', {
      'correct': correct,
      'total': total,
    }),
  );

  @override
  Future<bool> keep(String id, String lemma) async {
    final json = await _send('POST', '${_path(id)}/words', {'lemma': lemma});
    return json['status'] == 'saved';
  }

  Future<Json> _send(String method, String path, [Json? body]) async {
    final String? token;
    try {
      token = await _accessToken();
    } on AuthException catch (e) {
      // A refresh the auth server refused (400/401/403) is a sign-in that
      // no longer holds; anything else (no network) is being offline.
      final refused = const {'400', '401', '403'}.contains(e.statusCode);
      throw TopicException(
        refused ? TopicFailure.signIn : TopicFailure.offline,
        e.message,
      );
    } catch (e) {
      throw TopicException(TopicFailure.offline, '$e');
    }
    if (token == null) {
      throw const TopicException(TopicFailure.signIn, 'Not signed in.');
    }
    final uri = Uri.parse('$_base$path');
    final headers = {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };
    final http.Response response;
    try {
      response =
          await (method == 'GET'
                  ? _client.get(uri, headers: headers)
                  : _client.post(uri, headers: headers, body: jsonEncode(body)))
              .timeout(timeout);
    } on TimeoutException {
      throw TopicException(
        TopicFailure.offline,
        '$method $path took over ${timeout.inSeconds} s.',
      );
    } on SocketException catch (e) {
      throw TopicException(TopicFailure.offline, '$e');
    } on http.ClientException catch (e) {
      throw TopicException(TopicFailure.offline, '$e');
    }
    final kind = switch (response.statusCode) {
      200 => null,
      401 || 403 => TopicFailure.signIn,
      404 => TopicFailure.notFound,
      _ => TopicFailure.server,
    };
    if (kind != null) {
      throw TopicException(kind, '$method $path: ${response.statusCode}');
    }
    try {
      // UTF-8 whatever the headers say: German words have umlauts.
      return jsonDecode(utf8.decode(response.bodyBytes)) as Json;
    } on Object catch (e) {
      throw TopicException(TopicFailure.server, '$method $path: $e');
    }
  }

  @override
  void close() => _client.close();
}
