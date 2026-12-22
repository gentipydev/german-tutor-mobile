import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

const _rate = 24000;

/// His live voice's player, without the sound: it plays in real time what it
/// has.
class _Playback extends VoicePlayback {
  final _clock = Stopwatch();
  int _received = 0, _played = 0;

  @override
  int get received => _received;
  @override
  int get position {
    final due = _clock.elapsedMicroseconds * _rate ~/ 1000000;
    _clock.reset();
    return _played = math.min(_received, _played + due);
  }

  @override
  int get backlog => _received - position;
  @override
  Future<void> init() async => _clock.start();
  @override
  void add(Uint8List bytes) {
    position;
    _received += bytes.length ~/ 2;
  }

  @override
  Future<void> flush() async => _played = _received;
  @override
  Future<void> dispose() async {}
}

/// The backend, as a phone meets it: it names the call, and from then on he
/// is heard all the time (his silence too).
class _Backend {
  static Future<_Backend> open() async {
    final backend = _Backend._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    backend._server.listen(backend._answer);
    return backend;
  }

  _Backend._(this._server);
  final HttpServer _server;
  int get port => _server.port;

  /// What it says first, and how it treats who comes back.
  num within = 5;
  Map<String, Object?>? limits;
  int? refuses;
  Duration slow = Duration.zero;
  bool loud = false, quiet = false;

  final asked = <Uri>[];
  final tokens = <String>[];
  final heard = <List<Map<String, dynamic>>>[];
  final _open = <WebSocket>[];

  Map<String, String> get lastAsked => asked.last.queryParameters;

  Future<void> _answer(HttpRequest request) async {
    asked.add(request.uri);
    tokens.add(request.headers.value('authorization')!.split(' ').last);
    if (slow > Duration.zero) await Future<void>.delayed(slow);
    final back = request.uri.queryParameters.containsKey('resume');
    if (refuses case final status? when back) {
      request.response.statusCode = status;
      return unawaited(request.response.close());
    }
    final socket = await WebSocketTransformer.upgrade(request);
    final said = <Map<String, dynamic>>[];
    heard.add(said);
    _open.add(socket);
    void say(Map<String, Object?> event) => socket.add(jsonEncode(event));
    if (!back) {
      say({'type': 'call.line', 'id': 'line-1', 'within': within});
      if (limits case final limits?) say({'type': 'call.limits', ...limits});
      say({
        'type': 'session.started',
        'session': {'id': 's1'},
      });
    }
    final voice = Timer.periodic(const Duration(milliseconds: 20), (_) {
      say(
        quiet
            ? {'type': 'call.alive'}
            : {'type': 'session.output_audio.delta', 'delta': _voice()},
      );
    });
    socket.listen(
      (raw) => said.add(jsonDecode(raw as String) as Map<String, dynamic>),
      onDone: voice.cancel,
      onError: (_) => voice.cancel(),
    );
  }

  /// 20 ms of him.
  String _voice() {
    final pcm = Int16List(_rate ~/ 50);
    if (loud) {
      for (var i = 0; i < pcm.length; i++) {
        pcm[i] = (9000 * math.sin(2 * math.pi * 200 * i / _rate)).round();
      }
    }
    return base64Encode(pcm.buffer.asUint8List());
  }

  /// It ends the call: why, then it hangs up.
  Future<void> end(String reason, {bool hangUp = true}) async {
    _open.last.add(jsonEncode({'type': 'call.end', 'reason': reason}));
    if (hangUp) await this.hangUp();
  }

  Future<void> hangUp() => _open.last.close(WebSocketStatus.normalClosure);

  bool said(int connection, String kind) =>
      heard.length > connection &&
      heard[connection].any((e) => e['type'] == kind);

  Future<void> close() => _server.close(force: true);
}

/// The network between the phone and the backend, which can go away.
class _Network {
  static Future<_Network> to(int port) async {
    final net = _Network._(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
      port,
    );
    net._server.listen(net._connect);
    return net;
  }

