import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../course/allowance.dart';
import 'call_request.dart';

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

/// `call.refused` (the backend's own): the learner's live minutes are used up, or
/// it doesn't have what the call was to be about ([play]). The call didn't start,
/// and nothing was billed.
class LiveRefused extends LiveEvent {
  const LiveRefused(this.reason, this.allowance);
  final String reason;

  /// The [reason] of the second kind, only said to an app that knows it
  /// (`?can=no_play`).
  static const play = 'play';
  final LiveAllowance? allowance;
}

/// `tutor.call` (the backend's own): the learner and the tutor agreed on
/// their next call ([at]; null: cancelled). It comes again with the question
/// the tutor will open with, once that is written.
class LiveTutorCall extends LiveEvent {
  const LiveTutorCall(this.at, {this.question, this.questionEn});
  final DateTime? at;
  final String? question, questionEn;
}

/// `tutor.word` (the backend's own): a word the tutor taught, or the learner
/// asked about or saved, in this call. Its [article] is a noun's; its [gloss]
/// is in the language the learner has things explained in.
class LiveWord extends LiveEvent {
  const LiveWord(this.lemma, {this.article, this.gloss});
  final String lemma;
  final String? article, gloss;

  /// The word as it is said: "das Brötchen".
  String get full => article == null ? lemma : '$article $lemma';
}

/// Any other event of the backend's own (`tutor.…`, `exam.…`, `call.…`): a
/// feature's, by its [type] and with what it says ([data], unchecked: whoever
/// takes it reads it with care). One may still come after hanging up.
class LiveOwn extends LiveEvent {
  const LiveOwn(this.type, this.data);
  final String type;
  final Map<String, dynamic> data;

  static bool names(String type) =>
      type.startsWith('tutor.') ||
      type.startsWith('exam.') ||
      type.startsWith('call.');
}

/// `session.closed`, or the socket went away.
class LiveClosed extends LiveEvent {
  const LiveClosed(this.reason);
  final String reason;
}

/// The connection broke, but the call goes on at the backend for a while:
/// [GptLiveClient.comeBack].
class LiveLost extends LiveEvent {
  const LiveLost(this.reason);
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

  /// [uri] saying that the app can set the tutor's next call
  /// ([LiveTutorCall]): without it the tutor never offers one. (How the first
  /// app with it said so; a newer backend reads it in [withRequest]'s `can`.)
  static Uri withCalls(Uri uri) =>
      uri.replace(queryParameters: {...uri.queryParameters, 'can_call': '1'});

  /// [uri] asking for [request], a conversation of the learner's choice; null:
  /// a free one. [can]: what this app can show in a call, one name for each
  /// thing (`?can=call,help`): the tutor promises nothing else. (A backend
  /// that doesn't know one of these leaves it out.)
  static Uri withRequest(
    Uri uri,
    CallRequest? request, {
    Set<String> can = const {},
  }) {
    final asked = {
      'topic': ?request?.topic,
      if (request?.topic != null && request!.mission) 'mode': 'mission',
      'play': ?request?.play,
      if (request?.play != null) ...{
        'item': ?request?.item,
        'round': ?request?.round?.toString(),
      },
      if (can.isNotEmpty) 'can': (can.toList()..sort()).join(','),
    };
    return asked.isEmpty
        ? uri
        : uri.replace(queryParameters: {...uri.queryParameters, ...asked});
  }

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

  /// The learner's Supabase access token; the backend verifies it. Coming
  /// back, they have a newer one.
  String token;

  WebSocket? _socket;

  /// The running call's id, if the backend waits for a phone that loses its
  /// connection (`call.line`), and how long it does; null: it doesn't, or
  /// the call is over there.
  String? _line;
  Duration waits = Duration.zero;
  bool get canComeBack => _line != null;

  /// How long the backend has said nothing: in a running call hardly more than
  /// a second. His silence comes as sound, too, and when there is none, the
  /// line says that it is alive (`call.alive`).
  Duration get quietFor => DateTime.now().difference(_heardAt);
  DateTime _heardAt = DateTime.now();

  /// The backend takes a phone that says nothing for gone, too (the learner
  /// left for another app). With the microphone muted, or while it is opened
  /// again, this says once a second that the phone is there.
  Timer? _alive;
  bool _said = false;

  /// This long without a word, a connection may be gone already.
  static const _maybeGone = Duration(seconds: 2);

  /// The connections asked for so far. One that has been let go of, or that a
  /// later one has overtaken, isn't taken when it comes after all.
  int _asked = 0;
  bool _dialing = false;

  /// While the phone comes back: completed by the first word it hears.
  Completer<void>? _hearsAgain;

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

  Future<void> connect() async => _listen(await _open(const {}, answerWithin));

  /// Whether [error], from [comeBack], means that there is no call to come
  /// back to (any more), or not for this learner. Any other is worth another
  /// try.
  static bool callIsOver(Object error) =>
      refusedSignIn(error) ||
      error is WebSocketException && error.httpStatusCode == HttpStatus.gone;

  /// Back to the call, which goes on at the backend, on a new connection.
  /// Done once he is heard again; fails if that takes longer than [within],
  /// or if the backend can't be reached.
  Future<void> comeBack(String token, {required Duration within}) async {
    letGo();
    this.token = token;
    final mine = _asked;
    final WebSocket socket;
    try {
      socket = await _open(_back, within);
    } catch (e) {
      if (callIsOver(e)) _line = null;
      rethrow;
    }
    if (mine != _asked) {
      socket.close().ignore();
      throw const SocketException('let go of meanwhile');
    }
    final heard = _hearsAgain = Completer<void>();
    _listen(socket);
    await heard.future.timeout(within);
  }

