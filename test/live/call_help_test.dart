import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/call_help.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

/// "Hilfe" in a call ([CallHelp]): what it asks the backend for, and how long
/// the help stays.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HelpCall call;
  late CallHelp help;
  setUp(() {
    call = HelpCall();
    help = CallHelp(call);
  });
  tearDown(() async {
    help.dispose();
    call.dispose();
  });

  Future<void> ready() async {
    call.show(status: LiveStatus.live, tutor: 'Hallo Ana!');
    await call.says({'ready': true});
  }

  test('it is offered only once the backend says that there is some, and '
      'gone with the call', () async {
    expect(call.asked, isEmpty);
    call.show(status: LiveStatus.connecting);
    expect(call.asked, isEmpty);
    call.show(status: LiveStatus.live);
    expect(call.asked, [
      {'want': 'ready'},
    ]);
    expect(help.offered, isFalse);
    // Nothing goes out before that.
    help
      ..ask()
      ..setSlower(true)
      ..explain();
    expect(call.asked, hasLength(1));
    await call.says({'ready': true});
    expect(help.offered, isTrue);
    call.show(status: LiveStatus.offline);
    expect(help.offered, isFalse);
    // What still comes after hanging up changes nothing.
    await call.says({'ready': true});
    expect(help.offered, isFalse);
    call.show(status: LiveStatus.live);
    expect(call.asked, hasLength(2));
  });

  test('keywords first, whole answers second, then he says one', () async {
    await ready();
    help.ask();
    expect(help.stage, HelpStage.coming);
    expect(call.asked.last, {'want': 'words', 'id': 1});
    help.ask(); // (tapped twice)
    expect(call.asked, hasLength(2));
    await call.says(someHelp(1));
    expect(help.stage, HelpStage.keywords);
    expect(help.keywords, const [
      HelpText('das Wochenende', 'the weekend'),
      HelpText('ich koche'),
    ]);
    help.say(); // (not before they show)
    expect(call.asked, hasLength(2));
    help.more();
    expect(help.stage, HelpStage.answers);
    help
      ..say(1)
      ..say(7);
    expect(help.said, 1);
    expect(call.asked.skip(2), [
      {'want': 'say', 'id': 1, 'n': 1},
    ]);
  });

  test('an answer to an older question, or one it can\'t read, is left '
      'out', () async {
    await ready();
    help.ask();
    await call.says(someHelp(9));
    expect(help.stage, HelpStage.coming);
    await call.says({
      'id': 1,
      'keywords': 'x',
      'answers': [
        3,
        {'de': 4},
        {'de': ' '},
        {'de': 'Ja, gern.', 'gloss': 5},
      ],
    });
    // Without keywords: the answers at once.
    expect(help.stage, HelpStage.answers);
    expect(help.answers, const [HelpText('Ja, gern.')]);
  });

  test('nothing in it: it can be asked for again', () async {
    await ready();
    help.ask();
    await call.says({'id': 1, 'keywords': [], 'answers': []});
    expect(help.stage, HelpStage.none);
    help.ask();
    expect(call.asked.last, {'want': 'words', 'id': 2});
  });

  testWidgets('lost on the way: after a while it can be asked for again', (
    tester,
  ) async {
    call.show(status: LiveStatus.live);
    await tester.runAsync(() => call.says({'ready': true}));
    help.ask();
    await tester.pump(CallHelp.patience - const Duration(seconds: 1));
    expect(help.stage, HelpStage.coming);
    await tester.pump(const Duration(seconds: 1));
    expect(help.stage, HelpStage.none);
  });

  test('it stays while the learner reads it out, and goes when he '
      'answers', () async {
    await ready();
    call.show(student: 'Ich, äh'); // before they asked
    help.ask();
    await call.says(someHelp(1));
    call.show(tutor: 'Hallo Ana! Wie geht es dir?'); // still the same turn
    expect(help.stage, HelpStage.keywords);
    call.show(student: ''); // they begin to speak
    call.show(student: 'Am Wochenende');
    call.show(student: 'Am Wochenende koche ich.');
    expect(help.stage, HelpStage.keywords);
    call.show(tutor: 'Oh,');
    expect(help.stage, HelpStage.none);
    expect(help.offered, isTrue);
  });

  test('he says an answer for them: it stays until they have said it and he '
      'answers', () async {
    await ready();
    help.ask();
    await call.says(someHelp(1));
    help
      ..more()
      ..say();
    call.show(tutor: 'Am');
    call.show(tutor: 'Am Wochenende koche ich gern.');
    expect(help.stage, HelpStage.answers);
    help.ask(); // (opened again: the same help)
    expect(help.stage, HelpStage.answers);
    call.show(student: 'Am Wochenende koche ich gern.');
    expect(help.stage, HelpStage.answers);
    call.show(tutor: 'Super!');
    expect(help.stage, HelpStage.none);
  });

  test('a long turn of his loses its beginning, and is still the same '
      'turn', () async {
    await ready();
    final long = 'Hallo Ana! ${'Das ist ein langer Satz. ' * 6}';
    call.show(tutor: long.trim());
    help.ask();
    await call.says(someHelp(1));
    call.show(student: 'Ja');
    call.show(tutor: '… Satz. Und so weiter.');
    expect(help.stage, HelpStage.keywords);
  });

  test('opened again: the same help while he has said nothing new, else '
      'another', () async {
    await ready();
    help.ask();
    await call.says(someHelp(1));
    help.ask();
    expect(help.stage, HelpStage.keywords);
    expect(call.asked, hasLength(2));
    call.show(tutor: 'Kein Problem. Was isst du gern?');
    expect(help.stage, HelpStage.keywords); // (nothing changes by itself)
    help.ask();
    expect(help.stage, HelpStage.coming);
    expect(call.asked.last, {'want': 'words', 'id': 2});
  });

  group('what the tutor last asked stands on the sheet, which covers it', () {
    test('the question, not what came with it', () async {
      await ready();
      call
        ..turn = CallTurn.tutor
        ..show(tutor: 'Sehr schön. Und wer isst');
      expect(help.question, isEmpty); // (the question is on its way)
      call.show(tutor: 'Sehr schön. Und wer isst deinen Kuchen?');
      expect(help.question, 'Und wer isst deinen Kuchen?');
      call.show(
        tutor: 'Sehr schön. Und wer isst deinen Kuchen? Dein Sohn oder',
      );
      expect(help.question, 'Und wer isst deinen Kuchen?');
      call.show(
        tutor: 'Sehr schön. Und wer isst deinen Kuchen? Dein Sohn oder du?',
      );
      expect(help.question, 'Dein Sohn oder du?');
      call.show(tutor: 'Kommst du um 17.30 Uhr? „Wann?“ fragt nach der Zeit.');
      expect(help.question, 'Kommst du um 17.30 Uhr?');
    });

    test('without a question the last sentence', () async {
      await ready();
      expect(help.question, 'Hallo Ana!');
      call
        ..turn = CallTurn.tutor
        ..show(tutor: 'Kein Problem. Sag einfach ein Wort: „Tisch“.');
      expect(help.question, isEmpty);
      call
        ..turn = CallTurn.learner
        ..show();
      expect(help.question, 'Sag einfach ein Wort: „Tisch“.');
    });

    test('it goes with their next turn, and stays while they say an answer '
        'for the learner', () async {
      await ready();
      call.show(tutor: 'Was kochst du gern?');
      help.ask();
      await call.says(someHelp(1));
      help
        ..more()
        ..say();
      call.show(tutor: 'Am Wochenende koche ich gern.');
      expect(help.question, 'Was kochst du gern?');
      call.show(student: 'Am Wochenende koche ich gern.');
      expect(help.question, 'Was kochst du gern?');
      call
        ..turn = CallTurn.tutor
        ..show(tutor: 'Super, und');
      expect(help.question, isEmpty);
      call.show(tutor: 'Super, und mit wem?');
      expect(help.question, 'Super, und mit wem?');
      call.show(status: LiveStatus.offline, tutor: '');
      expect(help.question, isEmpty);
    });
  });

  test('slower holds for this call, and can be taken back', () async {
    await ready();
    help
      ..setSlower(true)
      ..setSlower(true)
      ..setSlower(false)
      ..setSlower(true)
      ..explain();
    expect(call.asked.skip(1), [
      {'want': 'pace', 'on': true},
      {'want': 'pace', 'on': false},
      {'want': 'pace', 'on': true},
      {'want': 'explain'},
    ]);
    call
      ..show(status: LiveStatus.offline)
      ..show(status: LiveStatus.live);
    expect(help.slower, isFalse);
  });

  test('the line broke before the backend heard of it: asked again once it '
      'is back', () async {
    call
      ..show(status: LiveStatus.live)
      ..line(broken: true)
      ..line(broken: false);
    expect(call.asked, [
      {'want': 'ready'},
      {'want': 'ready'},
    ]);
    await call.says({'ready': true});
    call
      ..line(broken: true)
      ..line(broken: false);
    expect(call.asked, hasLength(2));
    expect(help.offered, isTrue);
  });
}