  _Network._(this._server, this._backend);
  final ServerSocket _server;
  final int _backend;
  int get port => _server.port;

  /// There is no network: every connection is refused.
  bool down = false;
  int tries = 0;
  final _lines = <_Wire>[];

  Future<void> _connect(Socket phone) async {
    tries++;
    if (down) return phone.destroy();
    final backend = await Socket.connect(
      InternetAddress.loopbackIPv4,
      _backend,
    );
    _lines.add(_Wire(phone, backend));
  }

  /// Every connection breaks, and both ends notice.
  void cut() {
    for (final line in _lines) {
      line.cut();
    }
  }

  /// It stutters: what is sent meanwhile comes all at once afterwards.
  Future<void> stutter(Duration time) async {
    for (final line in _lines) {
      line.late = [];
    }
    await Future<void>.delayed(time);
    for (final line in _lines) {
      line.catchUp();
    }
  }

  /// Nothing comes through the connections there are, and nobody is told.
  void hold() {
    for (final line in _lines) {
      line.held = true;
    }
  }

  void cutTheOld() => _lines.first.cut();

  Future<void> close() async {
    cut();
    await _server.close();
  }
}

class _Wire {
  _Wire(this.phone, this.backend) {
    _pass(phone, backend);
    _pass(backend, phone);
  }
  final Socket phone, backend;
  bool held = false;
  List<(Socket, List<int>)>? late;

  void _pass(Socket from, Socket to) => from.listen(
    (bytes) {
      if (held) return;
      late == null ? to.add(bytes) : late!.add((to, bytes));
    },
    onError: (_) => cut(),
    onDone: () {
      if (!held) cut();
    },
  );

  void catchUp() {
    for (final (to, bytes) in late!) {
      to.add(bytes);
    }
    late = null;
  }

  void cut() {
    phone.destroy();
    backend.destroy();
  }
}

