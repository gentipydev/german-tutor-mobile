import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/letters/letter_desk.dart';
import 'package:german_tutor_mobile/letters/letter_models.dart';

import '../places/fake_host.dart';
import 'letters_harness.dart';

/// The letter being written and on its way: its clock, what the phone keeps,
/// and that it counts once.
void main() {
  late LettersBackend backend;
  late DocStore docs;
  late DateTime time;
  var allowed = true, signedIn = true;

  /// [left]: its page closes in the test, and it ends by itself.
  LetterDesk desk({
    List<Duration> looks = const [Duration(minutes: 1)],
    bool left = false,
  }) {
    final d = LetterDesk(
      host: () => FakeHost(
        api: backend.api(),
        docs: docs,
        now: now,
        signedIn: signedIn,
      ),
      allowed: () => allowed,
      clock: () => time,
      pauses: const [Duration.zero],
      looks: looks,
      lookEvery: const Duration(milliseconds: 5),
    );
    if (!left) addTearDown(d.dispose);
    return d;
  }

  setUp(() async {
    backend = LettersBackend();
    time = now;
    allowed = signedIn = true;
    final (db, store) = await phone();
    docs = store;
    addTearDown(db.close);
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 400 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  Future<LetterDesk> writing({
    List<Duration> looks = const [Duration(minutes: 1)],
    bool left = false,
  }) async {
    final d = desk(looks: looks, left: left);
    await d.open();
    d
      ..begin()
      ..choose('kurs')
      ..write(written);
    return d;
  }

  test('the clock goes on while the app is closed', () async {
    final first = await writing();
    first.keepNow();
    await until(
      () =>
          (docs.peek(LetterDesk.openKey)?.json['texts'] as Map?)?['kurs'] ==
          written,
    );
    time = now.add(const Duration(minutes: 12));
    final again = desk();
    expect(again.current!.text, written);
    expect(again.current!.leftAt(time), const Duration(minutes: 18));
  });

  test('once the time is over nothing more can be written', () async {
    final d = await writing();
    time = now.add(const Duration(minutes: 31));
    d.write('$written Und noch etwas.');
    expect(d.current!.text, written);
    await d.handIn();
    expect(backend.handedIn.single.$2['seconds'], 30 * 60);
  });

  test(
    'what is typed as it ends counts: the page sees it within a second',
    () async {
      final d = await writing();
      time = now.add(const Duration(minutes: 30, seconds: 1));
      d.write('$written!');
      expect(d.current!.text, '$written!');
      time = now.add(const Duration(minutes: 30, seconds: 3));
      d.write('$written!!');
      expect(d.current!.text, '$written!');
    },
  );

  test('its key is on the phone before it goes', () async {
    Object? kept;
    backend.onHandIn = () => kept = docs.peek(LetterDesk.openKey)?.json['key'];
    final d = await writing();
    await d.handIn();
    expect(kept, isNotNull);
    expect(kept, backend.handedIn.single.$1);
  });

  group('handed in without a connection', () {
    const often = [Duration(milliseconds: 2)];
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 60));

    test('it goes by itself, once, when there is one again', () async {
      final d = await writing(looks: often);
      backend.reachable = false;
      await d.handIn();
      expect((d.way, d.waits), (LetterWay.lost, true));
      final tried = backend.requests.where((r) => r.startsWith('POST')).length;
      await wait();
      expect((d.way, d.waits), (LetterWay.lost, true));
      expect(
        backend.requests.where((r) => r.startsWith('POST')),
        hasLength(tried), // (it only looks, meanwhile)
      );
      backend.reachable = true;
      await until(() => d.shown != null);
      expect(d.waits, isFalse);
      await wait();
      expect(backend.handedIn, hasLength(1));
      expect(d.shown!.status, LetterStatus.marked);
    });

    test('the page opens again without one: it waits there, too', () async {
      final first = await writing();
      backend.reachable = false;
      await first.handIn();
      final second = desk(looks: often);
      await second.open();
      expect((second.way, second.waits), (LetterWay.lost, true));
      backend.reachable = true;
      await until(() => second.shown != null);
      expect(backend.handedIn, hasLength(1));
    });

    /// Its page is closed, and this long nobody asks the backend anything.
    Future<void> quiet() async {
      final asked = backend.requests.length;
      await wait();
      expect(backend.requests, hasLength(asked));
    }

    test('its page closes: it goes all the same, once', () async {
      final d = await writing(looks: often, left: true);
      backend.reachable = false;
      await d.handIn();
      d.leave();
      await wait();
      expect(backend.handedIn, isEmpty);
      backend.reachable = true;
      await until(() => docs.peek(LetterDesk.openKey)?.json['letter'] == 'l1');
      await quiet(); // (its result is for the page to ask for)
      expect(backend.handedIn, hasLength(1));
      final again = desk();
      await again.open();
      await until(() => again.shown != null);
      expect(backend.handedIn, hasLength(1));
    });

    test('its page closes while it is being sent: the same', () async {
      final d = await writing(looks: often, left: true);
      backend.reachable = false;
      d.addListener(() {
        if (d.way == LetterWay.going) d.leave();
      });
      await d.handIn();
      expect(d.waits, isTrue);
      backend.reachable = true;
      await until(() => docs.peek(LetterDesk.openKey)?.json['letter'] == 'l1');
      await quiet();
      expect(backend.handedIn, hasLength(1));
    });

    test('the page opens again: only its own desk goes on', () async {
      final first = await writing(looks: often, left: true);
      backend.reachable = false;
      await first.handIn();
      first.leave();
      final second = desk(); // (it looks again after a minute only)
      await second.open();
      await quiet();
      backend.reachable = true;
      await quiet();
      await second.open();
      await until(() => second.shown != null);
      expect(backend.handedIn, hasLength(1));
    });

    test('without a yes, refused or signed out, nothing goes on', () async {
      for (final (how, sent) in const [('no', 0), ('402', 1), ('out', 0)]) {
        final d = await writing(looks: often, left: true);
        backend
          ..handedIn.clear()
          ..reachable = false;
        await d.handIn();
        d.leave();
        if (how == 'no') allowed = false;
        if (how == '402') backend.refusals.add(402);
        if (how == 'out') signedIn = false;
        backend.reachable = true;
        await wait();
        await quiet();
        expect(backend.handedIn, hasLength(sent), reason: how);
        // It is on the phone, whatever became of it.
        expect(
          (docs.peek(LetterDesk.openKey)?.json['texts'] as Map?)?['kurs'],
          written,
          reason: how,
        );
        allowed = signedIn = true;
        await docs.delete(LetterDesk.openKey);
      }
    });

    test('hours later, too: a letter doesn\'t get old', () async {
      final d = await writing(looks: often);
      backend.reachable = false;
      await d.handIn();
      time = now.add(const Duration(hours: 5));
      await wait();
      expect(d.waits, isTrue);
      backend.reachable = true;
      await until(() => d.shown != null);
      expect(backend.handedIn.single.$2['seconds'], 0); // (as handed in)
    });

    test('put away, or without a yes, it stays here', () async {
      final d = await writing(looks: often);
      backend.reachable = false;
      await d.handIn();
      d.drop();
      expect((d.waits, d.current), (false, null));
      d
        ..begin()
        ..choose('kurs')
        ..write(written);
      await d.handIn();
      allowed = false;
      backend.reachable = true;
      await until(() => !d.waits);
      await wait();
      expect(backend.handedIn, isEmpty);
      expect((d.way, d.current!.text), (LetterWay.lost, written));
    });

    test('one the backend refuses is not tried again', () async {
      for (final (code, way) in const [
        (402, LetterWay.noneLeft),
        (422, LetterWay.refused),
        (404, LetterWay.lost), // (switched off meanwhile)
      ]) {
        final d = await writing(looks: often);
        backend.handedIn.clear();
        backend.refusals.add(code);
        await d.handIn();
        await wait();
        expect((d.way, d.waits), (way, false), reason: '$code');
        expect(backend.handedIn, hasLength(1), reason: '$code');
        // (Back at the page: another letter may be free by now, but one the
        // backend can't take will never be taken.)
        backend.refusals.add(code);
        await d.open();
        expect(backend.handedIn, hasLength(code == 422 ? 1 : 2));
        backend.refusals.clear();
        d.drop();
        await until(() => docs.peek(LetterDesk.openKey) == null);
      }
    });
  });

  test('each task keeps its own text', () async {
    final d = await writing();
    d
      ..choose('jacke')
      ..write('Guten Tag,')
      ..choose(null)
      ..choose('kurs');
    expect(d.current!.text, written);
    expect(d.current!.texts['jacke'], 'Guten Tag,');
  });

  test('handed in, marked, and its result opens', () async {
    final d = await writing();
    time = now.add(const Duration(minutes: 20));
    await d.handIn();
    await until(() => d.shown != null);
    final (key, body) = backend.handedIn.single;
    expect(key, isNotEmpty);
    expect(body, {'task': 'kurs', 'text': written, 'seconds': 1200});
    expect(d.shown!.status, LetterStatus.marked);
    expect(d.shown!.sheet!.points, 12);
    expect(d.current, isNull);
    expect(docs.peek(LetterDesk.openKey), isNull);
    await until(() => d.data!.left == 0);
  });

  test('a lost line: it is sent again with the same key', () async {
    backend.refusals.addAll([503, 503]);
    final d = await writing();
    await d.handIn();
    expect(d.way, LetterWay.lost);
    expect(backend.handedIn, hasLength(2));

    // The app is closed and opened again: it goes by itself.
    final again = desk();
    expect(again.way, LetterWay.lost);
    await again.open();
    await until(() => again.shown != null);
    expect(backend.handedIn, hasLength(3));
    expect({for (final (key, _) in backend.handedIn) key}, hasLength(1));
  });

  test('without a yes nothing is sent, also not one that waited', () async {
    backend.refusals.addAll([503, 503]);
    final d = await writing();
    allowed = false;
    await d.handIn();
    expect(d.current!.handedIn, isFalse);
    expect(backend.handedIn, isEmpty);
    allowed = true;
    await d.handIn();
    expect(backend.handedIn, hasLength(2));
    allowed = false;
    final again = desk();
    await again.open();
    await again.send();
    expect(backend.handedIn, hasLength(2));
  });

  test('none left: the text stays on the phone', () async {
    backend.refusals.add(402);
    final d = await writing();
    await d.handIn();
    expect(d.way, LetterWay.noneLeft);
    expect(d.current!.text, written);
  });

  test('too few words are not handed in', () async {
    final d = desk();
    await d.open();
    d
      ..begin()
      ..choose('kurs')
      ..write('Hallo Frau Berger, - . 1 2 3 4 5 6');
    expect(d.longEnough, isFalse);
    await d.handIn();
    expect(backend.handedIn, isEmpty);
  });

  test('one that could not be marked is tried once more', () async {
    backend.way = ['failed'];
    final d = await writing();
    await d.handIn();
    await until(() => d.shown != null);
    expect(d.shown!.status, LetterStatus.failed);
    expect(d.shown!.again, isTrue);
    await d.again();
    await until(() => d.shown!.status == LetterStatus.marked);
    expect(backend.handedIn, hasLength(1));
  });

  test('without a connection the kept page is there', () async {
    await desk().open();
    backend.reachable = false;
    final d = desk();
    expect(d.data!.tasks, hasLength(2));
    await d.open();
    expect(d.failed, isFalse);
  });

  test('without the phone\'s store it works as well', () async {
    final d = LetterDesk(
      host: () => FakeHost(api: backend.api(), now: now),
      allowed: () => true,
      clock: () => time,
      lookEvery: const Duration(milliseconds: 5),
    );
    addTearDown(d.dispose);
    await d.open();
    d
      ..begin()
      ..choose('kurs')
      ..write(written);
    await d.handIn();
    await until(() => d.shown != null);
    expect(d.shown!.marks, hasLength(2));
  });
}
