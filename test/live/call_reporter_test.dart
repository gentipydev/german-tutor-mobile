import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

const _rate = 24000;

/// The backend, as a test plays it: what the app tells it is in [log].
class _Client extends GptLiveClient {
  _Client() : super(token: 'token') {
    waits = const Duration(seconds: 30);
  }

  final _events = StreamController<LiveEvent>.broadcast(sync: true);
  final log = <Map<String, Object?>>[];
  final pages = <int>[]; // when each was sent, by the app's clock
  bool line = true;

  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  bool get isOpen => line;
  @override
  bool get canComeBack => true;
  @override
  Future<void> connect() async {}
  @override
  Future<void> comeBack(String token, {required Duration within}) async =>
      line = true;
  @override
  void letGo() => line = false;
  @override
  void appendAudio(Uint8List pcm) {}
  @override
  void setMuted(bool muted) {}
  @override
  void interrupt() {}
  @override
  void sendOwn(String type, [Map<String, Object?> data = const {}]) {
    expect((type, line), ('call.log', true));
    pages.add(data['at']! as int);
    log.addAll((data['log']! as List).cast());
  }

  @override
  Future<void> dispose() async => _events.close();

  void emit(LiveEvent event) {
    if (line) _events.add(event);
  }

  List<Map<String, Object?>> of(String kind) => [
    for (final e in log)
      if (e['k'] == kind) e,
  ];
}

/// Plays in real time what has come, as the real one does: it begins once
/// there is a little of it, and stands still when there is no more.
class _Player extends VoicePlayback {
  _Player(this._now);

  final double Function() _now;
  int _in = 0;
  double _out = 0, _since = 0;
  bool _waits = true;

  @override
  Future<void> init() async {}
  @override
  void add(Uint8List bytes) {
    _play();
    _in += bytes.length ~/ 2;
    if (_in - _out >= 0.12 * _rate) _waits = false;
  }

  void _play() {
    final now = _now();
    if (!_waits) _out = math.min(_in.toDouble(), _out + (now - _since) * _rate);
    if (_out >= _in) _waits = true;
    _since = now;
  }

  @override
  int get received => _in;
  @override
  int get position {
    _play();
    return _out.floor();
  }

  @override
  int get backlog => _in - position;
  @override
  Future<void> flush() async {
    _out = _in.toDouble();
    _waits = true;
  }

  @override
  Future<void> dispose() async {}
}

class _Call {
  _Call(this._async) {
    session = LiveTutorSession(
      lipSync: TutorLipSync(),
      director: ExpressionDirector(clock: () => _async.elapsed),
      accessToken: () => Future.delayed(
        const Duration(milliseconds: 300),
        () => 'token', // (the sign-in takes a moment)
      ),
      openMic: () async => (_mic = StreamController(sync: true)).stream,
      headphones: () async => headphones,
      client: ({required token, tutor, topic}) => client,
      playback: () => _Player(_seconds),
      stopwatch: () => _async.getClock(DateTime(2026)).stopwatch(),
    );
    unawaited(session.start());
    _async.elapse(const Duration(milliseconds: 400));
  }

  final FakeAsync _async;
  StreamController<Uint8List>? _mic;
  final client = _Client();
  bool headphones = false;
  late final LiveTutorSession session;
  int _piece = 0;

  double _seconds() => _async.elapsed.inMicroseconds / 1e6;

  void begins({bool watched = true}) {
    if (watched) client.emit(const LiveOwn('call.watch', {}));
    client.emit(const LiveStarted('s1'));
  }

