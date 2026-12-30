import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

const _rate = 24000;

class _Client extends GptLiveClient {
  _Client() : super(token: 'token');

  final _events = StreamController<LiveEvent>.broadcast(sync: true);
  int stops = 0;

  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  Future<void> connect() async {}
  @override
  void appendAudio(Uint8List pcm) {}
  @override
  void setMuted(bool muted) {}
  @override
  void interrupt() => stops++;
  @override
  Future<void> dispose() async => _events.close();

  void emit(LiveEvent event) => _events.add(event);
}

/// Plays what it got in real time, [late] behind it.
class _Playback extends VoicePlayback {
  _Playback(this._now);

  static const late = 0.3;
  final double Function() _now;
  int _in = 0, _from = 0;

  @override
  Future<void> init() async {}
  @override
  void add(Uint8List bytes) => _in += bytes.length ~/ 2;
  @override
  int get received => _in;
  @override
  int get position =>
      math.max(_from, math.min(_in, ((_now() - late) * _rate).round()));
  @override
  int get backlog => _in - position;
  @override
  Future<void> flush() async => _from = _in;
  @override
  Future<void> dispose() async {}
}

/// A call with a tutor whose stream arrives in real time, words with it, and
/// a learner in front of the microphone, on a clock that jumps.
class _Call {
  _Call(this._async) {
    session = LiveTutorSession(
      lipSync: TutorLipSync(),
      director: ExpressionDirector(clock: () => _async.elapsed),
      accessToken: () async => 'token',
      openMic: () async => _mic.stream,
      headphones: () async => false,
      client: ({required token, tutor, topic}) => client,
      playback: () => _Playback(_seconds),
      stopwatch: () => _async.getClock(DateTime(2026)).stopwatch(),
    );
    unawaited(session.start());
    _async.flushMicrotasks();
    client.emit(const LiveStarted('s1'));
  }

  final FakeAsync _async;
  final _mic = StreamController<Uint8List>(sync: true);
  final client = _Client();
  late final LiveTutorSession session;
  int _piece = 0;

  double _seconds() => _async.elapsed.inMicroseconds / 1e6;

  /// A tenth of a second of someone's voice, never as loud as the one before.
  Uint8List _sound(double loud) {
    final share = const [1.0, 0.5, 0.8, 0.3][_piece++ % 4];
    final out = ByteData(_rate ~/ 10 * 2);
    for (var i = 0; i < _rate ~/ 10; i++) {
      final v = loud * share * math.sin(2 * math.pi * 200 * i / _rate);
      out.setInt16(i * 2, (v * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  void pass(double seconds, {bool tutor = false, bool learner = false}) {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      client.emit(LiveAudio(_sound(tutor ? 0.3 : 0)));
      _mic.add(_sound(learner ? 0.3 : 0.0005));
      _async.elapse(const Duration(milliseconds: 100));
    }
  }

  /// The tutor says [text], a word each 0.3 s.
  void tutor(String text) {
    for (final word in _words(text)) {
      client.emit(LiveTutorText(word));
      pass(0.3, tutor: true);
    }
  }

  /// The learner says [text]: the words come once they have.
  void learner(String text) {
    final words = _words(text);
    pass(0.3 * words.length, learner: true);
    pass(0.4);
    words.forEach(heard);
  }

  void heard(String words) => client.emit(LiveStudentText(words));

  /// As GPT-Live sends them: every word with the space before it.
  static List<String> _words(String text) => [
    for (final w in text.trim().split(' ')) ' $w',
  ];
}

void main() {
  setUp(
    () => dotenv.loadFromString(
      envString: 'BACKEND_URL=ws://x\nECHO_GUARD=false',
    ),
  );
  tearDown(dotenv.clean);

  void call(String name, void Function(_Call call, LiveTutorSession s) body) =>
      test(
        name,
        () => fakeAsync((async) {
          final call = _Call(async);
          body(call, call.session);
          unawaited(call.session.stop());
          async.elapse(const Duration(seconds: 1));
          call.session.dispose();
          async.flushMicrotasks();
        }),
      );

  call('a pause in the learner\'s sentence keeps their words', (call, s) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1.5)
      ..learner('Heute gehe ich')
      ..pass(1)
      ..learner(' mit meiner Schwester')
      ..pass(1)
      ..learner(' ins Kino.');
    expect(s.studentCaption, 'Heute gehe ich mit meiner Schwester ins Kino.');
    expect(s.tutorCaption, 'Was machst du heute?');
    expect(s.learnerSaidLast, isTrue);
  });

  call('their last turn stays until the first word of the next', (call, s) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe ins Kino.')
      ..pass(1)
      ..tutor('Schön! Was siehst du?')
      ..pass(1);
    expect(s.studentCaption, 'Ich gehe ins Kino.');
    expect(s.learnerSaidLast, isFalse);
    call.pass(1, learner: true);
    expect(s.studentCaption, 'Ich gehe ins Kino.');
    call.heard('Einen');
    expect(s.studentCaption, 'Einen');
    expect(s.learnerSaidLast, isTrue);
    call.heard(' Krimi.');
    expect(s.studentCaption, 'Einen Krimi.');
  });

