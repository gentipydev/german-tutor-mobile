import 'dart:async';
import 'dart:io' show SocketException;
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
  _Client(this.log, {this.answers}) : super(token: 'token');

  final List<String> log;

  /// Done once the backend answers.
  final Future<void>? answers;

  /// Hanging up takes a moment: `session.closed` may still arrive.
  bool gone = false;
  final _events = StreamController<LiveEvent>.broadcast();
  final sent = <Uint8List>[];

  @override
  Stream<LiveEvent> get events => _events.stream;

  @override
  bool get isOpen => true;

  @override
  Future<void> connect() async {
    log.add('connect');
    await answers;
  }

  @override
  void appendAudio(Uint8List pcm) => sent.add(pcm);

  @override
  void setMuted(bool muted) {}

  @override
  void interrupt() {}

  @override
  Future<void> dispose() async {
    log.add('client gone');
    gone = true;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await _events.close();
  }

  void emit(LiveEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}

/// His live voice's player, without the sound.
class _Playback extends VoicePlayback {
  _Playback(this.log, {this.setUp, this.stuck = false});

  final List<String> log;

  /// Done once the phone has set it up.
  final Future<void>? setUp;

  /// The phone can't close it.
  final bool stuck;
  final queued = <Uint8List>[];
  bool ready = false;

  @override
  Future<void> init() async {
    await setUp;
    ready = true;
    log.add('player');
  }

  @override
  void add(Uint8List bytes) => queued.add(bytes);

  @override
  Future<void> flush() async {}

  @override
  Future<void> dispose() async {
    if (stuck) throw StateError('the player is stuck');
    if (!ready) return;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    log.add('player gone');
    ready = false;
  }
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

