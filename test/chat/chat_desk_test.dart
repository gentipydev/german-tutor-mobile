import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_desk.dart';
import 'package:german_tutor_mobile/chat/writing_consent.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';

import '../places/fake_host.dart';
import 'chat_harness.dart';

/// What the learner writes gets there once, or stays on the phone.
void main() {
  late ChatBackend backend;
  late AppDatabase db;
  late DocStore docs;
  late FakeHost host;
  final desks = <ChatDesk>[];
  var allowed = true;

  Future<void> wait() async {
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  setUp(() async {
    allowed = true;
    backend = ChatBackend();
    (db, docs) = await phone();
    await docs.load();
    host = FakeHost(
      features: {'chat'},
      api: backend.api(),
      docs: docs,
      now: now,
    );
  });

  tearDown(() async {
    for (final desk in desks) {
      desk.dispose();
    }
    desks.clear();
    await wait(); // (what is on its way to the phone's store)
    docs.close();
    await db.close();
  });

  Future<ChatDesk> open({
    List<Duration> looks = const [Duration(minutes: 1)],
  }) async {
    final desk = ChatDesk(
      host: () => host,
      allowed: () => allowed,
      pauses: const [Duration(milliseconds: 1)],
      busyPause: const Duration(milliseconds: 1),
      looks: looks,
    );
    desks.add(desk);
    await desk.open();
    await wait();
    return desk;
  }

  /// The app is closed.
  void close(ChatDesk desk) {
    desks.remove(desk);
    desk.dispose();
  }

  List<String> texts(ChatDesk desk) => [
    for (final line in desk.data!.lines) line.text,
  ];

  test('the answer grows as it is written, then both are kept', () async {
    final desk = await open();
    desk.send('  Hallo Nico! ');
    await wait();
    expect(desk.sending, Sending.going);
    backend.says('delta', {'text': 'Schön'});
    await wait();
    expect(desk.answer, 'Schön');
    backend.says('delta', {'text': ', dass du schreibst!'});
    await wait();
    expect(desk.answer, 'Schön, dass du schreibst!');
    expect(docs.peek(ChatDesk.unsentKey), isNotNull);
    backend.answers('Hallo Nico!', 'Schön, dass du schreibst!');
    await wait();
    // His first line begins the conversation, now that it is answered.
    expect(texts(desk), [
      hello['text'],
      'Hallo Nico!',
      'Schön, dass du schreibst!',
    ]);
    expect((desk.sending, desk.unsent, desk.answer), (Sending.no, null, ''));
    expect((desk.data!.opening, desk.data!.left), (null, 99));
    expect(docs.peek(ChatDesk.unsentKey), isNull);
    expect(backend.messages.single.$2, {
      'text': 'Hallo Nico!',
      'opening': 'middle1',
    });

    // The corrections come a moment later, and the next message needn't wait.
    desk.send('Und du?');
    await wait();
    expect(backend.messages, hasLength(2));
    expect(backend.messages.last.$2, {'text': 'Und du?'});

    // The phone has it all without a connection.
    backend.reachable = false;
    close(desk);
    final again = await open();
    expect(texts(again), hasLength(3));
  });

  test('the corrections find their message', () async {
    final desk = await open();
    const text = 'Ich fahre mit der Bus.';
    desk.send(text);
    await wait();
    backend.answers(text, 'Wohin denn?');
    backend.says('marks', {
      'conversation': 'c1',
      'seq': 1,
      'marks': [busMark(text)],
    });
    backend.ends();
    await wait();
    final mine = desk.data!.lines[1];
    expect(mine.corrections.single.correct, 'dem Bus');
    expect(desk.sending, Sending.no);
  });

  test('without a connection it stays, and goes with the same key', () async {
    final desk = await open();
    backend.reachable = false;
    desk.send('Hallo!');
    await wait();
    expect(desk.sending, Sending.failed);
    expect(desk.unsent!.text, 'Hallo!');
    expect(backend.messages, hasLength(2)); // (tried once more by itself)
    backend.reachable = true;
    desk.again();
    await wait();
    backend.answers('Hallo!', 'Na!');
    await wait();
    expect(texts(desk).last, 'Na!');
    expect(backend.messages.map((m) => m.$1).toSet(), hasLength(1));
  });

  group('written without a connection', () {
    const often = [Duration(milliseconds: 2)];

    test('it goes by itself, once, when there is one again', () async {
      final desk = await open(looks: often);
      backend.reachable = false;
      desk.send('Hallo!');
      await wait();
      await wait();
      expect((desk.sending, desk.waits), (Sending.failed, true));
      expect(backend.messages, hasLength(2)); // (it only looks, meanwhile)
      backend.reachable = true;
      await wait();
      expect((desk.sending, desk.waits), (Sending.going, false));
      backend.answers('Hallo!', 'Na!');
      await wait();
      expect(texts(desk).last, 'Na!');
      expect((desk.sending, desk.unsent), (Sending.no, null));
      await wait();
      expect(backend.messages, hasLength(3));
      expect(backend.messages.map((m) => m.$1).toSet(), hasLength(1));
    });

    test('the page opens again without one: it waits there, too', () async {
      final first = await open();
      backend.reachable = false;
      first.send('Hallo!');
      await wait();
      close(first);
      final second = await open(looks: often);
      expect((second.sending, second.waits), (Sending.failed, true));
      backend.reachable = true;
      await wait();
      expect(second.sending, Sending.going);
    });

    test('taken back, or without a yes, it stays here', () async {
      final desk = await open(looks: often);
      backend.reachable = false;
      desk.send('Hallo!');
      await wait();
      expect(desk.takeBack(), 'Hallo!');
      desk.send('Hallo Nico!');
      await wait();
      final before = backend.messages.length;
      allowed = false;
      backend.reachable = true;
      await wait();
      expect(backend.messages, hasLength(before));
      expect((desk.sending, desk.waits), (Sending.failed, false));
      expect(desk.unsent!.text, 'Hallo Nico!');
    });

    test('ten minutes later the learner decides', () async {
      final desk = await open(looks: often);
      backend.reachable = false;
      desk.send('Hallo!');
      await wait();
      final before = backend.messages.length;
      host.now = now.add(const Duration(minutes: 11));
      await wait();
      expect((desk.sending, desk.waits), (Sending.failed, false));
      backend.reachable = true;
      await wait();
      expect(backend.messages, hasLength(before));
      desk.again();
      await wait();
      expect(backend.messages, hasLength(before + 1));
    });

    test('one the backend refuses is not tried again', () async {
      final desk = await open(looks: often);
      backend.refusals.add(422);
      desk.send('Hallo!');
      await wait();
      expect((desk.sending, desk.waits), (Sending.failed, false));
      expect(backend.messages, hasLength(1));
    });
  });

  test('a line that breaks off gets the same answer again', () async {
    final desk = await open();
    desk.send('Hallo!');
    await wait();
    backend.says('delta', {'text': 'Schön, dass'});
    await wait();
    backend.breaks();
    await wait();
    // What he had written stays, and grows on.
    expect((desk.sending, desk.answer), (Sending.going, 'Schön, dass'));
    backend.says('delta', {'text': 'Schön'});
    await wait();
    expect(desk.answer, 'Schön, dass');
    backend.says('delta', {'text': ', dass du da bist!'});
    await wait();
    expect(desk.answer, 'Schön, dass du da bist!');
    backend.answers('Hallo!', 'Schön, dass du da bist!');
    await wait();
    expect(texts(desk), hasLength(3));
    expect(backend.messages.map((m) => m.$1).toSet(), hasLength(1));
  });

  test('a tutor who has no answer: the message stays, to send again', () async {
    final desk = await open();
    desk.send('Hallo!');
    await wait();
    backend
      ..says('delta', {'text': 'Schö'})
      ..says('error', {'again': true})
      ..ends();
    await wait();
    expect((desk.sending, desk.answer), (Sending.noAnswer, ''));
    expect(backend.messages, hasLength(1));
    // Or to change it first: then it is a message of its own.
    expect(desk.takeBack(), 'Hallo!');
    expect((desk.sending, desk.unsent), (Sending.no, null));
    desk.send('Hallo Nico!');
    await wait();
    expect(backend.messages.map((m) => m.$1).toSet(), hasLength(2));
  });

  test('the app is closed while he answers: it is there next time', () async {
    final first = await open();
    first.send('Hallo!');
    await wait();
    close(first);
    // Minutes later it asks for the answer, with the same key.
    host.now = now.add(const Duration(minutes: 3));
    final second = await open();
    expect(second.sending, Sending.going);
    backend.answers('Hallo!', 'Na!');
    await wait();
    expect(texts(second).last, 'Na!');
    expect(backend.messages.map((m) => m.$1).toSet(), hasLength(1));
  });

  test('one that got there is not sent again', () async {
    final first = await open();
    first.send('Hallo!');
    await wait();
    close(first);
    backend.page = {
      ...backend.page,
      'opening': null,
      'lines': [
        line(0, 'learner', 'Hallo!', at: now.add(const Duration(seconds: 1))),
        line(1, 'tutor', 'Na!', at: now.add(const Duration(seconds: 3))),
      ],
    };
    final second = await open();
    expect((second.sending, second.unsent), (Sending.no, null));
    expect(texts(second), ['Hallo!', 'Na!']);
    expect(backend.messages, hasLength(1));
  });

  test('without a yes nothing goes, whoever asks for it', () async {
    backend.reachable = false;
    final first = await open();
    first.send('Hallo!');
    await wait();
    close(first);
    backend.reachable = true;
    final before = backend.messages.length;
    allowed = false;
    final second = await open();
    expect((second.sending, second.unsent!.text), (Sending.failed, 'Hallo!'));
    second
      ..again()
      ..send('Und noch etwas!');
    await wait();
    expect(backend.messages, hasLength(before));
    expect(second.unsent!.text, 'Hallo!');
    // It is there when they say yes again.
    allowed = true;
    second.again();
    await wait();
    expect(backend.messages, hasLength(before + 1));
  });

  test('a no while the line is tried again stops it, too', () async {
    final desk = await open();
    backend.refusals.addAll([503, 503, 503]);
    desk.send('Hallo!');
    await Future<void>.delayed(Duration.zero);
    allowed = false;
    await wait();
    expect(backend.messages, hasLength(lessThanOrEqualTo(1)));
    expect(desk.sending, Sending.failed);
  });

  test('an old one waits for the learner', () async {
    backend.reachable = false;
    final first = await open();
    first.send('Hallo!');
    await wait();
    close(first);
    backend.reachable = true;
    host.now = now.add(const Duration(hours: 5));
    final before = backend.messages.length;
    final second = await open();
    expect(second.sending, Sending.failed);
    expect(backend.messages, hasLength(before));
  });

  test('once the day is written, the text goes back to the learner', () async {
    final desk = await open();
    backend.refusals.add(429);
    desk.send('Noch etwas!');
    await wait();
    expect(desk.handedBack, 'Noch etwas!');
    expect((desk.dayOver, desk.unsent), (true, null));
    desk.send('Und noch etwas!');
    expect(backend.messages, hasLength(1));
  });

  test("yesterday's end is not today's", () async {
    backend.page = {...backend.page, 'left': 0};
    final first = await open();
    expect(first.dayOver, isTrue);
    close(first);
    // The next morning, without a connection: the phone doesn't know.
    backend.reachable = false;
    final second = await open();
    expect(
      (second.data!.opening?.text, second.dayOver),
      (hello['text'], false),
    );
    close(second);
    // Unchanged at the backend: it is still so.
    backend
      ..reachable = true
      ..unchanged = true;
    expect((await open()).dayOver, isTrue);
  });

  test('while another message is being answered, it waits', () async {
    final desk = await open();
    backend.refusals.addAll([409, 409, 409]);
    desk.send('Hallo!');
    await wait();
    expect(backend.messages, hasLength(4));
    expect(desk.sending, Sending.going);
    backend.answers('Hallo!', 'Na!');
    await wait();
    expect(texts(desk).last, 'Na!');
  });

  test('another tutor has a page of their own', () async {
    final desk = await open();
    desk.send('Hallo!');
    await wait();
    backend.answers('Hallo!', 'Na!');
    await wait();
    close(desk);
    host.tutor = Tutors.emma;
    backend.reachable = false;
    final emma = await open();
    expect(emma.data, isNull);
    expect(emma.failed, isTrue);
  });

  test('an answer is reported, and stays marked', () async {
    backend.page = {
      ...backend.page,
      'lines': [line(0, 'learner', 'Hallo!'), line(1, 'tutor', 'Der Auto!')],
    };
    final desk = await open();
    backend.reportStatus = 500;
    expect(
      await desk.report(desk.data!.lines.last, ReportReason.wrong),
      isFalse,
    );
    expect(desk.data!.lines.last.reported, isFalse);
    backend.reportStatus = null;
    expect(
      await desk.report(desk.data!.lines.last, ReportReason.wrong),
      isTrue,
    );
    expect(backend.reports.last, (
      '/v1/notebook/conversations/c1/lines/1/report',
      'wrong',
    ));
    expect(desk.data!.lines.last.reported, isTrue);
  });

  group('the yes for writing', () {
    Future<void> profileSays(Object? said, {required DateTime at}) =>
        docs.write('me', {
          'preferences': {'writing_consent': said},
        }, at: at);

    test('is asked once, and goes to the profile', () async {
      expect(WritingConsent.of(host), isNull);
      await WritingConsent.say(host, given: true);
      expect(WritingConsent.of(host), isTrue);
      final patch = backend.requests.singleWhere((r) => r.method == 'PATCH');
      expect(patch.url.path, '/v1/me');
    });

    test('is known from another phone', () async {
      await profileSays({'given': true, 'version': 2}, at: now);
      expect(WritingConsent.of(host), isTrue);
    });

    test('a no holds here until a yes is said here', () async {
      await WritingConsent.say(host, given: false);
      // (The profile still has the old yes: the change is on its way.)
      await profileSays({
        'given': true,
        'version': 2,
      }, at: DateTime.now().add(const Duration(minutes: 1)));
      expect(WritingConsent.of(host), isFalse);
      await WritingConsent.say(host, given: true);
      expect(WritingConsent.of(host), isTrue);
    });

    test('a no said on another phone later holds, too', () async {
      await WritingConsent.say(host, given: true);
      await profileSays({
        'given': false,
        'version': 2,
      }, at: DateTime.now().add(const Duration(minutes: 1)));
      expect(WritingConsent.of(host), isFalse);
    });

    test('a yes to older words is asked again', () async {
      await profileSays({'given': true, 'version': 1}, at: now);
      expect(WritingConsent.of(host), isNull);
    });
  });
}
