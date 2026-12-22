import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

const _rate = 24000;
const _frame = _rate ~/ 100; // 10 ms

class _Client extends GptLiveClient {
  _Client() : super(token: 'token');

  final _events = StreamController<LiveEvent>.broadcast(sync: true);
  final sent = BytesBuilder();

  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  Future<void> connect() async {}
  @override
  void appendAudio(Uint8List pcm) => sent.add(pcm);
  @override
  void setMuted(bool muted) {}
  @override
  void appendInstructions(String content, {String? delegationId}) {}
  @override
  Future<void> dispose() async => _events.close();

  void emit(LiveEvent event) => _events.add(event);
}

/// Plays into the room, on the room's clock: what the app stops or drops is
/// never heard, and so has no echo.
class _Playback extends VoicePlayback {
  _Playback(int samples) : _all = Int16List(samples);

  final Int16List _all;
  int _in = 0, _out = 0, stops = 0;

  void playInto(Float64List air, int at, int n) {
    for (var i = at; i < at + n && _out < _in; i++) {
      air[i] = _all[_out++] / 32768;
    }
  }

  @override
  Future<void> init() async {}
  @override
  void add(Uint8List bytes) {
    final from = ByteData.sublistView(bytes);
    for (var i = 0; i < bytes.length ~/ 2; i++) {
      _all[_in++] = from.getInt16(i * 2, Endian.little);
    }
  }

  @override
  int get received => _in;
  @override
  int get position => _out;
  @override
  int get backlog => _in - _out;
  @override
  Future<void> flush() async {
    stops++;
    _out = _in;
  }

  @override
  Future<void> dispose() async {}
}

/// When someone talks: from and to, in seconds.
typedef _Talk = (double, double);

/// A sentence of [n] words from [start]: 0.25 s each, 0.08 s between them.
List<_Talk> _words(double start, int n) => [
  for (var i = 0; i < n; i++) (start + i * 0.33, start + i * 0.33 + 0.25),
];

/// A phone on a table, the learner, and the tutor out of its speaker, on a
/// clock that jumps. Each voice is a tone of its own, so what was sent can be
/// told apart again: how much of the learner, how much of his own voice.
class _Room {
  _Room({
    this.learner = const [],
    this.tutor = const [],
    this.voice = 0.12,
    this.echo = 0.5,
    this.echoLate = 0.08,
    this.piece = 0.1,
    this.headphones,
  });

  final List<_Talk> learner, tutor;

  /// The learner's loudness, the share of the tutor's (0.1) that comes back
  /// and how late, and the length of the microphone's pieces, in seconds.
  final double voice, echo, echoLate, piece;

  /// Whether the phone says that there are headphones, at a time.
  final bool Function(double t)? headphones;

  static const _learnerHz = 300, _tutorHz = 500;

  late final Int16List _sent;

  /// How often the app stopped him.
  late final int stops;

  static double _tone(int i, int hz, double rms) =>
      rms * math.sqrt2 * math.sin(2 * math.pi * hz * i / _rate);
  static bool _during(List<_Talk> talks, double t) =>
      talks.any((s) => t >= s.$1 && t < s.$2);

  /// His voice: syllables of different length and loudness, as in speech.
  static Float64List _syllables(int samples) {
    final chance = math.Random(5);
    final out = Float64List(samples);
    for (var at = 0; at < samples;) {
      final n = ((0.09 + 0.17 * chance.nextDouble()) * _rate).round();
      final loud = 0.03 + 0.11 * chance.nextDouble();
      for (var i = 0; i < n && at + i < samples; i++) {
        final shape = math.pow(math.sin(math.pi * i / n), 0.6);
        out[at + i] = _tone(at + i, _tutorHz, loud) * shape;
      }
      at += n + (chance.nextDouble() * 0.05 * _rate).round();
    }
    return out;
  }

  static Uint8List _pcm(Float64List sound, int from, int n) {
    final out = ByteData(n * 2);
    for (var i = 0; i < n; i++) {
      final v = (sound[from + i] * 32767).round().clamp(-32768, 32767);
      out.setInt16(i * 2, v, Endian.little);
    }
    return out.buffer.asUint8List();
  }