  call('words that come late are of the turn before', (call, s) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe ins')
      ..tutor('Ja, das')
      ..pass(0.3, tutor: true)
      ..heard(' Kino.');
    expect(s.studentCaption, 'Ich gehe ins Kino.');
    expect(s.tutorCaption, 'Ja, das');
    call
      ..tutor(' ist schön.')
      ..pass(0.4);
    expect(s.tutorCaption, 'Ja, das ist schön.');
    expect(s.learnerSaidLast, isFalse);
  });

  call('a voice too soft for the microphone\'s own ear, too, begins anew', (
    call,
    s,
  ) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..heard('Nichts.')
      ..pass(1)
      ..tutor('Gar nichts? Das glaube ich dir nicht.')
      ..pass(1)
      ..heard('Doch!');
    expect(s.studentCaption, 'Doch!');
  });

  call('a pause of the tutor\'s keeps their words, an answer to the learner '
      'replaces them', (call, s) {
    call
      ..tutor('Das ist gut.')
      ..pass(1.5)
      ..tutor(' Und was machst du morgen?')
      ..pass(1);
    expect(s.tutorCaption, 'Das ist gut. Und was machst du morgen?');
    call
      ..learner('Morgen arbeite ich.')
      ..pass(1);
    expect(s.tutorCaption, 'Das ist gut. Und was machst du morgen?');
    call
      ..tutor('Den ganzen Tag?')
      ..pass(0.4);
    expect(s.tutorCaption, 'Den ganzen Tag?');
  });

  call('a long answer is there from its first word to its last', (call, s) {
    final long = [for (var i = 0; i < 40; i++) 'Das ist Satz ${i + 1}.']
        .join(' ');
    call
      ..tutor(long)
      ..pass(0.4);
    expect(long.length, greaterThan(600));
    expect(s.tutorCaption, long);
  });

  call('someone who never stops loses the beginning, and the cut shows', (
    call,
    s,
  ) {
    final words = [for (var i = 0; i < 400; i++) 'Wort$i'];
    var cuts = 0, before = '';
    s.addListener(() {
      final now = s.tutorCaption;
      if (before.isNotEmpty && !now.startsWith(before)) cuts++;
      before = now;
    });
    call
      ..tutor(words.join(' '))
      ..pass(0.4);
    expect(s.tutorCaption, startsWith('… Wort'));
    expect(s.tutorCaption, endsWith(' Wort398 Wort399'));
    expect(s.tutorCaption.length, inInclusiveRange(900, 1500));
    expect(cuts, lessThan(6));
  });

  call('a learner who speaks into his sentence doesn\'t cut it', (call, s) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe ins Kino.')
      ..pass(1)
      ..tutor('Danke. Sagst du noch einmal den')
      ..pass(0.5, learner: true); // a gap in his voice: their turn
    expect(s.turn, CallTurn.learner);
    call
      ..heard(' Du')
      ..client.emit(const LiveTutorText(' Satz?'))
      ..pass(0.6, tutor: true, learner: true);
    expect(s.tutorCaption, 'Danke. Sagst du noch einmal den Satz?');
    expect(s.studentCaption, 'Du');
    call
      ..learner('sagst das zu schnell.')
      ..pass(1)
      ..tutor('Gern, noch einmal.')
      ..pass(0.4);
    expect(s.tutorCaption, 'Gern, noch einmal.');
    expect(s.studentCaption, 'Du sagst das zu schnell.');
  });

  call('the rest of a word belongs to it, whoever has spoken in between', (
    call,
    s,
  ) {
    call
      ..tutor('War er gut?')
      ..pass(1)
      ..learner('Ja, sehr. Danke, tsch')
      ..client.emit(const LiveTutorText(' Tsch'))
      ..pass(0.4) // his first word shows, and isn't heard yet
      ..heard('üss')
      ..client.emit(const LiveTutorText('üss,'))
      ..tutor('bis morgen.')
      ..pass(0.4);
    expect(s.tutorCaption, 'Tschüss, bis morgen.');
    expect(s.studentCaption, 'Ja, sehr. Danke, tschüss');
    // A noise of the learner's, and then only their full stop.
    call
      ..pass(1)
      ..learner('Bis morgen')
      ..client.emit(const LiveTutorText(' Schön,'))
      ..pass(0.4, tutor: true)
      ..pass(0.3, learner: true)
      ..heard('.');
    expect(s.studentCaption, 'Bis morgen.');
  });

  call('the last words of a turn that come once he answers aren\'t new', (
    call,
    s,
  ) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe ins')
      ..client.emit(const LiveTutorText(' Oh.'))
      ..pass(0.4) // it shows, and isn't heard yet
      ..heard(' Kino.');
    expect(s.learnerSaidLast, isFalse);
    call
      ..tutor('Das ist schön.')
      ..pass(0.4);
    expect(s.tutorCaption, 'Oh. Das ist schön.');
    expect(s.studentCaption, 'Ich gehe ins Kino.');
  });

  call('a word or two of his into their pause doesn\'t end their sentence', (
    call,
    s,
  ) {
    call
      ..tutor('Wo arbeitest du?')
      ..pass(1)
      ..learner('Ich')
      ..pass(2.5)
      ..tutor('Sehr gut,')
      ..pass(1)
      ..learner('arbeite im Büro.');
    expect(s.studentCaption, 'Ich arbeite im Büro.');
    call
      ..pass(1)
      ..tutor('Genau.')
      ..pass(1)
      ..learner('Und du?');
    expect(s.studentCaption, 'Und du?');
  });

  call('one space between two words, and no sign before the first', (call, s) {
    call
      ..heard(', Ich')
      ..heard(' wohne ')
      ..heard('  in')
      ..heard(' Köln.');
    expect(s.studentCaption, 'Ich wohne in Köln.');
  });

  call('after an interruption, only words that were heard are there', (
    call,
    s,
  ) {
    call
      ..tutor('Ich erzähle dir')
      ..pass(0.1, tutor: true)
      ..client.emit(const LiveTutorText(' von'))
      ..client.emit(const LiveTutorText(' Berlin'));
    unawaited(s.interrupt());
    call.pass(0.5, tutor: true); // what was on its way is dropped
    call.client.emit(const LiveTutorText(' und Wien'));
    expect(s.tutorCaption, 'Ich erzähle dir');
    expect(s.turn, CallTurn.learner);
    expect(call.client.stops, 1);
    call
      ..pass(1)
      ..tutor('Ja? Sag es mir.')
      ..pass(0.4);
    expect(s.tutorCaption, 'Ja? Sag es mir.');
  });

  call('a tap in the tutor\'s pause stops them, too', (call, s) {
    call
      ..tutor('Ich gehe heute')
      ..pass(1);
    expect(s.tutorSpeaking, isFalse);
    expect(s.turn, CallTurn.tutor);
    unawaited(s.interrupt());
    call.pass(0.1);
    expect(call.client.stops, 1);
    expect(s.turn, CallTurn.learner);
  });

  call('a stopped tutor isn\'t heard again by the rest of a sound', (call, s) {
    // (Pieces of any length: the last one ends in the middle of a frame.)
    final piece = Uint8List.sublistView(call._sound(0.3), 0, 96);
    call
      ..tutor('Ich gehe heute')
      ..client.emit(LiveAudio(piece));
    unawaited(s.interrupt());
    final turns = <CallTurn>{};
    for (var i = 0; i < 30; i++) {
      call.pass(0.1);
      turns.add(s.turn);
    }
    expect(turns, {CallTurn.learner});
  });

  call('nor by the rest of a sentence, after a pause in it', (call, s) {
    call
      ..tutor('Gut. Magst du')
      ..session.interrupt()
      ..pass(0.9)
      ..tutor(' einen kurzen')
      ..pass(0.8)
      ..pass(0.7, tutor: true);
    expect(s.tutorCaption, isNot(contains('einen')));
    expect(s.turn, CallTurn.learner);
    call.pass(0.8);
    expect(s.turn, CallTurn.learner);
    // Nothing for a second: what comes now is something new.
    call
      ..pass(0.4)
      ..tutor('Ja, bitte?')
      ..pass(0.3);
    expect(s.tutorCaption, 'Ja, bitte?');
    expect(s.turn, CallTurn.tutor);
  });

  call('an answer long after the tap is heard, once they have spoken', (
    call,
    s,
  ) {
    call
      ..tutor('Magst du jetzt')
      ..session.interrupt()
      ..pass(0.3, tutor: true)
      ..pass(3)
      ..learner('Tom geht gern ins Kino.')
      ..pass(7);
    expect(s.turn, CallTurn.thinking);
    // (The backend has reminded them to answer.)
    call
      ..tutor('Schön! Und du?')
      ..pass(0.3);
    expect(s.tutorCaption, 'Schön! Und du?');
    expect(s.turn, CallTurn.tutor);
    expect(s.tutorSpeaking, isTrue);
  });

  call('a quotation mark left open is closed once they answer', (call, s) {
    // OpenAI's words of a learner end with „süß: the other half never comes.
    call
      ..tutor('Das ist süß.')
      ..pass(1.5)
      ..learner('Was bedeutet „süß');
    expect(s.studentCaption, 'Was bedeutet „süß');
    call
      ..tutor('Süß heißt sweet.')
      ..pass(0.3);
    expect(s.studentCaption, 'Was bedeutet „süß“');
    call
      ..pass(1.5)
      ..learner('Heißt das „Ofen? Oder „Herd“?')
      ..tutor('Beides ist richtig.')
      ..pass(0.3);
    expect(s.studentCaption, 'Heißt das „Ofen? Oder „Herd“?'); // closed later
    call
      ..pass(1.5)
      ..learner('Und was ist „ein Backofen?')
      ..tutor('Das ist ein Ofen.')
      ..pass(0.3);
    expect(s.studentCaption, 'Und was ist „ein Backofen“?');
  });

  call('how often the learner has spoken', (call, s) {
    expect(s.learnerLines, 0);
    call
      ..tutor('Hallo! Wie geht es dir?')
      ..pass(1)
      ..learner('Gut, danke. Und dir?');
    expect(s.learnerLines, 1);
    call
      ..tutor('Auch gut. Was machst du?')
      ..pass(1)
      ..learner('Ich lerne Deutsch.');
    expect(s.learnerLines, 2);
    // A full stop that comes late is no sentence of its own.
    call
      ..tutor('Sehr schön! Und warum?')
      ..pass(3)
      ..learner(' .');
    expect((s.learnerLines, s.studentCaption), (2, ''));
    call.learner(' Für die Arbeit');
    expect((s.learnerLines, s.studentCaption), (3, 'Für die Arbeit'));
  });

  call('nobody to stop in the learner\'s own turn', (call, s) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1.5);
    unawaited(s.interrupt());
    call.pass(0.1);
    expect(call.client.stops, 0);
  });

  call('whose turn it is', (call, s) {
    final turns = [s.turn];
    s.addListener(() {
      if (turns.last != s.turn) turns.add(s.turn);
    });
    call
      ..pass(1)
      ..tutor('Hallo! Schön, dass du da bist.')
      ..pass(1)
      ..tutor(' Was machst du heute?')
      ..pass(1.5)
      ..learner('Ich gehe')
      ..pass(0.5)
      ..learner(' ins Kino.')
      ..pass(1.5)
      ..tutor('Schön!');
    expect(turns, [
      CallTurn.thinking,
      CallTurn.tutor,
      CallTurn.learner,
      CallTurn.thinking,
      CallTurn.tutor,
    ]);
  });

  call('a pause of the tutor\'s that is nearly over is no turn of the '
      'learner\'s', (call, s) {
    final turns = <CallTurn>{};
    call.tutor('Bist du fertig?');
    s.addListener(() => turns.add(s.turn));
    call
      ..pass(0.7)
      ..pass(1, tutor: true); // (its words come late)
    expect(turns, {CallTurn.tutor});
    call.pass(1);
    expect(s.turn, CallTurn.learner);
  });

  call('the learner\'s old words make way for the page\'s, once they say '
      'nothing', (call, s) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe ins Kino.')
      ..pass(1)
      ..tutor('Schön! Was siehst du?')
      ..pass(6);
    expect(s.learnerWaits, isFalse);
    expect(s.studentCaption, 'Ich gehe ins Kino.');
    call.pass(1.5);
    expect(s.learnerWaits, isTrue);
    expect(s.studentCaption, isEmpty);
    call.learner('Einen Krimi.');
    expect(s.learnerWaits, isFalse);
    expect(s.studentCaption, 'Einen Krimi.');
  });

  call('a microphone that was off: their words are there again, and stay', (
    call,
    s,
  ) {
    call
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe ins Kino.')
      ..pass(1)
      ..tutor('Schön! Was siehst du?')
      ..pass(2)
      ..session.setMuted(true)
      ..pass(9)
      ..session.setMuted(false)
      ..pass(5.8);
    expect(s.learnerWaits, isFalse);
    expect(s.studentCaption, 'Ich gehe ins Kino.');
    call.pass(0.4);
    expect(s.learnerWaits, isTrue);
  });

  call('a microphone that is off gives nobody the turn', (call, s) {
    call
      ..tutor('Was machst')
      ..session.setMuted(true)
      ..pass(0.6, learner: true);
    expect(s.turn, CallTurn.tutor);
  });

  call('a call that is ending asks for nothing more', (call, s) {
    call
      ..tutor('Bis morgen!')
      ..client.emit(const LiveCallEnd('time'));
    call.pass(2);
    expect(s.turn, isNot(CallTurn.learner));
  });
}