  /// What it asks for on the way back.
  Map<String, String> get _back => {
    'resume': _line!,
    'away': '${quietFor.inMilliseconds / 1000}',
  };

  /// Lets the connection go, whatever state it is in: nothing it still says
  /// counts, and nobody has hung up. The backend waits for the phone.
  void letGo() {
    _asked++;
    _socket?.close().ignore();
    _socket = null;
  }

  Future<WebSocket> _open(Map<String, String> query, Duration within) async {
    _dialing = true;
    final http = HttpClient()..connectionTimeout = connectTimeout;
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        uri
            .replace(
              queryParameters: {
                ...uri.queryParameters,
                'can_resume': '1',
                ...query,
              },
            )
            .toString(),
        headers: {'Authorization': 'Bearer $token'},
        customClient: http,
      ).timeout(within);
    } catch (_) {
      http.close(force: true); // an answer that comes later opens nothing
      rethrow;
    } finally {
      _dialing = false;
    }
    if (_over) {
      // Hung up while the backend was still answering: no call goes on there.
      socket.add(jsonEncode(const {'type': 'session.close'}));
      await socket.close();
      throw const SocketException('hung up while connecting');
    }
    return socket;
  }

  void _listen(WebSocket socket) {
    socket.pingInterval = const Duration(seconds: 20);
    _socket = socket;
    _alive?.cancel();
    _alive = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_said) _send({'type': 'call.alive'}, withId: false);
      _said = false;
    });
    bool current() => identical(_socket, socket);
    socket.listen(
      (raw) {
        if (current()) _onMessage(raw);
      },
      onError: (Object e) {
        if (current()) _tell(LiveError('socket', '$e'));
      },
      onDone: () {
        if (current()) _onDone(socket);
      },
      cancelOnError: false,
    );
  }

  void _onDone(WebSocket socket) {
    final reason = socket.closeReason?.isNotEmpty == true
        ? socket.closeReason!
        : 'connection closed (${socket.closeCode ?? '-'})';
    if (_hearsAgain case final heard? when !heard.isCompleted) {
      return heard.completeError(SocketException(reason));
    }
    // The backend closes a call that is over normally; anything else is the
    // connection's own end.
    if (socket.closeCode == WebSocketStatus.normalClosure) _line = null;
    _tell(canComeBack ? LiveLost(reason) : LiveClosed(reason));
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

  /// The learner interrupted him. What he is told then is the backend's:
  /// nothing the app sends steers the conversation.
  void interrupt() => _send({'type': 'call.interrupt'});

  /// One of the app's own events for the backend (`call.help`), with ids,
  /// numbers and yes or no in [data]. The backend passes none on to the tutor:
  /// it decides itself what he is told ([interrupt]).
  void sendOwn(String type, [Map<String, Object?> data = const {}]) {
    assert(LiveOwn.names(type), type);
    _send({...data, 'type': type});
  }

  Future<void> close() async {
    _alive?.cancel();
    final socket = _socket;
    if (socket == null) return;
    if (isOpen) _send({'type': 'session.close'});
    // Let `session.closed` arrive, then make sure the socket goes. (On a dead
    // connection, that would wait for what can't be sent any more.)
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await socket.close().timeout(
      const Duration(seconds: 1),
      onTimeout: () => null,
    );
    _socket = null;
  }

  /// Hangs up.
  Future<void> dispose() async {
    _over = true;
    // A backend that waits for the phone would go on doing so, with GPT-Live
    // billed meanwhile: it hears it over a new connection ([_open]), if there
    // is one to be had now.
    final gone = !isOpen || quietFor > _maybeGone;
    if (canComeBack && gone && !_dialing && quietFor < waits) {
      _open(_back, connectTimeout).then((_) {}, onError: (_) {}).ignore();
    }
    await close();
    await _events.close();
  }

  void _send(Map<String, Object?> event, {bool withId = true}) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return;
    if (withId) event = {'event_id': 'evt_${++_eventId}', ...event};
    _said = true;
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
    _heardAt = DateTime.now();
    if (_hearsAgain case final heard? when !heard.isCompleted) heard.complete();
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
      case 'tutor.word':
        if (e['lemma'] case final String lemma when lemma.isNotEmpty) {
          _tell(
            LiveWord(
              lemma,
              article: e['article'] as String?,
              gloss: e['gloss'] as String?,
            ),
          );
        }
      case 'call.line':
        _line = e['id'] as String?;
        waits = Duration(
          milliseconds: ((e['within'] as num? ?? 0) * 1000).round(),
        );
      case 'call.alive':
        break;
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
        _line = null;
        _tell(LiveCallEnd('${e['reason'] ?? 'limit'}'));
      case 'tutor.call':
        final at = e['at'];
        final time = at == null ? null : DateTime.tryParse('$at');
        if (at != null && time == null) return;
        _tell(
          LiveTutorCall(
            time,
            question: e['question_de'] as String?,
            questionEn: e['question_en'] as String?,
          ),
        );
      case 'call.refused':
        _line = null;
        _tell(
          LiveRefused(
            '${e['reason'] ?? 'allowance'}',
            LiveAllowance.fromJson(e['allowance']),
          ),
        );
      // (The backend's `tutor.correction` too: nothing here takes it.)
      case final own when LiveOwn.names(own):
        _tell(LiveOwn(own, e));
      default:
        if (kDebugMode) debugPrint('GPT-Live: $type');
    }
  }
}
