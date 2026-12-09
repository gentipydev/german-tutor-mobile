import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../auth/auth_service.dart';
import '../config/env.dart';
import 'notebook_models.dart';

/// Why the notebook couldn't be read: no connection (or no answer in time),
/// the sign-in isn't accepted, the backend failed, or that conversation
/// isn't there (anymore).
enum NotebookFailure { offline, signIn, server, notFound }

class NotebookException implements Exception {
  const NotebookException(this.kind, [this.message = '']);

  final NotebookFailure kind;
  final String message;

  @override
  String toString() => 'NotebookException(${kind.name}): $message';
}

/// Where the notebook's data comes from: the backend ([NotebookApi]), or
/// fixtures ([DemoNotebook]) for working on the screen without one.
abstract interface class NotebookSource {
  Future<NotebookOverview> overview();
  Future<WordPage> words({String? before, bool savedOnly = false});
  Future<Practice> practice();
  Future<ConversationPage> conversations({String? before});
  Future<ConversationDetail> conversation(String id);
  void close();
}

/// The backend's notebook routes (`/v1/notebook…`), read-only, signed with
/// the learner's Supabase access token as [LearnerApi] does.
class NotebookApi implements NotebookSource {
  NotebookApi({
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

  @override
  Future<NotebookOverview> overview() async =>
      NotebookOverview.fromJson(await _get('/v1/notebook'));

  @override
  Future<WordPage> words({String? before, bool savedOnly = false}) async =>
      WordPage.fromJson(
        await _get('/v1/notebook/words', {
          if (savedOnly) 'saved': 'true',
          'before': ?before,
        }),
      );

  @override
  Future<Practice> practice() async =>
      Practice.fromJson(await _get('/v1/notebook/practice'));

  @override
  Future<ConversationPage> conversations({String? before}) async =>
      ConversationPage.fromJson(
        await _get('/v1/notebook/conversations', {'before': ?before}),
      );

  @override
  Future<ConversationDetail> conversation(String id) async =>
      ConversationDetail.fromJson(
        await _get('/v1/notebook/conversations/${Uri.encodeComponent(id)}'),
      );

  Future<Json> _get(String path, [Map<String, String>? query]) async {
    final String? token;
    try {
      token = await _accessToken();
    } on AuthException catch (e) {
      // A refresh the auth server refused (400/401/403) is a sign-in that
      // no longer holds; anything else (no network) is being offline.
      final refused = const {'400', '401', '403'}.contains(e.statusCode);
      throw NotebookException(
        refused ? NotebookFailure.signIn : NotebookFailure.offline,
        e.message,
      );
    } catch (e) {
      throw NotebookException(NotebookFailure.offline, '$e');
    }
    if (token == null) {
      throw const NotebookException(NotebookFailure.signIn, 'Not signed in.');
    }
    final uri = Uri.parse(
      '$_base$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(timeout);
    } on TimeoutException {
      throw NotebookException(
        NotebookFailure.offline,
        'GET $path took over ${timeout.inSeconds} s.',
      );
    } on SocketException catch (e) {
      throw NotebookException(NotebookFailure.offline, '$e');
    } on http.ClientException catch (e) {
      throw NotebookException(NotebookFailure.offline, '$e');
    }
    final kind = switch (response.statusCode) {
      200 => null,
      401 || 403 => NotebookFailure.signIn,
      404 => NotebookFailure.notFound,
      _ => NotebookFailure.server,
    };
    if (kind != null) {
      throw NotebookException(kind, 'GET $path: ${response.statusCode}');
    }
    try {
      // UTF-8 whatever the headers say: German words have umlauts.
      return jsonDecode(utf8.decode(response.bodyBytes)) as Json;
    } on Object catch (e) {
      throw NotebookException(NotebookFailure.server, 'GET $path: $e');
    }
  }

  @override
  void close() => _client.close();
}