  /// A phone has one player and one microphone, and each call its own
  /// connection (the review of 2026-12-22: the end of one call took the next
  /// one's away).
  group('one call after another', () {
    late List<_Client> clients;
    late List<_Playback> players;
    late List<StreamController<Uint8List>> mics;
    late int routes, saves;

    /// What a start waits for, until a test lets it go on.
    late Map<String, Completer<void>> held;
    late bool stuck;
    Object? noMic;

    setUp(() {
      log = [];
      clients = [];
      players = [];
      mics = [];
      routes = saves = 0;
      held = {};
      stuck = false;
      noMic = null;
    });

    Future<void>? hold(String what) => held[what]?.future;

    LiveTutorSession session() => LiveTutorSession(
      lipSync: TutorLipSync(),
      director: ExpressionDirector(),
      accessToken: () async {
        await hold('sign-in');
        return 'token';
      },
      beforeConnect: () async => saves++,
      openMic: () async {
        await hold('microphone');
        if (noMic case final e?) throw e;
        log.add('mic');
        mics.add(StreamController<Uint8List>());
        return mics.last.stream;
      },
      headphones: () async {
        routes++;
        return false;
      },
      client: ({required token, tutor, topic}) {
        clients.add(_Client(log, answers: hold('connection')));
        return clients.last;
      },
      playback: () {
        players.add(_Playback(log, setUp: hold('player'), stuck: stuck));
        return players.last;
      },
    );

    /// Nothing of a call is left: no connection, no player, nobody at the
    /// microphone, and nothing that still runs.
    Future<void> nothingIsLeft() async {
      expect(clients.where((c) => !c.gone), isEmpty);
      expect(players.where((p) => p.ready), isEmpty);
      expect(mics.where((m) => m.hasListener), isEmpty);
      final before = routes;
      await wait(1100);
      expect(routes, before);
    }

    test('the next one keeps what is its own', () async {
      final s = session();
      await s.start();
      clients[0].emit(const LiveClosed('no tutor'));
      await wait();
      expect(s.status, LiveStatus.error);
      // They tap again at once, and the first is still being put away.
      await s.start();
      expect(log, containsAllInOrder(['player gone', 'player', 'connect']));
      await wait(200);
      clients[1].emit(const LiveStarted('s2'));
      clients[1].emit(LiveAudio(Uint8List(960)));
      await wait();
      expect(s.status, LiveStatus.live);
      expect(players[1].queued, hasLength(1));
      expect(players[1].ready, isTrue);
      expect(clients.map((c) => c.gone), [true, false]);
      expect(mics.map((m) => m.hasListener), [false, true]);
      await s.stop();
      expect(s.status, LiveStatus.offline);
      await nothingIsLeft();
      s.dispose();
    });

    for (final stage in const [
      'sign-in',
      'player',
      'connection',
      'microphone',
    ]) {
      test('ended while it waits for the $stage: there is no call, and '
          'the next one is as usual', () async {
        final s = session();
        held[stage] = Completer();
        final starting = s.start();
        await wait(20);
        expect(s.status, LiveStatus.connecting);
        final stopped = s.stop();
        await wait(100);
        held.remove(stage)!.complete();
        await Future.wait([starting, stopped]);
        for (final c in clients) {
          c.emit(const LiveStarted('s1'));
        }
        await wait(20);
        expect(s.status, LiveStatus.offline);
        expect(s.problem, isNull);
        await nothingIsLeft();

        await s.start();
        clients.last.emit(const LiveStarted('s2'));
        await wait();
        expect(s.status, LiveStatus.live);
        expect(players.last.ready, isTrue);
        expect(mics.last.hasListener, isTrue);
        await s.stop();
        await nothingIsLeft();
        s.dispose();
      });
    }

    test('ended before the last one is gone: it never begins', () async {
      final s = session();
      await s.start();
      clients.single.emit(const LiveClosed('no tutor'));
      await wait();
      expect(s.status, LiveStatus.error);
      await Future.wait([s.start(), s.stop()]);
      expect(s.status, LiveStatus.offline);
      expect(saves, 1);
      expect(players, hasLength(1));
      await nothingIsLeft();
      s.dispose();
    });

    test('ended as it connects, and the connection says so: that is no '
        'failure', () async {
      final s = session();
      final seen = <LiveStatus>{};
      s.addListener(() => seen.add(s.status));
      held['connection'] = Completer();
      final starting = s.start();
      await wait(20);
      final stopped = s.stop();
      held['connection']!.completeError(const SocketException('hung up'));
      await Future.wait([starting, stopped]);
      expect(seen, {LiveStatus.connecting, LiveStatus.offline});
      expect(s.problem, isNull);
      await nothingIsLeft();
      s.dispose();
    });

    test(
      'two taps to end it, and one for the next: that one goes on',
      () async {
        final s = session();
        await s.start();
        clients.single.emit(const LiveStarted('s1'));
        await wait();
        final seen = <LiveStatus>[];
        Future<void>? next;
        s.addListener(() {
          seen.add(s.status);
          if (s.status == LiveStatus.offline) next ??= s.start();
        });
        await Future.wait([s.stop(), s.stop()]);
        await next;
        expect(seen, [LiveStatus.offline, LiveStatus.connecting]);
        clients.last.emit(const LiveStarted('s2'));
        await wait();
        expect(s.status, LiveStatus.live);
        await s.stop();
        s.dispose();
      },
    );

    test('refused while the microphone opens: nothing is left', () async {
      final s = session();
      held['microphone'] = Completer();
      final starting = s.start();
      await wait(20);
      clients.single
        ..emit(const LiveRefused('allowance', null))
        ..emit(const LiveClosed('refused'));
      await wait(20);
      held['microphone']!.complete();
      await starting;
      await wait(200);
      expect(s.status, LiveStatus.offline);
      expect(s.refused, isNotNull);
      await nothingIsLeft();
      s.dispose();
    });

    test('no microphone, although he is there: no call either', () async {
      final s = session();
      held['microphone'] = Completer();
      noMic = StateError('something else has it');
      final starting = s.start();
      await wait(20);
      clients.single.emit(const LiveStarted('s1'));
      await wait();
      expect(s.status, LiveStatus.live);
      held.remove('microphone')!.complete();
      await starting;
      expect(s.status, LiveStatus.error);
      expect(s.problem, LiveProblem.unreachable);
      await nothingIsLeft();
      s.dispose();
    });

    test('a player that can\'t be closed keeps nobody in the call', () async {
      stuck = true;
      final s = session();
      await s.start();
      clients.last.emit(const LiveStarted('s1'));
      await wait();
      await s.stop();
      expect(s.status, LiveStatus.offline);
      await s.start();
      clients.last.emit(const LiveStarted('s2'));
      await wait();
      expect(s.status, LiveStatus.live);
      await s.stop();
      s.dispose();
    });
  });

  test('a word the backend found in the call is passed on', () async {
    final s = session();
    addTearDown(s.dispose);
    final words = <String>[];
    s.words.listen((w) => words.add('${w.full}: ${w.gloss}'));
    await s.start();
    final backend = GptLiveClient(token: 't');
    backend.events.listen(client.emit);
    backend
      ..debugReceive(
        '{"type":"tutor.word","lemma":"Brötchen","article":"das",'
        '"gloss":"bread roll","source":"taught"}',
      )
      ..debugReceive(
        '{"type":"tutor.word","lemma":"bezahlen","article":null,'
        '"gloss":null,"source":"saved"}',
      )
      ..debugReceive('{"type":"tutor.word","lemma":""}');
    await wait(20);
    expect(words, ['das Brötchen: bread roll', 'bezahlen: null']);
  });
}
