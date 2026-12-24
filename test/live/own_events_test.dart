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

/// What a feature and the backend tell each other in a call ([LiveOwn],
/// `sendOwn`), without a class for each.
void main() {
  setUp(() => dotenv.loadFromString(envString: 'BACKEND_URL=ws://x'));
  tearDown(dotenv.clean);

  GptLiveClient client([Uri? uri]) => GptLiveClient(
    uri: uri ?? Uri.parse('ws://localhost/v1/live'),
    token: 't',
  );

  test(
    'an event of the backend\'s own comes with its name and all it says; '
    'those of GPT-Live don\'t, and the known ones keep their classes',
    () async {
      final live = client();
      addTearDown(live.dispose);
      final heard = <LiveEvent>[];
      live.events.listen(heard.add);
      live
        ..debugReceive('{"type":"tutor.help","words":["der Termin"],"id":3}')
        ..debugReceive('{"type":"exam.part","part":1,"seconds":180}')
        ..debugReceive('{"type":"call.later"}')
        ..debugReceive('{"type":"session.something.new"}')
        ..debugReceive('{"type":"tutorial"}')
        ..debugReceive('{"type":"call.alive"}')
        ..debugReceive('{"type":"call.line","id":"a","within":45}')
        ..debugReceive('{"type":"tutor.word","lemma":""}')
        ..debugReceive('{"type":"call.end","reason":"limit"}');
      await Future<void>.delayed(Duration.zero);
      expect(heard.whereType<LiveOwn>().map((e) => e.type), [
        'tutor.help',
        'exam.part',
        'call.later',
      ]);
      expect((heard.first as LiveOwn).data['words'], ['der Termin']);
      expect(heard.last, isA<LiveCallEnd>());
      expect(heard, hasLength(4));
    },
  );

  test('one that comes after hanging up breaks nothing', () async {
    final live = client();
    await live.dispose();
    expect(
      () => live.debugReceive('{"type":"tutor.help","words":[]}'),
      returnsNormally,
    );
    expect(() => live.sendOwn('call.help'), returnsNormally);
  });

  test('the app\'s own goes to the backend with what it says', () async {
    HttpOverrides.global = null; // (a real connection, on this machine)
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final got = <Map<String, dynamic>>[];
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((raw) => got.add(jsonDecode(raw as String)));
    });
    final live = client(Uri.parse('ws://127.0.0.1:${server.port}/v1/live'));
    await live.connect();
    // (What it is called can't be written over.)
    live.sendOwn('call.help', {'want': 'words', 'id': 7, 'type': 'x'});
    for (var i = 0; i < 100 && got.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(got.first, containsPair('type', 'call.help'));
    expect(got.first, containsPair('want', 'words'));
    expect(got.first, containsPair('id', 7));
    await live.dispose();
  });

  test('the page hears it from the conversation, and only its own', () async {
    final backend = StreamController<LiveEvent>.broadcast();
    final asked = <String>[];
    final session = LiveTutorSession(
      lipSync: TutorLipSync(),
      director: ExpressionDirector(),
      accessToken: () async => 'token',
      openMic: () async => const Stream.empty(),
      headphones: () async => false,
      client: ({required token, tutor, topic}) => _Client(backend, asked),
      playback: () => _Silent(),
    );
    addTearDown(session.dispose);
    // Without a call it goes nowhere.
    session.sendOwn('call.help');
    expect(asked, isEmpty);
    final heard = <String>[];
    session.own.listen((e) => heard.add('${e.type} ${e.data['id']}'));
    await session.start();
    backend
      ..add(const LiveStarted('s'))
      ..add(const LiveWord('Brot'))
      ..add(const LiveOwn('tutor.help', {'id': 1}));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    session.sendOwn('call.help', {'id': 1});
    expect(heard, ['tutor.help 1']);
    expect(asked, ['call.help {id: 1}']);
  });
}

/// The backend, as a test plays it.
class _Client extends GptLiveClient {
  _Client(this.backend, this.asked) : super(token: 't');

  final StreamController<LiveEvent> backend;
  final List<String> asked;

  @override
  Stream<LiveEvent> get events => backend.stream;

  @override
  Future<void> connect() async {}

  @override
  void appendAudio(Uint8List pcm) {}

  @override
  void sendOwn(String type, [Map<String, Object?> data = const {}]) =>
      asked.add('$type $data');

  @override
  Future<void> dispose() async {}
}

/// His voice's player, without the sound.
class _Silent extends VoicePlayback {
  @override
  Future<void> init() async {}

  @override
  void add(Uint8List bytes) {}

  @override
  Future<void> flush() async {}

  @override
  Future<void> dispose() async {}
}
