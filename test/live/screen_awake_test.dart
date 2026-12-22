import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

const _screen = MethodChannel('deutsch_mit_nico/screen');
const _recorder = MethodChannel('com.llfbandit.record/messages');

/// The backend's live relay, as a test plays it.
class _Client extends GptLiveClient {
  _Client({this.onConnect}) : super(token: 'token');

  final Future<void> Function()? onConnect;
  final _events = StreamController<LiveEvent>.broadcast();

  @override
  Stream<LiveEvent> get events => _events.stream;

  @override
  bool get isOpen => true;

  @override
  Future<void> connect() async => onConnect?.call();

  @override
  void appendAudio(Uint8List pcm) {}

  @override
  void setMuted(bool muted) {}

  @override
  void appendInstructions(String content, {String? delegationId}) {}

  @override
  Future<void> dispose() => _events.close();

  void emit(LiveEvent event) => _events.add(event);
}

/// His live voice's player, without the sound; [left] is what he still says.
class _Playback extends VoicePlayback {
  int left = 0;

  @override
  int get backlog => left;

  @override
  Future<void> init() async {}

  @override
  void add(Uint8List bytes) {}

  @override
  Future<void> flush() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// What the phone was told, in order: true, the screen stays on.
  final told = <Object?>[];

  setUp(() {
    dotenv.loadFromString(envString: 'BACKEND_URL=ws://x');
    told.clear();
    messenger.setMockMethodCallHandler(_screen, (call) async {
      expect(call.method, 'keepOn');
      told.add(call.arguments);
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_screen, null);
    messenger.setMockMethodCallHandler(_recorder, null);
    dotenv.clean();
  });

  LiveTutorSession session({
    _Client? client,
    _Playback? playback,
    Future<String?> Function()? accessToken,
    bool deviceMic = false,
  }) => LiveTutorSession(
    lipSync: TutorLipSync(),
    director: ExpressionDirector(),
    accessToken: accessToken ?? () async => 'token',
    openMic: deviceMic ? null : () async => const Stream<Uint8List>.empty(),
    client: ({required token, tutor, topic}) => client ?? _Client(),
    playback: () => playback ?? _Playback(),
  );

  // Plain tests in real time, as in session_start_test.dart.
  Future<void> wait([int ms = 0]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test('on from connecting until the learner hangs up', () async {
    List<Object?>? whileConnecting;
    final client = _Client(
      onConnect: () async {
        await wait();
        whileConnecting = [...told];
      },
    );
    final s = session(client: client);
    expect(told, isEmpty);

    await s.start();
    expect(whileConnecting, [true]);
    client.emit(const LiveStarted('s1'));
    await wait();
    expect(s.status, LiveStatus.live);
    expect(told, [true]);

    await s.stop();
    expect(told, [true, false]);
    s.dispose();
    await wait();
    expect(told, [true, false]);
  });

  test('the backend ends the call: on until his last words are out', () async {
    final client = _Client();
    final playback = _Playback();
    final s = session(client: client, playback: playback);
    await s.start();
    client.emit(const LiveStarted('s1'));
    playback.left = 2400;
    client
      ..emit(const LiveCallEnd('limit'))
      ..emit(const LiveClosed('closed'));
    await wait(150);
    expect(told, [true]);

    playback.left = 0;
    await wait(150);
    expect(s.status, LiveStatus.offline);
    expect(told, [true, false]);
    s.dispose();
  });

  test('a connection that drops lets the phone lock again', () async {
    final client = _Client();
    final s = session(client: client);
    await s.start();
    client.emit(const LiveStarted('s1'));
    await wait();
    expect(told, [true]);

    client.emit(const LiveClosed('connection closed (1006)'));
    await wait();
    expect(s.status, LiveStatus.offline);
    expect(told, [true, false]);
    s.dispose();
  });

  test('a call that could not start lets the phone lock again', () async {
    messenger.setMockMethodCallHandler(
      _recorder,
      (call) async => call.method == 'hasPermission' ? false : null,
    );
    for (final (s, why) in [
      (session(deviceMic: true), LiveProblem.microphone),
      (session(accessToken: () async => null), LiveProblem.signIn),
      (
        session(
          client: _Client(
            onConnect: () async => throw const SocketException('down'),
          ),
        ),
        LiveProblem.unreachable,
      ),
    ]) {
      told.clear();
      await s.start();
      await wait();
      expect(s.problem, why);
      expect(told, [true, false], reason: '$why');
      s.dispose();
    }
  });

  test('the page goes in the middle of a call', () async {
    final client = _Client();
    final s = session(client: client);
    await s.start();
    client.emit(const LiveStarted('s1'));
    await wait();
    s.dispose();
    await wait();
    expect(told, [true, false]);
  });

  test(
    'the page goes while connecting: what comes later changes nothing',
    () async {
      final token = Completer<String?>();
      final client = _Client();
      final s = session(client: client, accessToken: () => token.future);
      final starting = s.start();
      await wait();
      expect(told, [true]);

      s.dispose();
      await wait();
      expect(told, [true, false]);
      token.complete('token');
      await starting;
      client.emit(const LiveStarted('s1'));
      await wait();
      expect(told, [true, false]);
    },
  );

  test('a call that ends under the next one leaves its screen on', () async {
    final first = session();
    final second = session();
    await first.start();
    await second.start();
    first.dispose();
    await wait();
    expect(told, [true]);

    second.dispose();
    await wait();
    expect(told, [true, false]);
  });

  test('a phone that cannot do it has its call all the same', () async {
    for (final answer in [
      null,
      (MethodCall call) async => throw PlatformException(code: 'no'),
    ]) {
      messenger.setMockMethodCallHandler(_screen, answer);
      final client = _Client();
      final s = session(client: client);
      await s.start();
      client.emit(const LiveStarted('s1'));
      await wait();
      expect(s.status, LiveStatus.live);
      await s.stop();
      s.dispose();
    }
  });

  // A phone without the channel is no error (above), so nothing else would
  // notice if one of the two apps stopped answering it.
  test('both apps answer the channel', () {
    for (final app in [
      'ios/Runner/AppDelegate.swift',
      'android/app/src/main/kotlin/app/germantutor/mobile/MainActivity.kt',
    ]) {
      final source = File(app).readAsStringSync();
      expect(source, contains('"${_screen.name}"'), reason: app);
      expect(source, contains('"keepOn"'), reason: app);
    }
  });
}
