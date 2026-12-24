import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../auth/auth_service.dart';
import '../backend/backend_wake.dart';
import '../config/env.dart';
import '../pieces/pieces.dart';

/// Why a call to the backend didn't work: no connection (or no answer in
/// time), the sign-in isn't accepted, the backend failed or refused, or
/// there is no such thing.
enum ApiFailure { offline, signIn, server, notFound }

/// A call to the backend that didn't work. The one error type of every
/// backend call (the profile, the notebook, the topics).
class ApiException implements Exception {
  const ApiException(this.kind, [this.message = '', this.statusCode]);

  final ApiFailure kind;
  final String message;

  /// The backend's status, if it answered.
  final int? statusCode;

  /// Worth sending again later: no answer, a backend that failed or is busy,
  /// or a write still under way with the same key (409).
  bool get retryable => switch (statusCode) {
    null => kind == ApiFailure.offline,
    408 || 409 || 425 || 429 => true,
    final code => code >= 500,
  };

  /// The backend said no (a 4xx other than the sign-in's): sending the same
  /// again would get the same answer.
  bool get refused => switch (statusCode) {
    final code? =>
      code >= 400 && code < 500 && !retryable && kind != ApiFailure.signIn,
    null => false,
  };

  @override
  String toString() => 'ApiException(${kind.name}): $message';
}

/// A backend answer: its JSON (null for a 304), its ETag, and the server's
/// clock when it answered.
class ApiResponse {
  const ApiResponse({required this.status, this.json, this.etag, this.date});

  final int status;
  final Map<String, dynamic>? json;
  final String? etag;
  final DateTime? date;

  /// 304: what was asked with its ETag hasn't changed.
  bool get notModified => status == 304;
}

/// Something the backend tells while it is still answering
/// ([ApiClient.stream]): what it is, and its JSON.
class ServerEvent {
  const ServerEvent(this.name, this.data);

  final String name;
  final Map<String, dynamic> data;

  /// The events in an answer's lines (server-sent events: "event: …",
  /// "data: …", an empty line). One whose JSON can't be read is left out.
  static StreamTransformer<String, ServerEvent> read() {
    var name = '';
    final data = StringBuffer();
    return StreamTransformer.fromHandlers(
      handleData: (line, sink) {
        if (line.startsWith('event:')) {
          name = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          data.write(line.substring(5));
        } else if (line.isEmpty) {
          try {
            if (jsonDecode('$data') case final Map<String, dynamic> json) {
              sink.add(ServerEvent(name, json));
            }
          } on FormatException {
            // (Not ours to break an answer for.)
          }
          name = '';
          data.clear();
        }
      },
    );
  }
}