  void run(double seconds) => fakeAsync((async) {
    final total = (seconds * _rate).round(), size = (piece * _rate).round();
    const arrives = _rate ~/ 10, ahead = _rate * 15 ~/ 100;
    final his = _syllables(total + arrives);
    for (var i = 0; i < his.length; i++) {
      if (!_during(tutor, i / _rate)) his[i] = 0;
    }
    final air = Float64List(total + _frame), mic = Float64List(total + _frame);

    final client = _Client();
    final playback = _Playback(total + _rate);
    final pieces = StreamController<Uint8List>(sync: true);
    final session = LiveTutorSession(
      lipSync: TutorLipSync(),
      director: ExpressionDirector(clock: () => async.elapsed),
      accessToken: () async => 'token',
      openMic: () async => pieces.stream,
      headphones: () async =>
          headphones?.call(async.elapsed.inMilliseconds / 1000) ?? false,
      client: ({required token, tutor, topic}) => client,
      playback: () => playback,
    );
    unawaited(session.start());
    async.flushMicrotasks();
    client.emit(const LiveStarted('s1'));

    final late = (echoLate * _rate).round();
    var arrived = 0, taken = 0;
    for (var now = 0; now + _frame <= total; now += _frame) {
      // His voice arrives 0.1 s at a time, a little before it is played.
      for (; arrived <= now + ahead && arrived < total; arrived += arrives) {
        client.emit(LiveAudio(_pcm(his, arrived, arrives)));
      }
      playback.playInto(air, now, _frame);
      for (var i = now; i < now + _frame; i++) {
        final theirs = _during(learner, i / _rate);
        mic[i] =
            (theirs ? _tone(i, _learnerHz, voice) : 0) +
            (i < late ? 0 : air[i - late] * echo);
      }
      async.elapse(const Duration(milliseconds: 10));
      for (; taken + size <= now + _frame; taken += size) {
        pieces.add(_pcm(mic, taken, size));
      }
    }
    unawaited(session.stop());
    async.flushTimers();
    session.dispose();
    async.flushMicrotasks();
    stops = playback.stops;
    _sent = Int16List(client.sent.length ~/ 2);
    final sent = ByteData.sublistView(client.sent.toBytes());
    for (var i = 0; i < _sent.length; i++) {
      _sent[i] = sent.getInt16(i * 2, Endian.little);
    }
  });

  /// How long the sound was that the tutor got, in seconds.
  double get length => _sent.length / _rate;

  /// How loud the tone of [hz] is in a frame of what was sent.
  double _loud(int frame, int hz) {
    final from = frame * _frame;
    if (from + _frame > _sent.length) return 0;
    var a = 0.0, b = 0.0;
    for (var i = from; i < from + _frame; i++) {
      final x = _sent[i] / 32767, w = 2 * math.pi * hz * i / _rate;
      a += x * math.sin(w);
      b += x * math.cos(w);
    }
    return math.sqrt(a * a + b * b) * 2 / _frame / math.sqrt2;
  }

  /// The share of each of the learner's words that the tutor got.
  List<double> get kept => [
    for (final (from, to) in learner)
      () {
        final frames = [
          for (var f = (from * 100).ceil(); f + 1 <= (to * 100).floor(); f++)
            _loud(f, _learnerHz) > voice * 0.6,
        ];
        return frames.where((heard) => heard).length / frames.length;
      }(),
  ];

  /// How many seconds of his own voice he got back.
  double get back =>
      [
        for (var f = 0; f < _sent.length ~/ _frame; f++)
          if (_loud(f, _tutorHz) > math.max(0.02 * echo, 0.003)) f,
      ].length /
      100;
}

