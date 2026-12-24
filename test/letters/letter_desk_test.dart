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
  var allowed = true;

  LetterDesk desk() {
    final d = LetterDesk(
      host: () => FakeHost(api: backend.api(), docs: docs, now: now),
      allowed: () => allowed,
      clock: () => time,
      pauses: const [Duration.zero],
      lookEvery: const Duration(milliseconds: 5),
    );
    addTearDown(d.dispose);
    return d;
  }

  setUp(() async {
    backend = LettersBackend();
    time = now;
    allowed = true;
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

  Future<LetterDesk> writing() async {
    final d = desk();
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