/// Every HTTP call the app makes to the backend goes through one client:
/// one connection pool, the backend's address from `.env`, the learner's
/// Supabase token (refreshed when it has expired, and once more if the
/// backend refuses it), timeouts, ETags, one error type ([ApiException]),
/// and the same answer to a backend that is asleep.
///
/// - **Reads** ([get]) take at most [readTimeout]. Within that time, a quick
///   failure (no connection yet, a 502/503/504/429) is tried again after a
///   short pause; a read that ran out of time is not.
/// - **Writes** ([send]) are never sent twice here: the outbox
///   (lib/data/outbox.dart) sends them again, with their idempotency key.
/// - **ETags**: a read given the ETag it has gets [ApiResponse.notModified]
///   when nothing changed.
/// - **A cold start**: Render's backend sleeps after 15 minutes alone and
///   takes ~32 s to wake. The app pings it at launch and on resume
///   ([BackendWake]); while that ping is still waiting for it, a call waits
///   for the ping (at most [coldWait]) instead of failing after its own
///   timeout. A page with something kept shows it meanwhile; one without
///   shows its loading state, then the answer.
class ApiClient {
  ApiClient({
    http.Client? client,
    this._baseUrl,
    Future<String?> Function()? accessToken,
    Future<String?> Function()? refreshToken,
    this.readTimeout = const Duration(seconds: 8),
    this.writeTimeout = const Duration(seconds: 15),
    this.coldWait = const Duration(seconds: 60),
    this.retryPauses = const [
      Duration(milliseconds: 300),
      Duration(milliseconds: 900),
    ],
    this.wake,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _accessToken = accessToken ?? AuthService.instance.accessToken,
       // A stand-in token (tests) is asked again; the real one refreshed.
       _refreshToken =
           refreshToken ?? accessToken ?? AuthService.instance.refreshedToken,
       _clock = clock ?? DateTime.now;

  final http.Client _client;
  final String? _baseUrl;
  final Future<String?> Function() _accessToken;
  final Future<String?> Function() _refreshToken;
  final DateTime Function() _clock;

  /// How long a read may take, all its tries together.
  final Duration readTimeout;

  /// How long a write may take.
  final Duration writeTimeout;

  /// How long a call waits for a backend that is waking up.
  final Duration coldWait;

  /// The pauses before a read's second and third try.
  final List<Duration> retryPauses;

  /// The launch and resume ping, whose wait a call shares.
  final BackendWake? wake;

  final _answers = StreamController<void>.broadcast();

  /// The server's clock minus this device's, from the last answer's `Date`.
  Duration serverOffset = Duration.zero;

  /// Fires each time the backend answers (the outbox tries again then).
  Stream<void> get answers => _answers.stream;

  /// Now, by the server's clock as far as the last answer told.
  DateTime serverNow() => _clock().add(serverOffset);

  String get _base => (_baseUrl ?? Env.backendHttpUrl.toString()).replaceFirst(
    RegExp(r'/+$'),
    '',
  );

  Uri uri(String path, [Map<String, String>? query]) => Uri.parse('$_base$path')
      .replace(queryParameters: query == null || query.isEmpty ? null : query);

  /// GET [path]: its JSON, or [ApiResponse.notModified] if [etag] still
  /// holds.
  ///
  /// [guard], if given, is asked once the token is in hand: false (the
  /// session belongs to someone else now) and nothing is sent.
  Future<ApiResponse> get(
    String path, {
    Map<String, String>? query,
    String? etag,
    Duration? timeout,
    bool Function()? guard,
  }) async {
    // Its own time starts once a waking backend is up.
    await _waitForWake();
    final deadline = _clock().add(timeout ?? readTimeout);
    final pauses = [...retryPauses];
    while (true) {
      final left = deadline.difference(_clock());
      try {
        return await _call(
          'GET',
          path,
          query: query,
          headers: {'If-None-Match': ?etag},
          timeout: left.isNegative ? Duration.zero : left,
          guard: guard,
        );
      } on ApiException catch (e) {
        final quick = e.statusCode == null
            ? e.message.startsWith(_connectionPrefix)
            : const {429, 502, 503, 504}.contains(e.statusCode);
        if (!quick || pauses.isEmpty) rethrow;
        final pause = pauses.removeAt(0);
        if (_clock().add(pause).isAfter(deadline)) rethrow;
        await Future<void>.delayed(pause);
      }
    }
  }

  /// [method] [path] with [body], once. With [idempotencyKey] the backend
  /// does it only once however often it's sent; [editedAt] is when the
  /// learner made the change (the latest edit wins); [guard] as for [get].
  Future<ApiResponse> send(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    DateTime? editedAt,
    Duration? timeout,
    bool Function()? guard,
  }) async {
    await _waitForWake();
    return _call(
      method,
      path,
      body: body,
      headers: {
        'Idempotency-Key': ?idempotencyKey,
        'Edited-At': ?editedAt?.toUtc().toIso8601String(),
      },
      timeout: timeout ?? writeTimeout,
      guard: guard,
    );
  }

  /// POST [path] with [body], once, whose answer comes while it is being
  /// written: the events the backend sends, each as it arrives. A refusal, or
  /// no answer in [writeTimeout], is thrown before the first of them; a line
  /// that breaks off, or stays silent for [quiet], is the stream's error (an
  /// [ApiException] too), and so is the end of it for whoever still waits for
  /// something. Cancelling hangs up. [idempotencyKey], [guard]: as for [send].
  Future<Stream<ServerEvent>> stream(
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration quiet = const Duration(seconds: 60),
    bool Function()? guard,
  }) async {
    await _waitForWake();
    Future<http.StreamedResponse> once({bool refresh = false}) async {
      final token = _checked(await _token(refresh: refresh), guard);
      final request = http.Request('POST', uri(path))
        ..headers.addAll({
          'Authorization': 'Bearer $token',
          'Accept': 'text/event-stream',
          'Content-Type': 'application/json',
          'Idempotency-Key': ?idempotencyKey,
        })
        ..body = jsonEncode(body);
      return _client.send(request).timeout(writeTimeout);
    }

    try {
      var response = await once();
      if (response.statusCode == 401) {
        unawaited(response.stream.drain<void>().catchError((_) {}));
        response = await once(refresh: true);
      }
      if (response.statusCode != 200) {
        final whole = await http.Response.fromStream(response)
            .timeout(writeTimeout);
        _answer('POST', path, whole);
        throw ApiException(ApiFailure.server, 'POST $path: no events');
      }
      if (!_answers.isClosed) _answers.add(null);
      return response.stream
          .timeout(
            quiet,
            onTimeout: (sink) => sink
              ..addError(TimeoutException('POST $path fell silent', quiet))
              ..close(),
          )
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .transform(ServerEvent.read())
          .handleError(
            (Object e) => throw ApiException(ApiFailure.offline, '$e'),
          );
    } on TimeoutException {
      throw ApiException(ApiFailure.offline, 'POST $path: no answer in time.');
    } on SocketException catch (e) {
      throw ApiException(ApiFailure.offline, '$_connectionPrefix$e');
    } on http.ClientException catch (e) {
      throw ApiException(ApiFailure.offline, '$_connectionPrefix$e');
    }
  }