/// What the tutor gets of the learner, and of himself, while his voice comes
/// out of the phone (the audit of 2026-12-22, item 2).
void main() {
  setUp(() => dotenv.loadFromString(envString: 'BACKEND_URL=ws://x'));
  tearDown(dotenv.clean);

  /// Phones and rooms: how much comes back, how late, in how long pieces.
  final rooms = {
    for (final echo in [0.1, 0.5, 1.0])
      for (final late in [0.04, 0.2])
        for (final piece in [0.04, 0.1])
          'echo $echo, ${(late * 1000).round()} ms late, '
              'pieces of ${(piece * 1000).round()} ms': (
            echo,
            late,
            piece,
          ),
  };

  /// He says hello, which also shows how loud his echo is.
  const hello = (0.2, 4.2);

  for (final MapEntry(key: name, value: (echo, late, piece)) in rooms.entries) {
    _Room room({
      List<_Talk> tutor = const [],
      List<_Talk> learner = const [],
      double voice = 0.12,
    }) => _Room(
      tutor: [hello, ...tutor],
      learner: learner,
      voice: voice,
      echo: echo,
      echoLate: late,
      piece: piece,
    );

    group('$name:', () {
      test('his "Mhm" takes no word from the learner\'s sentence', () {
        for (final at in [6.0, 6.7, 7.4]) {
          final r = room(tutor: [(at, at + 0.3)], learner: _words(5, 9))
            ..run(9);
          expect(r.kept, everyElement(greaterThan(0.95)), reason: 'at $at');
        }
      });

      test('his own voice neither stops him nor goes back to him', () {
        final r = room(tutor: [(5, 9), (9.6, 14), (15, 22), (22.4, 30)])
          ..run(31);
        expect(r.stops, 0);
        expect(r.back, lessThan(0.31)); // of 27 seconds
        // Nothing left out or sent twice: the learner's time is his time.
        expect(r.length, closeTo(31, 0.11));
      });

      if (echo < 1) {
        test('a quick answer arrives', () {
          for (final after in [0.1, 0.2, 0.3]) {
            final r = room(learner: [(4.2 + after, 4.6 + after)])..run(6);
            expect(r.kept.single, greaterThan(0.8), reason: '$after s after');
            expect(r.back, lessThan(0.21));
          }
        });

        test('talking over him stops him, from the first word on', () {
          final r = room(tutor: [(5, 14)], learner: _words(7, 9), voice: 0.3)
            ..run(15);
          expect(r.stops, 1);
          expect(r.kept.first, greaterThan(0.6));
          expect(r.kept.skip(1), everyElement(greaterThan(0.95)));
        });
      }
    });
  }

  test('his answer right after the learner: at most 0.9 s of it goes back', () {
    for (final gap in [0.05, 0.3, 1.0]) {
      final r = _Room(
        tutor: [hello, (7.89 + gap, 12)],
        learner: _words(5, 9), // until 7.89
      )..run(12);
      expect(r.kept, everyElement(greaterThan(0.95)), reason: 'gap $gap');
      expect(r.back, lessThan(gap < 0.25 ? 1.0 : 0.21), reason: 'gap $gap');
    }
  });

  group('with headphones', () {
    test('the learner is heard all the time, however quiet', () {
      final r = _Room(
        tutor: const [hello, (5, 14)],
        learner: [..._words(6, 6), ..._words(10, 6)],
        voice: 0.03,
        echo: 0,
        headphones: (_) => true,
      )..run(15);
      expect(r.kept, everyElement(greaterThan(0.95)));
      expect(r.stops, 0); // he hears them himself, and decides
    });

    test('a Bluetooth speaker is one: his voice stops going back', () {
      for (final late in [0.08, 0.2]) {
        final r = _Room(
          tutor: const [hello, (5, 14), (15, 24)],
          echoLate: late,
          headphones: (_) => true,
        )..run(25);
        expect(r.back, lessThan(4.5)); // of 22 seconds: only at the start
        expect(r.stops, 0);
      }
    });

    test('taken out in the middle of the call: as without', () {
      final r = _Room(
        tutor: const [(4, 10), (11, 20)],
        echo: 0.5,
        headphones: (t) => t < 3,
      )..run(21);
      expect(r.back, lessThan(0.31));
    });
  });
}