/// A phone that loses its connection in the middle of a call comes back to it
/// (the audit of 2026-12-22, item 3), against a real server on this machine.
/// Plain tests: a widget test's clock and HTTP client are not the real ones.
void main() {
  late _Backend backend;
  late _Network net;
  late StreamController<Uint8List> mic;
  late _Playback playback;
  late int mics, tokens;

  setUp(() async {
    HttpOverrides.global = null; // the real client, not the tests' stand-in
    backend = await _Backend.open();
    net = await _Network.to(backend.port);
    mic = StreamController<Uint8List>.broadcast();
    mics = tokens = 0;
    dotenv.loadFromString(envString: 'BACKEND_URL=ws://127.0.0.1:${net.port}');
  });
  tearDown(() async {
    await net.close();
    await backend.close();
    await mic.close();
    dotenv.clean();
  });

  LiveTutorSession session(Duration quietMost) => LiveTutorSession(
    lipSync: TutorLipSync(),
    director: ExpressionDirector(),
    tutor: 'emma',
    accessToken: () async => 'token-${++tokens}',
    openMic: () async {
      mics++;
      return mic.stream;
    },
    playback: () => playback = _Playback(),
    headphones: () async => false,
    client: GptLiveClient.new,
    quietMost: quietMost,
    tryFor: const Duration(milliseconds: 800),
  );

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  Future<void> until(bool Function() holds) async {
    final clock = Stopwatch()..start();
    while (!holds()) {
      if (clock.elapsed > const Duration(seconds: 4)) fail('it never came');
      await wait(5);
    }
  }

  Future<LiveTutorSession> calling({
    Duration quietMost = const Duration(milliseconds: 400),
  }) async {
    final s = session(quietMost);
    await s.start();
    await until(() => s.status == LiveStatus.live);
    return s;
  }

  test('a call goes on when its connection breaks', () async {
    final s = await calling();
    expect(backend.lastAsked, containsPair('can_resume', '1'));
    expect(backend.lastAsked, isNot(contains('resume')));

    net.cut();
    await until(() => s.reconnecting);
    expect(s.status, LiveStatus.live); // so the screen stays on, too
    await until(() => !s.reconnecting);
    expect(backend.asked, hasLength(2));
    expect(backend.lastAsked, containsPair('resume', 'line-1'));
    expect(backend.lastAsked, containsPair('can_resume', '1'));
    expect(double.parse(backend.lastAsked['away']!), lessThan(1));
    expect(backend.tokens, ['token-1', 'token-2']); // the first may be old

    mic.add(Uint8List(4800));
    await until(() => backend.said(1, 'session.input_audio.append'));
    expect(mics, 1);
    expect(s.status, LiveStatus.live);
    expect(s.endedBy, isNull);
    await s.stop();
    expect(backend.heard[1].last['type'], 'session.close');
    s.dispose();
  });

  test('an interruption only says so: the words are the backend\'s', () async {
    backend.loud = true;
    final s = await calling();
    await until(() => s.tutorSpeaking);
    await s.interrupt();
    await until(() => backend.said(0, 'call.interrupt'));
    // Nothing the app sends can steer him: a changed app could, too.
    for (final event in backend.heard[0]) {
      expect(event['type'], isNot('session.instructions.append'));
      expect(event.keys, isNot(contains('content')));
    }
    final said = backend.heard[0].firstWhere(
      (e) => e['type'] == 'call.interrupt',
    );
    expect(said.keys, everyElement(isIn(['type', 'event_id'])));
    s.dispose();
  });

  test('a connection that goes quiet is as good as gone', () async {
    final s = await calling();
    net.hold();
    await wait(200);
    expect(s.reconnecting, isFalse); // a stutter is none
    await until(() => s.reconnecting);
    await until(() => !s.reconnecting);
    expect(backend.asked, hasLength(2));
    expect(double.parse(backend.lastAsked['away']!), closeTo(0.4, 0.2));
    expect(s.status, LiveStatus.live);
    await wait(600);
    expect(backend.asked, hasLength(2)); // and it stays with the new one,
    net.cutTheOld();
    await wait(200);
    expect(backend.asked, hasLength(2)); // also when the old one ends at last
    expect(s.reconnecting, isFalse);
    await s.stop();
    s.dispose();
  });

  test('it tries until there is a network again', () async {
    final s = await calling();
    net.down = true;
    net.cut();
    await wait(1300);
    expect(s.reconnecting, isTrue);
    final tries = net.tries;
    expect(tries, inInclusiveRange(3, 6)); // not all the time
    net.down = false;
    await until(() => !s.reconnecting);
    expect(double.parse(backend.lastAsked['away']!), closeTo(1.5, 0.4));
    expect(s.status, LiveStatus.live);
    await s.stop();
    s.dispose();
  });

  test('it gives up once the backend no longer waits', () async {
    backend.within = 1;
    final s = await calling();
    net.down = true;
    net.cut();
    await wait(700);
    expect(s.status, LiveStatus.live);
    await until(() => s.status == LiveStatus.offline);
    expect(s.endedBy, LiveTutorSession.dropped);
    expect(s.reconnecting, isFalse);
    expect(s.problem, isNull);
    s.dispose();
  });

  for (final status in const [410, 401, 403]) {
    test('the backend answers $status: there is no way back', () async {
      final s = await calling();
      backend.refuses = status;
      net.cut();
      await until(() => s.status == LiveStatus.offline);
      expect(backend.asked, hasLength(2));
      expect(s.endedBy, LiveTutorSession.dropped);
      s.dispose();
    });
  }

  test('a backend that is busy is asked again', () async {
    final s = await calling();
    backend.refuses = 503;
    net.cut();
    await until(() => backend.asked.length == 3);
    backend.refuses = null;
    await until(() => !s.reconnecting);
    expect(s.status, LiveStatus.live);
    await s.stop();
    s.dispose();
  });

  test('hung up on the way back, it ends there too', () async {
    final s = await calling();
    backend.slow = const Duration(milliseconds: 300);
    net.cut();
    await until(() => backend.asked.length == 2);
    await s.stop();
    expect(s.status, LiveStatus.offline);
    expect(s.reconnecting, isFalse);
    await until(() => backend.said(1, 'session.close'));
    expect(s.endedBy, isNull);
    s.dispose();
  });

  for (final hangUp in const [true, false]) {
    test(
      'a call the backend has ended is not come back to '
      '(${hangUp ? 'it hangs up' : 'the connection breaks first'})',
      () async {
        final s = await calling();
        await backend.end('limit', hangUp: hangUp);
        await wait(50);
        if (!hangUp) net.cut();
        await until(() => s.status == LiveStatus.offline);
        await wait(300);
        expect(backend.asked, hasLength(1));
        expect(s.endedBy, 'limit');
        s.dispose();
      },
    );
  }

  test('a call the backend hangs up without a word is over', () async {
    final s = await calling();
    await backend.hangUp();
    await until(() => s.status == LiveStatus.offline);
    await wait(100);
    expect(backend.asked, hasLength(1));
    expect(s.endedBy, LiveTutorSession.dropped);
    s.dispose();
  });

  test('a quiet tutor on a line that is alive is no lost connection', () async {
    backend.quiet = true;
    final s = await calling();
    await wait(900);
    expect(s.reconnecting, isFalse);
    expect(backend.asked, hasLength(1));
    await s.stop();
    s.dispose();
  });

  test('its time runs out while the phone is away: a calm ending', () async {
    backend.limits = {'mode': 'free', 'limit_seconds': 1, 'ends_by': 'limit'};
    final s = await calling();
    net.down = true;
    net.cut();
    await until(() => s.status == LiveStatus.offline);
    expect(s.endedBy, 'limit');
    s.dispose();
  });

  test('muted on the way back, it is muted there', () async {
    final s = await calling();
    net.down = true;
    net.cut();
    await until(() => s.reconnecting);
    s.setMuted(true);
    net.down = false;
    await until(() => backend.said(1, 'session.input_audio.mute'));
    await s.stop();
    s.dispose();
  });

  test('the orb does not listen while nobody does', () async {
    final s = await calling();
    net.down = true;
    net.cut();
    await until(() => s.reconnecting);
    final loud = Int16List(_rate ~/ 50)..fillRange(0, _rate ~/ 50, 9000);
    final talking = Timer.periodic(
      const Duration(milliseconds: 20),
      (_) => mic.add(loud.buffer.asUint8List()),
    );
    await wait(300);
    expect(s.micLevel.value, lessThan(0.05));
    net.down = false;
    await until(() => !s.reconnecting);
    await wait(300);
    expect(s.micLevel.value, greaterThan(0.3)); // and then it does again
    talking.cancel();
    await s.stop();
    s.dispose();
  });

  test('after a stutter he is late only until his next pause', () async {
    backend.loud = true;
    final s = await calling(quietMost: const Duration(seconds: 2));
    int lateBy() => playback.backlog * 1000 ~/ _rate;
    await wait(300);
    expect(lateBy(), lessThan(200));
    await net.stutter(const Duration(milliseconds: 800));
    await wait(100);
    expect(lateBy(), greaterThan(600)); // nothing he says is cut out
    backend.loud = false;
    await wait(900);
    expect(lateBy(), lessThan(450));
    expect(backend.asked, hasLength(1));
    await s.stop();
    s.dispose();
  });

  test('his mouth stops with his voice', () async {
    backend.loud = true;
    final s = await calling();
    await until(() => s.tutorSpeaking);
    net.down = true;
    net.cut();
    await until(() => s.reconnecting);
    await until(() => !s.tutorSpeaking);
    expect(s.reconnecting, isTrue);
    await s.stop();
    s.dispose();
  });
}
