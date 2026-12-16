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

  test(
    'without a line, as before: the player, the connection, the mic',
    () async {
      final s = session();
      await s.start();
      expect(log, ['player', 'connect', 'mic']);
      client.emit(const LiveStarted('s1'));
      await wait();
      expect(s.status, LiveStatus.live);
      await s.stop();
      s.dispose();
    },
  );

  test('with a line: it connects at once, and the call\'s sound waits until '
      'the line is done', () async {
    final s = session();
    final line = Completer<void>();
    s.audioAfter = line.future;
    final starting = s.start();
    await wait();
    expect(log, ['connect']);
    expect(s.status, LiveStatus.connecting);

    // He starts at once: his voice waits, queued, and the page still says
    // it's connecting; GPT-Live hears the learner's silence meanwhile.
    client
      ..emit(const LiveStarted('s1'))
      ..emit(LiveAudio(Uint8List(4800)));
    await wait(350);
    expect(s.status, LiveStatus.connecting);
    expect(playback.ready, isFalse);
    expect(playback.queued, hasLength(1));
    expect(log, isNot(contains('mic')));
    expect(client.sent.length, inInclusiveRange(3, 4));
    for (final chunk in client.sent) {
      expect(chunk, everyElement(0));
    }

    // The line is done: his voice, then the mic, and the call is live.
    line.complete();
    await starting;
    expect(log, ['connect', 'player', 'mic']);
    expect(s.status, LiveStatus.live);
    final silences = client.sent.length;
    await wait(300);
    expect(client.sent.length, silences, reason: 'no more silence once held');

    // The next conversation waits for nothing.
    expect(s.audioAfter, isNull);
    await s.stop();
    s.dispose();
  });

  test('a line that never ends holds it at most holdAtMost', () async {
    final s = session();
    s.audioAfter = Completer<void>().future;
    final starting = s.start();
    await wait();
    client.emit(const LiveStarted('s1'));
    await wait(LiveTutorSession.holdAtMost.inMilliseconds - 300);
    expect(log, ['connect']);
    expect(s.status, LiveStatus.connecting);
    await starting;
    expect(log, ['connect', 'player', 'mic']);
    expect(s.status, LiveStatus.live);
    await s.stop();
    s.dispose();
  });

  test('stopped while the line plays: no player, no mic', () async {
    final s = session();
    final line = Completer<void>();
    s.audioAfter = line.future;
    final starting = s.start();
    await wait();
    await s.stop();
    line.complete();
    await starting;
    expect(log, isNot(contains('player')));
    expect(log, isNot(contains('mic')));
    expect(s.status, LiveStatus.offline);
    s.dispose();
  });

  test(
    'the server ending it while the line plays: offline, nothing opened',
    () async {
      final s = session();
      final line = Completer<void>();
      s.audioAfter = line.future;
      final starting = s.start();
      await wait();
      client.emit(const LiveClosed('gone'));
      await wait();
      line.complete();
      await starting;
      expect(log, isNot(contains('mic')));
      expect(s.status, LiveStatus.offline);
      s.dispose();
    },
  );
}
