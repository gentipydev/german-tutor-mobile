import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../course/allowance.dart';

/// Events from a GPT-Live session that the demo uses. Names and fields
/// follow OpenAI's Live WebSocket guide (`wss://…/v1/live/sessions`).
sealed class LiveEvent {
  const LiveEvent();
}

/// `session.started`: the session is ready for audio.
class LiveStarted extends LiveEvent {
  const LiveStarted(this.sessionId);
  final String? sessionId;
}

/// `session.output_audio.delta`: raw mono PCM16 LE at the session rate.
class LiveAudio extends LiveEvent {
  const LiveAudio(this.pcm);
  final Uint8List pcm;
}

/// `session.output_transcript.delta`: what the tutor is saying.
class LiveTutorText extends LiveEvent {
  const LiveTutorText(this.delta, {this.startMs, this.endMs});
  final String delta;
  final int? startMs, endMs;
}

/// `session.input_transcript.delta`: what the learner said.
class LiveStudentText extends LiveEvent {
  const LiveStudentText(this.delta, {this.startMs, this.endMs});
  final String delta;
  final int? startMs, endMs;
}

/// `session.delegation.created`: the model asked for backend work (the
/// backend handles it).
class LiveDelegation extends LiveEvent {
  const LiveDelegation(this.id);
  final String? id;
}

/// `session.usage.updated`: cumulative billed seconds.
class LiveUsage extends LiveEvent {
  const LiveUsage(this.seconds);
  final num? seconds;
}

/// `error`.
class LiveError extends LiveEvent {
  const LiveError(this.code, this.message);
  final String? code;
  final String message;
}

/// `call.limits` (the backend's own, the course): what a call with limits
/// (or a unit's Sprechzeit) may take, said before anything else: the
/// session's id (for the recap), its mode and topic, how long it may run
/// ([limitSeconds], null: no limit) and which limit that is ([endsBy]:
/// "limit", the call's own, or "allowance", what was left of the day).
class LiveLimits extends LiveEvent {
  const LiveLimits({
    this.sessionId,
    this.mode = 'free',
    this.topic,
    this.limitSeconds,
    this.endsBy,
    this.allowance,
  });

  final String? sessionId, topic, endsBy;
  final String mode;
  final int? limitSeconds;
  final LiveAllowance? allowance;
}

/// `call.end` (the backend's own): it ends the call, and why ("limit",
/// "idle", "allowance"). A calm ending, never an error.
class LiveCallEnd extends LiveEvent {
  const LiveCallEnd(this.reason);
  final String reason;
}

/// `call.refused` (the backend's own): the day's live minutes are used up;
/// the call didn't start, and nothing was billed.
class LiveRefused extends LiveEvent {
  const LiveRefused(this.reason, this.allowance);
  final String reason;
  final LiveAllowance? allowance;
}

/// `session.closed`, or the socket went away.
class LiveClosed extends LiveEvent {
  const LiveClosed(this.reason);
  final String reason;
}

/// Thin WebSocket client for the backend's `/v1/live` relay. The backend
/// starts the GPT-Live session (model, voice, prompt); this sends mic audio
/// and receives the same GPT-Live events, forwarded unchanged.
class GptLiveClient {
  GptLiveClient({
    Uri? uri,
    required this.token,
    String? tutor,
    String? topic,
    this.answerWithin = const Duration(seconds: 75),
  }) : uri = withTopic(
         withTutor(uri ?? Uri.parse('${Env.backendUrl}/v1/live'), tutor),
         topic,
       );

  /// Where it connects; the session may add the call's mode ([withMode])
  /// before it does.
  Uri uri;

  /// [uri] asking for a unit's Sprechzeit (`?mode=mission`, with its
  /// topic): the backend gives the call the mission's instructions. Null
  /// asks for a free conversation, as before.
  static Uri withMode(Uri uri, String? mode) => mode == null
      ? uri
      : uri.replace(queryParameters: {...uri.queryParameters, 'mode': mode});

  /// [uri] asking for [tutor] by id (`?tutor=emma`): the backend then
  /// speaks with their voice and persona. Null asks for nobody.
  static Uri withTutor(Uri uri, String? tutor) => tutor == null
      ? uri
      : uri.replace(queryParameters: {...uri.queryParameters, 'tutor': tutor});

  /// [uri] naming the topic the learner comes from in Themen
  /// (`?topic=homeoffice`, "Diskutier es live"): the backend adds one line
  /// about it to the tutor's instructions. Null names none.
  static Uri withTopic(Uri uri, String? topic) => topic == null
      ? uri
      : uri.replace(queryParameters: {...uri.queryParameters, 'topic': topic});

  /// The learner's Supabase access token; the backend verifies it.
  final String token;

  WebSocket? _socket;
  final _events = StreamController<LiveEvent>.broadcast();
  int _eventId = 0;

  Stream<LiveEvent> get events => _events.stream;
  bool get isOpen => _socket?.readyState == WebSocket.open;

  /// How long reaching the backend may take before it counts as unreachable
  /// (an address nothing answers on can otherwise hang for over a minute).
  static const connectTimeout = Duration(seconds: 10);

  /// How long it may then take to answer. Render's free plan puts a server
  /// nobody uses to sleep, and waking it takes most of a minute.
  final Duration answerWithin;

