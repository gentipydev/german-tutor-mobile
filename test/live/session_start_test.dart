import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

/// The backend's live relay, as a test plays it.
class _Client extends GptLiveClient {
  _Client(this.log) : super(token: 'token');

  final List<String> log;
  final _events = StreamController<LiveEvent>.broadcast();
  final sent = <Uint8List>[];

  @override
  Stream<LiveEvent> get events => _events.stream;

  @override
  bool get isOpen => true;

  @override
  Future<void> connect() async => log.add('connect');

  @override
  void appendAudio(Uint8List pcm) => sent.add(pcm);

  @override
  void setMuted(bool muted) {}

  @override
  void appendInstructions(String content, {String? delegationId}) {}

  @override
  Future<void> dispose() async {
    log.add('client gone');
    await _events.close();
  }

  void emit(LiveEvent event) => _events.add(event);
}

/// His live voice's player, without the sound.
class _Playback extends VoicePlayback {
  _Playback(this.log);

  final List<String> log;
  final queued = <Uint8List>[];
  bool ready = false;

  @override
  Future<void> init() async {
    ready = true;
    log.add('player');
  }

  @override
  void add(Uint8List bytes) => queued.add(bytes);

  @override
  Future<void> flush() async {}

  @override
  Future<void> dispose() async => log.add('player gone');
}

void main() {
  setUp(() => dotenv.loadFromString(envString: 'BACKEND_URL=ws://x'));
  tearDown(dotenv.clean);

  late List<String> log;
  late _Client client;
  late _Playback playback;

  LiveTutorSession session() {
    log = [];
    client = _Client(log);
    playback = _Playback(log);
    return LiveTutorSession(
      lipSync: TutorLipSync(),
      director: ExpressionDirector(),
      accessToken: () async => 'token',
      openMic: () async {
        log.add('mic');
        return const Stream<Uint8List>.empty();
      },
      client: ({required token, tutor, topic}) => client,
      playback: () => playback,
    );
  }

  // Plain tests in real time: the session's own timers (its face loop, the
  // learner's silence) don't run under a widget test's clock.
  Future<void> wait([int ms = 0]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  // (Until 2026-12-17 a start could hold the call's sound back for a
  // recorded line, the warm-up's "Bereit? Dann los!"; that went with the
  // warm-up, and its tests with it. The stand-ins stay, for this.)
  test('a start: the player, the connection, then the mic', () async {
    final s = session();
    await s.start();
    expect(log, ['player', 'connect', 'mic']);
    client.emit(const LiveStarted('s1'));
    await wait();
    expect(s.status, LiveStatus.live);
    await s.stop();
    s.dispose();
  });

  test('stopped as it starts: offline, and what was opened is gone', () async {
    final s = session();
    await s.start();
    await s.stop();
    expect(s.status, LiveStatus.offline);
    expect(log, containsAllInOrder(['client gone']));
    expect(log, contains('player gone'));
    s.dispose();
  });
}
