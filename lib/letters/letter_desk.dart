import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/api_client.dart';
import '../places/place.dart';
import 'letter_models.dart';

/// Where the letter is that was handed in.
enum LetterWay {
  /// None is on its way, or it is being marked.
  fine,

  /// It is being sent.
  going,

  /// It didn't get there. It is on the phone.
  lost,

  /// No letter is left for it.
  noneLeft,

  /// The backend didn't take it as it is.
  refused,
}

/// The learner's exam letters as the page has them: the phone's copy at once,
/// the backend's behind it, and the one being written.
///
/// **Nothing a learner wrote gets lost.** What they write is on the phone from
/// the first word until the backend has the letter. It is sent with one key
/// however often that takes, so it counts once; without a connection it goes
/// by itself when there is one again, with its page open or closed. The clock is the time since "Anfangen":
/// closing the app doesn't stop it, as nothing does in the exam.
class LetterDesk extends ChangeNotifier {
  LetterDesk({
    required this.host,
    required this.allowed,
    this.clock = DateTime.now,
    this.pauses = const [Duration(seconds: 1), Duration(seconds: 3)],
    this.looks = const [
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 20),
      Duration(seconds: 30),
    ],
    this.lookEvery = const Duration(seconds: 3),
  }) {
    _alone?.dispose();
    final docs = host().docs;
    data = LettersData.fromJson(docs?.peek(mineKey)?.json);
    current = OpenLetter.fromJson(docs?.peek(openKey)?.json);
    if (current case final c? when c.handedIn && c.letter == null) {
      way = LetterWay.lost;
    }
  }

  /// The app around the page, as it is now.
  final PlaceHost Function() host;

  /// Whether what they write may go to OpenAI (`WritingConsent`), asked before
  /// a letter goes, also one that waited: without a yes nothing is sent.
  final bool Function() allowed;

  /// The time as it goes on. (The host's own is that of its last build.)
  final DateTime Function() clock;

  /// Before each further try of a letter the line lost.
  final List<Duration> pauses;

  /// Before each look whether the backend is there again, for a letter that
  /// [waits]; the last one again and again.
  final List<Duration> looks;

  /// How often a letter being marked is looked at; after two minutes less.
  final Duration lookEvery;
  static const _often = 40;

  static const mineKey = 'letters.mine';
  static const openKey = 'letters.open';
  static const oneKey = 'letters.one.';
  static const path = '/v1/me/letters';

  /// How long after the last letter typed the text is kept.
  static const _still = Duration(milliseconds: 600);

  /// The page sees within a second that the time is over. What was typed until
  /// then counts, so the letter is always what the page shows.
  static const _notice = Duration(seconds: 2);

  /// Null: nothing to show yet.
  LettersData? data;

  /// Nothing kept, and the backend didn't answer.
  bool failed = false;

  /// The letter being written, or on its way.
  OpenLetter? current;
  LetterWay way = LetterWay.fine;

  /// It is [LetterWay.lost] for want of a connection, and goes by itself once
  /// there is one.
  bool waits = false;
  int _looked = 0;

  /// The letter whose result is open.
  Letter? shown;

  /// What they tapped on last (a letter of the list, "Nochmal versuchen")
  /// didn't get through to the backend.
  bool unreached = false;

  bool _gone = false;
  Timer? _keeping, _waiting, _looking;

  static final _word = RegExp(r'\p{L}', unicode: true);

  /// How many words are in [text], as the backend counts them.
  static int wordsIn(String text) =>
      text.split(RegExp(r'\s+')).where(_word.hasMatch).length;

  /// Being marked, as far as the phone knows.
  bool get marking =>
      (current?.letter != null) || (shown?.status.onItsWay ?? false);

  // ---- The page -----------------------------------------------------------------

  /// Reads the page, then goes on with a letter that was handed in: when the
  /// page opens, when the app comes back to the front, and while it [waits].
  Future<void> open() async {
    final there = await load();
    final c = current;
    if (_gone || c == null || !c.handedIn) return;
    if (c.letter case final id?) return _look(id);
    if (way == LetterWay.going || way == LetterWay.refused) return;
    if (!allowed()) {
      waits = false;
      _tell();
    } else if (there) {
      await send();
    } else {
      _lookLater();
    }
  }

  void _lookLater() {
    if (_gone) return;
    // (Signed out, or somebody else is signed in: it isn't theirs to send.)
    if (_alone == this && !host().guard()) return dispose();
    waits = true;
    _waiting?.cancel();
    _waiting = Timer(
      looks[min(_looked++, looks.length - 1)],
      () => unawaited(open()),
    );
    _tell();
  }

  void _stopWaiting() {
    _waiting?.cancel();
    waits = false;
  }

  /// Whether the backend answered.
  Future<bool> load() async {
    final h = host();
    if (failed) {
      failed = false;
      _tell();
    }
    try {
      final reply = await h.api.get(
        path,
        etag: data == null ? null : h.docs?.peek(mineKey)?.etag,
        guard: h.guard,
      );
      if (LettersData.fromJson(reply.json) case final read?) {
        data = read;
        await h.docs?.write(mineKey, reply.json!, etag: reply.etag);
      }
    } on ApiException {
      failed = data == null;
      _tell();
      return false;
    }
    _tell();
    return true;
  }

  // ---- Writing --------------------------------------------------------------------

  /// The clock starts, with the two tasks of now.
  void begin() {
    final d = data;
    if (d == null || d.left <= 0 || d.tasks.isEmpty || current != null) return;
    way = LetterWay.fine;
    _set(OpenLetter(tasks: d.tasks, startedAt: clock(), minutes: d.minutes));
  }

  /// Null: back to both tasks. What was written to each stays.
  void choose(String? task) {
    if (current case final c? when !c.handedIn) {
      _set(c.having(task: task, noTask: task == null));
    }
  }

  void write(String text) {
    final c = current;
    final task = c?.task;
    if (c == null || task == null || c.handedIn || c.text == text) return;
    if (c.leftAt(clock().subtract(_notice)) == Duration.zero) return;
    current = c.having(texts: {...c.texts, task: text});
    _tell();
    _keeping?.cancel();
    _keeping = Timer(_still, keepNow);
  }

  /// Keeps the text on the phone now (the app goes into the background).
  void keepNow() {
    _keeping?.cancel();
    _keeping = null;
    if (current case final c?) _keep(c);
  }

  /// The letter is put away. It wasn't handed in, so it costs nothing.
  void drop() {
    _stopWaiting();
    way = LetterWay.fine;
    _set(null);
  }

  // ---- Handing it in --------------------------------------------------------------

  Future<void> handIn() async {
    final c = current;
    if (c == null || c.handedIn || !allowed() || !longEnough) return;
    final used = c.usedAt(clock()).inSeconds;
    _looked = 0;
    _set(c.having(key: _newKey(), seconds: min(used, c.minutes * 60)));
    // (Its key is on the phone before it goes: with another it counted twice.)
    await _kept;
    await send();
  }

  bool get longEnough => switch (current) {
    final c? => wordsIn(c.text) >= (data?.minWords ?? 10),
    null => false,
  };

  /// How long a letter can be. The page takes no more.
  int get mostChars => data?.maxChars ?? 3000;

  /// Sends the letter that was handed in, with its one key.
  Future<void> send() async {
    final c = current;
    if (c == null || !c.handedIn || c.letter != null) return;
    if (way == LetterWay.going || !allowed()) return;
    _stopWaiting();
    way = LetterWay.going;
    _tell();
    for (var tried = 0; ; tried++) {
      final h = host();
      try {
        final reply = await h.api.send(
          'POST',
          path,
          body: {
            'task': c.task,
            'text': c.text.trim(),
            'seconds': c.seconds ?? 0,
          },
          idempotencyKey: c.key,
          guard: h.guard,
        );
        final id = reply.json?['id'];
        if (_gone && id is! String) return;
        if (id is String) {
          way = LetterWay.fine;
          // (Also when the page has closed meanwhile: the phone keeps it.)
          _set(current?.having(letter: id));
          await _look(id);
          return;
        }
        way = LetterWay.lost;
      } on ApiException catch (e) {
        if (!_gone && e.retryable && tried < pauses.length) {
          await Future<void>.delayed(pauses[tried]);
          if (!_gone) continue;
        }
        way = switch (e.statusCode) {
          402 => LetterWay.noneLeft,
          422 => LetterWay.refused,
          _ => LetterWay.lost,
        };
        if (way == LetterWay.lost && e.retryable) return _lookLater();
      }
      break;
    }
    _tell();
  }

  // ---- The results ----------------------------------------------------------------

  /// Opens the letter [id] of the list: as kept, then as the backend has it.
  Future<void> show(String id) async {
    unreached = false;
    shown = Letter.fromJson(host().docs?.peek('$oneKey$id')?.json);
    _tell();
    await _look(id);
  }

  void closeLetter() {
    _looking?.cancel();
    unreached = false;
    shown = null;
    _tell();
  }

  /// One that couldn't be marked, once more.
  Future<void> again() async {
    final letter = shown, h = host();
    if (letter == null || !letter.again) return;
    unreached = false;
    _tell();
    try {
      await h.api.send('POST', '$path/${letter.id}/again', guard: h.guard);
      if (!_gone) await _look(letter.id);
    } on ApiException {
      unreached = true;
      _tell();
    }
  }

  /// Reads the letter [id], again and again while it is being marked.
  Future<void> _look(String id, {int looked = 0}) async {
    _looking?.cancel();
    if (_gone) return;
    final h = host(), key = '$oneKey$id';
    Letter? letter;
    try {
      final reply = await h.api.get(
        '$path/$id',
        etag: h.docs?.peek(key)?.etag,
        guard: h.guard,
      );
      final json = reply.notModified ? h.docs?.peek(key)?.json : reply.json;
      letter = Letter.fromJson(json);
      if (letter != null && !letter.status.onItsWay && !reply.notModified) {
        await h.docs?.write(key, json!, etag: reply.etag);
      }
    } on ApiException catch (e) {
      if (e.kind == ApiFailure.notFound) {
        // (It is somebody else's, or gone: there is nothing to wait for.)
        if (current?.letter == id) _set(null);
        if (shown?.id == id) closeLetter();
        return;
      }
    }
    if (_gone) return;
    final mine = current?.letter == id;
    if (letter == null && !mine && shown?.id != id) {
      // (Tapped in the list, and nothing of it is here: once is enough.)
      unreached = true;
      _tell();
      return;
    }
    if (letter != null && !letter.status.onItsWay) {
      shown = letter;
      if (mine) {
        _set(null);
      } else {
        _tell();
      }
      await load();
      return;
    }
    if (letter != null && !mine) {
      shown = letter;
      _tell();
    }
    _looking = Timer(
      looked < _often ? lookEvery : lookEvery * 5,
      () => unawaited(_look(id, looked: looked + 1)),
    );
  }

  // ----

  void _set(OpenLetter? next) {
    _keeping?.cancel();
    current = next;
    _keep(next);
    _tell();
  }

  /// The phone's copy, one change after the other: one that is slow never
  /// brings back a letter that was put away after it.
  void _keep(OpenLetter? letter) {
    final docs = host().docs;
    if (docs == null) return;
    _kept = _kept.then((_) async {
      try {
        letter == null
            ? await docs.delete(openKey)
            : await docs.write(openKey, letter.toJson());
      } catch (_) {
        // (The phone's store is closing: they have signed out.)
      }
    });
  }

  Future<void> _kept = Future.value();

  void _tell() {
    if (_gone) return;
    if (_alone == this && !_onItsWay) return dispose();
    notifyListeners();
  }

  static final _random = Random.secure();

  static String _newKey() => [
    'letter-',
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// The desk whose page has closed while its letter was still on its way.
  static LetterDesk? _alone;

  /// Handed in, and neither arrived nor refused.
  bool get _onItsWay {
    final c = current;
    return c != null &&
        c.handedIn &&
        c.letter == null &&
        (waits || way == LetterWay.going);
  }

  /// The page closes. A letter on its way goes on without it ("Sprechi
  /// versucht es weiter"): the desk stays until the letter has arrived, or
  /// until the page opens again, with a new desk and what the phone has kept.
  void leave() {
    if (_onItsWay) {
      _alone = this;
    } else {
      dispose();
    }
  }

  @override
  void dispose() {
    if (_alone == this) _alone = null;
    if (_keeping != null) keepNow();
    _gone = true;
    _waiting?.cancel();
    _looking?.cancel();
    super.dispose();
  }
}
