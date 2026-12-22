import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

/// His live voice's player, without the sound.
class _Playback extends VoicePlayback {
  @override
  Future<void> init() async {}
  @override
  void add(Uint8List bytes) {}
  @override
  Future<void> flush() async {}
  @override
  Future<void> dispose() async {}
}

/// A call that can't start, or breaks (the audit of 2026-12-22, item 4),
/// against a real server on this machine: what the learner is told, and
/// how soon. Plain tests: a widget test's clock and HTTP client are not
/// the real ones.
void main() {
  late HttpServer server;
  late List<WebSocket> sockets;

  setUp(() async {
    HttpOverrides.global = null; // the real client, not the tests' stand-in
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    sockets = [];
    dotenv.loadFromString(
      envString: 'BACKEND_URL=ws://127.0.0.1:${server.port}',
    );
  });
  tearDown(() async {
    await server.close(force: true);
    dotenv.clean();
  });

  LiveTutorSession session() => LiveTutorSession(
    lipSync: TutorLipSync(),
    director: ExpressionDirector(),
    accessToken: () async => 'token',
    openMic: () async => const Stream<Uint8List>.empty(),
    playback: _Playback.new,
    client: ({required token, tutor, topic}) => GptLiveClient(
      token: token,
      answerWithin: const Duration(milliseconds: 400),
    ),
    tutorWithin: const Duration(milliseconds: 400),
  );

  /// The backend takes the call, then says [events].
  void answering(List<Map<String, Object?>> events, {bool hangUp = false}) =>
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        sockets.add(socket);
        for (final e in events) {
          socket.add(jsonEncode(e));
        }
        if (hangUp) return unawaited(socket.close());
        socket.listen((_) {});
      });

  void refusing(int status) => server.listen(
    (request) => request.response
      ..statusCode = status
      ..close(),
  );

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  for (final (status, problem) in const [
    (401, LiveProblem.signIn),
    (403, LiveProblem.signIn),
    (500, LiveProblem.unreachable),
    (502, LiveProblem.unreachable),
    (503, LiveProblem.unreachable),
  ]) {
    test('the backend answers $status: ${problem.name}', () async {
      refusing(status);
      final s = session();
      await s.start();
      expect(s.status, LiveStatus.error);
      expect(s.problem, problem);
      s.dispose();
    });
  }

  test('a backend that never answers is given up on', () async {
    final asked = <HttpRequest>[];
    server.listen(asked.add);
    final s = session();
    await s.start().timeout(const Duration(seconds: 3));
    expect(asked, hasLength(1));
    expect(s.status, LiveStatus.error);
    expect(s.problem, LiveProblem.unreachable);
    s.dispose();
  });

  test('a tutor who never comes on the line is given up on', () async {
    answering(const []);
    final s = session();
    await s.start();
    expect(s.status, LiveStatus.connecting);
    await wait(700);
    expect(s.status, LiveStatus.error);
    expect(s.problem, LiveProblem.unreachable);
    await wait(500);
    expect(sockets.single.readyState, isNot(WebSocket.open));
    s.dispose();
  });

  test('a call the learner ends while it starts fails no more', () async {
    answering(const []);
    final s = session();
    await s.start();
    await s.stop();
    await wait(600);
    expect(s.status, LiveStatus.offline);
    expect(s.problem, isNull);
    s.dispose();
  });

  test(
    'a call ended while the backend still answers doesn\'t go on there',
    () async {
      server.listen((request) async {
        await wait(200);
        final socket = await WebSocketTransformer.upgrade(request);
        sockets.add(socket..listen((_) {}));
      });
      final s = session();
      final starting = s.start();
      await wait(50);
      await s.stop();
      await starting;
      await wait(400);
      expect(sockets.single.readyState, isNot(WebSocket.open));
      expect(s.status, LiveStatus.offline);
      expect(s.problem, isNull);
      s.dispose();
    },
  );

  test('a call that breaks before it began: the tutor can\'t be reached, '
      'and none of the server\'s words', () async {
    answering(const [
      {
        'type': 'error',
        'error': {'code': 'upstream', 'message': 'server rejected wss://…'},
      },
    ], hangUp: true);
    final s = session();
    await s.start();
    await wait(200);
    expect(s.status, LiveStatus.error);
    expect(s.problem, LiveProblem.unreachable);
    s.dispose();
  });

  test('an error that doesn\'t end the call is only for the log', () async {
    answering(const [
      {
        'type': 'session.started',
        'session': {'id': 's1'},
      },
      {
        'type': 'error',
        'error': {'code': 'invalid_value', 'message': 'Expected a string.'},
      },
    ]);
    final s = session();
    await s.start();
    await wait(200);
    expect(s.status, LiveStatus.live);
    expect(s.problem, isNull);
    expect(s.endedBy, isNull);
    await s.stop();
    s.dispose();
  });

  test(
    'a running call whose line breaks ends as one, not as an error',
    () async {
      answering(const [
        {
          'type': 'session.started',
          'session': {'id': 's1'},
        },
      ], hangUp: true);
      final s = session();
      await s.start();
      await wait(300);
      expect(s.status, LiveStatus.offline);
      expect(s.problem, isNull);
      expect(s.endedBy, 'dropped');
      s.dispose();
    },
  );
}