  /// The conversation is over: a connection that still comes is hung up.
  bool _over = false;

  /// Whether [error], from [connect], means the backend didn't take the
  /// learner's sign-in. Any other answer (a server that is starting, down or
  /// too busy) is not about them.
  static bool refusedSignIn(Object error) =>
      error is WebSocketException &&
      (error.httpStatusCode == HttpStatus.unauthorized ||
          error.httpStatusCode == HttpStatus.forbidden);

  Future<void> connect() async {
    final http = HttpClient()..connectionTimeout = connectTimeout;
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Authorization': 'Bearer $token'},
        customClient: http,
      ).timeout(answerWithin);
    } catch (_) {
      http.close(force: true); // an answer that comes later opens nothing
      rethrow;
    }
    if (_over) {
      // Hung up while the backend was still answering: no call goes on there.
      await socket.close();
      throw const SocketException('hung up while connecting');
    }
    socket.pingInterval = const Duration(seconds: 20);
    _socket = socket;
    socket.listen(
      _onMessage,
      onError: (Object e) => _tell(LiveError('socket', '$e')),
      onDone: () => _tell(
        LiveClosed(
          socket.closeReason?.isNotEmpty == true
              ? socket.closeReason!
              : 'connection closed (${socket.closeCode ?? '-'})',
        ),
      ),
      cancelOnError: false,
    );
  }

  /// Streams mic PCM16 (even byte length) continuously, paced in real time.
  void appendAudio(Uint8List pcm) {
    if (!isOpen || pcm.isEmpty) return;
    _send({
      'type': 'session.input_audio.append',
      'audio': base64Encode(pcm),
    }, withId: false);
  }

  void setMuted(bool muted) => _send({
    'type': muted ? 'session.input_audio.mute' : 'session.input_audio.unmute',
  });

  /// Steers the conversation mid-session; it can also interrupt his speech.
  void appendInstructions(String content, {String? delegationId}) => _send({
    'type': 'session.instructions.append',
    'delegation_id': delegationId,
    'content': content,
  });

  Future<void> close() async {
    final socket = _socket;
    if (socket == null) return;
    if (isOpen) _send({'type': 'session.close'});
    // Let `session.closed` arrive, then make sure the socket goes.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await socket.close();
    _socket = null;
  }

  Future<void> dispose() async {
    _over = true;
    await close();
    await _events.close();
  }

  void _send(Map<String, Object?> event, {bool withId = true}) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return;
    if (withId) event = {'event_id': 'evt_${++_eventId}', ...event};
    socket.add(jsonEncode(event));
  }

  /// Passes [event] on, unless the conversation is over: the socket's own end
  /// comes after that.
  void _tell(LiveEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Tests: one message as if the backend had sent it.
  @visibleForTesting
  void debugReceive(String raw) => _onMessage(raw);

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    final Map<String, dynamic> e;
    try {
      e = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = e['type'] as String? ?? '';
    switch (type) {
      case 'session.started':
        final session = e['session'];
        _tell(LiveStarted(session is Map ? session['id'] as String? : null));
      case 'session.output_audio.delta':
        final delta = e['delta'];
        if (delta is String && delta.isNotEmpty) {
          _tell(LiveAudio(base64Decode(delta)));
        }
      case 'session.output_transcript.delta':
        _tell(
          LiveTutorText(
            e['delta'] as String? ?? '',
            startMs: (e['start_ms'] as num?)?.toInt(),
            endMs: (e['end_ms'] as num?)?.toInt(),
          ),
        );
      case 'session.input_transcript.delta':
        _tell(
          LiveStudentText(
            e['delta'] as String? ?? '',
            startMs: (e['start_ms'] as num?)?.toInt(),
            endMs: (e['end_ms'] as num?)?.toInt(),
          ),
        );
      case 'session.delegation.created':
        final d = e['delegation'];
        final id = d is Map ? d['id'] as String? : null;
        // The backend answers delegations; this is informational.
        _tell(LiveDelegation(id));
      case 'session.usage.updated':
        final usage = e['usage'];
        _tell(LiveUsage(usage is Map ? usage['seconds'] as num? : null));
      case 'error':
        final err = e['error'];
        _tell(
          LiveError(
            err is Map ? err['code'] as String? : null,
            err is Map ? '${err['message'] ?? err}' : '$err',
          ),
        );
      case 'session.closed':
        _tell(LiveClosed('${e['reason'] ?? 'closed'}'));
      case 'call.limits':
        _tell(
          LiveLimits(
            sessionId: e['session_id'] as String?,
            mode: e['mode'] as String? ?? 'free',
            topic: e['topic'] as String?,
            limitSeconds: (e['limit_seconds'] as num?)?.toInt(),
            endsBy: e['ends_by'] as String?,
            allowance: LiveAllowance.fromJson(e['allowance']),
          ),
        );
      case 'call.end':
        _tell(LiveCallEnd('${e['reason'] ?? 'limit'}'));
      case 'call.refused':
        _tell(
          LiveRefused(
            '${e['reason'] ?? 'allowance'}',
            LiveAllowance.fromJson(e['allowance']),
          ),
        );
      default:
        if (kDebugMode) debugPrint('GPT-Live: $type');
    }
  }
}
