import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/env.dart';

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

/// `session.closed`, or the socket went away.
class LiveClosed extends LiveEvent {
  const LiveClosed(this.reason);
  final String reason;
}

/// Thin WebSocket client for the backend's `/v1/live` relay. The backend
/// starts the GPT-Live session (model, voice, prompt); this sends mic audio
/// and receives the same GPT-Live events, forwarded unchanged.
class GptLiveClient {
  GptLiveClient({Uri? uri, required this.token, String? tutor, String? topic})
    : uri = withTopic(
        withTutor(uri ?? Uri.parse('${Env.backendUrl}/v1/live'), tutor),
        topic,
      );

  final Uri uri;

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

  /// How long connecting may take before the backend counts as unreachable
  /// (an address nothing answers on can otherwise hang for over a minute).
  static const connectTimeout = Duration(seconds: 10);

  Future<void> connect() async {
    final socket = await WebSocket.connect(
      uri.toString(),
      headers: {'Authorization': 'Bearer $token'},
      customClient: HttpClient()..connectionTimeout = connectTimeout,
    );
    socket.pingInterval = const Duration(seconds: 20);
    _socket = socket;
    socket.listen(
      _onMessage,
      onError: (Object e) => _events.add(LiveError('socket', '$e')),
      onDone: () => _events.add(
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
    await close();
    await _events.close();
  }

  void _send(Map<String, Object?> event, {bool withId = true}) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return;
    if (withId) event = {'event_id': 'evt_${++_eventId}', ...event};
    socket.add(jsonEncode(event));
  }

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
        _events.add(
          LiveStarted(session is Map ? session['id'] as String? : null),
        );
      case 'session.output_audio.delta':
        final delta = e['delta'];
        if (delta is String && delta.isNotEmpty) {
          _events.add(LiveAudio(base64Decode(delta)));
        }
      case 'session.output_transcript.delta':
        _events.add(
          LiveTutorText(
            e['delta'] as String? ?? '',
            startMs: (e['start_ms'] as num?)?.toInt(),
            endMs: (e['end_ms'] as num?)?.toInt(),
          ),
        );
      case 'session.input_transcript.delta':
        _events.add(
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
        _events.add(LiveDelegation(id));
      case 'session.usage.updated':
        final usage = e['usage'];
        _events.add(LiveUsage(usage is Map ? usage['seconds'] as num? : null));
      case 'error':
        final err = e['error'];
        _events.add(
          LiveError(
            err is Map ? err['code'] as String? : null,
            err is Map ? '${err['message'] ?? err}' : '$err',
          ),
        );
      case 'session.closed':
        _events.add(LiveClosed('${e['reason'] ?? 'closed'}'));
      default:
        if (kDebugMode) debugPrint('GPT-Live: $type');
    }
  }
}