  /// A tenth of a second of a voice, whose sound changes as in speech.
  Uint8List _sound(double loud) {
    final n = _piece++;
    final share = const [1.0, 0.5, 0.8, 0.3][n % 4];
    final high = const [300, 700, 2400, 450][n % 4];
    final out = ByteData(_rate ~/ 10 * 2);
    for (var i = 0; i < _rate ~/ 10; i++) {
      final t = 2 * math.pi * i / _rate;
      final v = loud * share * (math.sin(150 * t) + math.sin(high * t)) / 2;
      out.setInt16(i * 2, (v * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  void pass(
    double seconds, {
    bool tutor = false,
    double learner = 0.0005,
    bool stream = true,
  }) {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      if (stream) client.emit(LiveAudio(_sound(tutor ? 0.4 : 0)));
      _mic!.add(_sound(learner));
      _async.elapse(const Duration(milliseconds: 100));
    }
  }

  void tutor(String text) {
    for (final word in _words(text)) {
      client.emit(LiveTutorText(word));
      pass(0.3, tutor: true);
    }
  }

  void learner(String text) {
    final words = _words(text);
    pass(0.3 * words.length, learner: 0.3);
    pass(0.4);
    for (final w in words) {
      client.emit(LiveStudentText(w));
    }
  }

  static List<String> _words(String text) => [
    for (final (i, w) in text.split(' ').indexed) i == 0 ? w : ' $w',
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(
    () =>
        dotenv.loadFromString(envString: 'BACKEND_URL=ws://x\nECHO_GUARD=true'),
  );
  tearDown(dotenv.clean);

  void call(String name, void Function(_Call call, LiveTutorSession s) body) =>
      test(
        name,
        () => fakeAsync((async) {
          final flutter = FlutterError.onError;
          final platform = PlatformDispatcher.instance.onError;
          final call = _Call(async);
          body(call, call.session);
          unawaited(call.session.stop());
          async.elapse(const Duration(seconds: 1));
          call.session.dispose();
          async.flushMicrotasks();
          // It leaves nothing behind.
          expect(FlutterError.onError, flutter);
          expect(PlatformDispatcher.instance.onError, platform);
        }),
      );

  call('it says nothing while nobody watches', (call, s) {
    call
      ..begins(watched: false)
      ..tutor('Hallo! Wie geht es dir?')
      ..pass(1)
      ..learner('Mir geht es gut.')
      ..pass(2);
    expect(call.client.log, isEmpty);
  });

  call('a call that is watched: the start, the voice, the mouth, the page', (
    call,
    s,
  ) {
    call
      ..begins()
      ..tutor('Super! Wie geht es dir heute?')
      ..pass(2)
      ..learner('Mir geht es gut.')
      ..pass(1.5)
      ..tutor('Schön. Was machst du morgen?')
      ..pass(2);
    unawaited(s.stop());
    final c = call.client;

    // The start: known in the end, though most of it was before the question.
    final steps = c.of('start').last;
    expect(steps['signIn'], inInclusiveRange(300, 400));
    expect(
      steps.keys,
      containsAll(['microphone', 'player', 'server', 'micOpen', 'tutor']),
    );
    expect(steps['heard'], greaterThan(steps['tutor']! as int));

    // The voice, twice, each about as long as it was said.
    expect(c.of('heard'), hasLength(2));
    final [first, second] = c.of('quiet');
    expect(first['ms'], closeTo(1800, 150));
    expect(second['ms'], closeTo(1500, 150));
    expect(c.of('gap'), isEmpty);
    final beats = c.of('beat');
    int sum(String what) => beats.fold(0, (sum, b) => sum + (b[what]! as int));
    expect(sum('spoke'), closeTo(3300, 300));
    expect(sum('spoken'), closeTo(1200, 300));
    expect(sum('lost'), 0);
    expect(beats.first['mouth'], greaterThan(1)); // it moves
    expect(beats.first['behind'], inInclusiveRange(100, 400));
    expect(beats.map((b) => b['stall']! as int), everyElement(lessThan(50)));
    expect(beats.map((b) => b['mb']! as int), everyElement(greaterThan(10)));

    // Whose turn the page showed, and the words, each turn's once and whole.
    expect(
      [for (final t in c.of('turn')) t['whose']],
      ['tutor', 'learner', 'thinking', 'tutor', 'learner'],
    );
    expect(
      [for (final x in c.of('shown')) (x['who'], x['text'])],
      [
        ('tutor', 'Super! Wie geht es dir heute?'),
        ('tutor', 'Schön. Was machst du morgen?'),
        ('learner', 'Mir geht es gut.'),
      ],
    );
    final face = c.of('face');
    final happy = face.firstWhere((f) => f['mood'] == 'happy');
    expect(happy['why'], contains('tutor: '));
    expect(c.of('gesture'), isNotEmpty);

    // Once a second, in the order of time (the end of a stretch is known a
    // little later), and all of it.
    expect(c.pages, hasLength(beats.length + 1));
    final times = [for (final b in beats) b['at']! as int];
    expect(times, [...times]..sort());
    expect(c.pages.last, greaterThanOrEqualTo(times.last));
  });

  call('a voice that is cut off in a word is a gap, a pause is none', (
    call,
    s,
  ) {
    call
      ..begins()
      ..tutor('Das ist')
      ..pass(0.7, stream: false)
      ..tutor(' sehr gut.')
      ..pass(3);
    final gaps = call.client.of('gap');
    expect(gaps, hasLength(1));
    expect(gaps.single['ms'], inInclusiveRange(450, 750));
    expect(
      gaps.single['behind'],
      lessThan(60),
    ); // nothing was here to be played
    expect(call.client.of('heard'), hasLength(1)); // it is still one stretch
  });

  call('a tutor who is stopped has no gap', (call, s) {
    call
      ..begins()
      ..tutor('Das ist eine lange');
    unawaited(s.interrupt());
    call
      ..pass(0.5, tutor: true) // what comes now isn't heard
      ..pass(1.5)
      ..tutor('Gut.')
      ..pass(1);
    final c = call.client;
    expect(c.of('stopped').single['why'], 'tap');
    expect(c.of('gap'), isEmpty);
    final dropped = [for (final b in c.of('beat')) b['dropped'] ?? 0];
    expect(dropped.cast<int>().fold(0, (sum, ms) => sum + ms), 500);
  });

  call('a learner who talks over the tutor: heard, or left out', (call, s) {
    call
      ..begins()
      ..tutor('Das ist eine sehr lange Geschichte und sie');
    // His voice comes back a little; a learner no louder than that isn't told
    // from it.
    call
      ..pass(3, tutor: true, learner: 0.05)
      ..pass(1, tutor: true, learner: 0.09);
    final c = call.client;
    final lost = [for (final b in c.of('beat')) b['lost']! as int];
    expect(lost.last, greaterThan(500));
    expect(c.of('stopped'), isEmpty);
    call.pass(1, tutor: true, learner: 0.6);
    expect(c.of('stopped').first['why'], 'talked over');
  });

  call('what happens without a line comes with the next one', (call, s) {
    call
      ..begins()
      ..tutor('Hallo! Wie geht es dir?')
      ..pass(1.5);
    final c = call.client;
    s.leave();
    expect(c.line, isFalse);
    // That they leave is told at once, while there still is a line.
    expect((c.log.last['k'], c.log.last['why']), ('stopped', 'left'));
    final before = c.log.length;
    call._async.elapse(const Duration(seconds: 3));
    expect(c.log, hasLength(before));
    s.back();
    call.pass(1.2);
    expect(c.log.length, greaterThan(before));
    expect([for (final x in c.of('stopped')) x['why']], ['left', 'line']);
    expect(c.of('back'), hasLength(1));
    expect(c.of('microphone'), isEmpty); // it was closed on purpose
    // Three seconds in the pocket are no app that stood still.
    expect(c.of('beat').map((b) => b['stall']), everyElement(lessThan(50)));
  });

  call('muted, headphones, late pictures', (call, s) {
    call.headphones = true;
    call.begins();
    s.setMuted(true);
    SchedulerBinding.instance.platformDispatcher.onReportTimings!([
      for (final ms in [4, 9, 40])
        FrameTiming(
          vsyncStart: 0,
          buildStart: 0,
          buildFinish: ms * 1000,
          rasterStart: ms * 1000,
          rasterFinish: ms * 1000 + 3000,
          rasterFinishWallTime: ms * 1000 + 3000,
        ),
    ]);
    call.pass(2.1, learner: 0.3);
    final c = call.client;
    expect(c.of('headphones').single['on'], isTrue);
    final beat = c.of('beat').first;
    expect((beat['muted'], beat['frames'], beat['late']), (true, 3, 1));
    expect(beat['spoken'], greaterThan(500));
  });

  call('an error in the app is told, and goes on to whoever took it', (
    call,
    s,
  ) {
    final before = FlutterError.onError;
    final taken = <Object>[];
    FlutterError.onError = (d) => taken.add(d.exception);
    call.begins();
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: StateError('no picture'),
        context: ErrorDescription('while painting the face'),
      ),
    );
    final async = PlatformDispatcher.instance.onError!;
    final stack = StackTrace.fromString(
      '#0 List.single (dart:core)\n'
      '#1 Face.paint (package:german_tutor_mobile/widgets/face.dart:12:3)',
    );
    expect(async(ArgumentError('late'), stack), isFalse);
    call.pass(1.1);
    final [one, two] = call.client.of('error');
    expect(one['text'], contains('no picture'));
    expect(one['doing'], 'while painting the face');
    expect(two['text'], contains('late'));
    expect(two['where'], contains('widgets/face.dart:12'));
    expect(taken, hasLength(1));
    unawaited(s.stop());
    FlutterError.onError = before;
  });
}