Map<String, dynamic> someHelp(int id) => {
  'id': id,
  'keywords': [
    {'de': 'das Wochenende', 'gloss': 'the weekend'},
    {'de': 'ich koche', 'gloss': null},
  ],
  'answers': [
    {'de': 'Am Wochenende koche ich gern.', 'gloss': 'At weekends I cook.'},
    {'de': 'Ich schlafe lange.', 'gloss': 'I sleep late.'},
  ],
};

/// A conversation that only notes what the help asks of it.
class HelpCall extends LiveTutorSession {
  HelpCall()
    : super(
        lipSync: TutorLipSync(),
        director: ExpressionDirector(),
        accessToken: () async => null,
      );

  final asked = <Map<String, Object?>>[];
  final _said = StreamController<LiveOwn>.broadcast();

  @override
  CallTurn turn = CallTurn.learner;

  @override
  Stream<LiveOwn> get own => _said.stream;

  @override
  void sendOwn(String type, [Map<String, Object?> data = const {}]) {
    expect(type, 'call.help');
    asked.add(data);
  }

  /// The backend says [data], and it has arrived.
  Future<void> says(Map<String, dynamic> data) async {
    _said.add(LiveOwn('tutor.help', data));
    await Future<void>.delayed(Duration.zero);
  }

  void show({LiveStatus? status, String? tutor, String? student}) {
    if (status != null) this.status = status;
    if (tutor != null) tutorCaption = tutor;
    if (student != null) studentCaption = student;
    notifyListeners();
  }

  void line({required bool broken}) {
    reconnecting = broken;
    notifyListeners();
  }
}