  static const _connectionPrefix = 'no connection: ';

  Future<void> _waitForWake() async {
    final waking = wake?.waking;
    if (waking == null) return;
    try {
      await waking.timeout(coldWait);
    } catch (_) {
      // Waking failed or took too long: the call says so itself.
    }
  }

  Future<ApiResponse> _call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    Map<String, String> headers = const {},
    required Duration timeout,
    bool Function()? guard,
  }) async {
    var response = await _once(
      method,
      path,
      query,
      body,
      headers,
      timeout,
      _checked(await _token(), guard),
    );
    if (response.statusCode == 401) {
      // The token may have expired on its way: once more with a fresh one.
      response = await _once(
        method,
        path,
        query,
        body,
        headers,
        timeout,
        _checked(await _token(refresh: true), guard),
      );
    }
    return _answer(method, path, response);
  }

  static String _checked(String token, bool Function()? guard) {
    if (guard != null && !guard()) {
      throw const ApiException(ApiFailure.signIn, 'The session changed.');
    }
    return token;
  }

  Future<String> _token({bool refresh = false}) async {
    final String? token;
    try {
      token = await (refresh ? _refreshToken() : _accessToken());
    } on AuthException catch (e) {
      // A refresh the auth server refused (400/401/403) is a sign-in that
      // no longer holds; anything else (no network) is being offline.
      final refused = const {'400', '401', '403'}.contains(e.statusCode);
      throw ApiException(
        refused ? ApiFailure.signIn : ApiFailure.offline,
        e.message,
      );
    } catch (e) {
      throw ApiException(ApiFailure.offline, '$_connectionPrefix$e');
    }
    if (token == null) {
      throw const ApiException(ApiFailure.signIn, 'Not signed in.');
    }
    return token;
  }

  Future<http.Response> _once(
    String method,
    String path,
    Map<String, String>? query,
    Object? body,
    Map<String, String> headers,
    Duration timeout,
    String token,
  ) async {
    final request = http.Request(method, uri(path, query))
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        // What this app can draw (the piece catalog): the backend sends
        // only pieces of these type versions.
        Pieces.headerName: Pieces.header,
        if (body != null) 'Content-Type': 'application/json',
        ...headers,
      });
    if (body != null) request.body = jsonEncode(body);
    try {
      return await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw ApiException(
        ApiFailure.offline,
        '$method $path took over ${timeout.inMilliseconds} ms.',
      );
    } on SocketException catch (e) {
      throw ApiException(ApiFailure.offline, '$_connectionPrefix$e');
    } on http.ClientException catch (e) {
      throw ApiException(ApiFailure.offline, '$_connectionPrefix$e');
    }
  }

  ApiResponse _answer(String method, String path, http.Response response) {
    final date = _date(response.headers['date']);
    if (date != null) serverOffset = date.difference(_clock());
    if (!_answers.isClosed) _answers.add(null);
    final code = response.statusCode;
    if (code == 304) {
      return ApiResponse(
        status: 304,
        etag: response.headers['etag'],
        date: date,
      );
    }
    final kind = switch (code) {
      >= 200 && < 300 => null,
      401 || 403 => ApiFailure.signIn,
      404 => ApiFailure.notFound,
      _ => ApiFailure.server,
    };
    if (kind != null) {
      throw ApiException(kind, '$method $path: $code ${response.body}', code);
    }
    final Object? decoded;
    try {
      // UTF-8 whatever the headers say: names and German words have umlauts.
      decoded = response.bodyBytes.isEmpty
          ? const <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes));
    } on Object catch (e) {
      throw ApiException(ApiFailure.server, '$method $path: $e', code);
    }
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        ApiFailure.server,
        '$method $path: not an object',
        code,
      );
    }
    return ApiResponse(
      status: code,
      json: decoded,
      etag: response.headers['etag'],
      date: date,
    );
  }

  static DateTime? _date(String? value) {
    if (value == null) return null;
    try {
      return HttpDate.parse(value);
    } catch (_) {
      return null;
    }
  }

  /// Closes the connection pool (the app does it at the end; a test after
  /// it).
  @mustCallSuper
  void close() {
    unawaited(_answers.close());
    _client.close();
  }
}
