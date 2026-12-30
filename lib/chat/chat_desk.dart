import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/api_client.dart';
import '../places/place.dart';
import 'chat_face.dart';
import 'chat_models.dart';

/// Where the learner's message is.
enum Sending {
  /// None is on its way.
  no,

  /// It is, or its answer is coming in.
  going,

  /// It didn't get there.
  failed,

  /// It did, and the tutor's answer didn't come.
  noAnswer,
}

/// Why an answer is reported.
enum ReportReason { wrong, offensive, other }

/// The written conversation as the page has it: the phone's copy at once, the
/// backend's behind it, and the message on its way.
///
/// **Nothing a learner wrote gets lost.** A message is kept on the phone from
/// the tap on "Senden" until the backend has it with its answer (they are
/// stored there together). It is sent with one key however often that takes,
/// so it counts once: a broken line, the app closed in between, the same
/// message again gets the answer that was written for it.
class ChatDesk extends ChangeNotifier {
  ChatDesk({
    required this.host,
    required this.allowed,
    this.face,
    this.pauses = const [Duration(seconds: 1), Duration(seconds: 3)],
    this.busyPause = const Duration(seconds: 3),
    this.looks = const [
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 20),
      Duration(seconds: 30),
    ],
  }) {
    final h = host();
    final kept = ChatPageData.fromJson(h.docs?.peek(mineKey)?.json);
    // (How many messages are left may be from another day: the backend says.)
    if (kept != null && kept.tutor == h.tutor.id) data = kept.withLeft(null);
    final waiting = Unsent.fromJson(h.docs?.peek(unsentKey)?.json);
    if (waiting != null && waiting.tutor == h.tutor.id) {
      unsent = waiting;
      sending = Sending.failed;
    }
  }

  /// The app around the page, as it is now.
  final PlaceHost Function() host;

  /// Whether the learner's messages may go to OpenAI (`WritingConsent`), asked
  /// before each one goes, also one that waited: without a yes nothing is
  /// sent, whoever asks for it.
  final bool Function() allowed;
  final ChatFace? face;

  /// Before each further try of a message the line lost, and while the
  /// backend still answers another one.
  final List<Duration> pauses;
  final Duration busyPause;

  /// Before each look whether the backend is there again, for a message that
  /// [waits]; the last one again and again.
  final List<Duration> looks;

  static const mineKey = 'chat.mine';
  static const unsentKey = 'chat.unsent';
  static const draftKey = 'chat.draft';
  static const path = '/v1/me/chat';
  static const messagesPath = '/v1/me/chat/messages';

  /// The backend answers another message for at most this many [busyPause]s.
  static const _busyTries = 15;

  /// An answer takes the model some seconds; the backend gives it 45.
  static const _quiet = Duration(seconds: 60);

  /// A message from longer ago isn't sent without being asked again.
  static const _fresh = Duration(minutes: 10);

  /// Null: nothing to show yet.
  ChatPageData? data;

  /// Nothing kept, and the backend didn't answer.
  bool failed = false;

  /// The message on its way, and where it is.
  Unsent? unsent;
  Sending sending = Sending.no;

  /// It failed for want of a connection, and goes by itself once there is one.
  bool waits = false;
  int _looked = 0;

  /// The answer, as far as it is written.
  String answer = '';

  /// A message the backend didn't take (the day's are written): its text goes
  /// back into the field. The page takes it.
  String? handedBack;

  bool _gone = false;
  int _changed = 0;
  Timer? _timer;
  final _listening = <StreamSubscription<ServerEvent>>{};

  bool get dayOver => data?.left == 0;

  // ---- The page -----------------------------------------------------------------

  /// Reads the page, then sends what is still unsent, if it was written only
  /// minutes ago. When the page opens, when the app comes back to the front,
  /// and while a message [waits].
  Future<void> open() async {
    final there = await _load();
    final waiting = unsent;
    if (_gone || waiting == null || sending != Sending.failed) return;
    if (there && _arrived(waiting)) {
      _forgetUnsent();
      _tell();
    } else if (!allowed() ||
        host().now.difference(waiting.at).abs() >= _fresh) {
      waits = false;
      _tell();
    } else if (there) {
      unawaited(_send());
    } else {
      _lookLater();
    }
  }

  void _lookLater() {
    waits = true;
    _timer?.cancel();
    _timer = Timer(
      looks[min(_looked++, looks.length - 1)],
      () => unawaited(open()),
    );
    _tell();
  }

  /// Whether the backend answered.
  Future<bool> _load() async {
    final h = host(), before = _changed;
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
      final read = ChatPageData.fromJson(
        reply.notModified ? h.docs?.peek(mineKey)?.json : reply.json,
      );
      if (_gone || read == null) return false;
      // (An answer that came in meanwhile is newer than this.)
      if (_changed != before) return true;
      data = read;
      if (!reply.notModified) _keep(etag: reply.etag);
    } on ApiException {
      failed = data == null;
      _tell();
      return false;
    }
    _tell();
    return true;
  }

  /// Whether [message] is among the lines: it got there, and only its answer
  /// was lost on the way back.
  bool _arrived(Unsent message) {
    final since = message.at.subtract(const Duration(minutes: 5));
    return data!.lines.any(
      (l) => l.mine && l.text == message.text && l.at.isAfter(since),
    );
  }

  // ---- A message ----------------------------------------------------------------

  /// What the learner was writing when they left.
  String get draft => switch (host().docs?.peek(draftKey)?.json['text']) {
    final String text => text,
    _ => '',
  };

  void keepDraft(String text) {
    if (text == draft) return;
    host().docs?.write(draftKey, {'text': text}).ignore();
  }

  void send(String text) {
    if (!allowed()) return;
    if (sending != Sending.no || dayOver || text.trim().isEmpty) return;
    final h = host();
    final message = unsent = Unsent(
      text: text.trim(),
      key: _newKey(),
      at: h.now,
      tutor: h.tutor.id,
      opening: data?.opening?.key,
    );
    h.docs?.write(unsentKey, message.toJson()).ignore();
    _looked = 0;
    face?.sent(message.text);
    unawaited(_send());
  }

  /// The same message once more.
  void again() {
    if (unsent == null || sending == Sending.going || !allowed()) return;
    face?.sent(unsent!.text);
    unawaited(_send());
  }

  /// The learner changes it first: its text, for the field.
  String takeBack() {
    final text = unsent?.text ?? '';
    if (sending == Sending.going) return '';
    _forgetUnsent();
    _tell();
    return text;
  }

  void _forgetUnsent() {
    _timer?.cancel();
    unsent = null;
    sending = Sending.no;
    waits = false;
    answer = '';
    host().docs?.delete(unsentKey).ignore();
  }

  Future<void> _send([int tries = 0]) async {
    final message = unsent;
    if (message == null || _gone) return;
    _timer?.cancel();
    waits = false;
    if (!allowed()) {
      answer = '';
      sending = Sending.failed;
      return _tell();
    }
    if (tries == 0) answer = '';
    sending = Sending.going;
    _tell();
    final h = host();
    final Stream<ServerEvent> events;
    try {
      events = await h.api.stream(
        messagesPath,
        body: {'text': message.text, 'opening': ?message.opening},
        idempotencyKey: message.key,
        quiet: _quiet,
        guard: h.guard,
      );
    } on ApiException catch (e) {
      return _lost(message, tries, e);
    }
    // [done]: it is over for the message, well or not. (The corrections may
    // still come on the same line.)
    var coming = '', done = false;
    late final StreamSubscription<ServerEvent> line;
    void lost(int tries, [ApiException? error]) {
      if (done) return;
      done = true;
      _lost(message, tries, error, reached: true);
    }

    line = events.listen(
      (event) {
        switch (event.name) {
          case 'delta' when !done:
            coming += '${event.data['text'] ?? ''}';
            // (Told again from its beginning after a lost line: what is
            // already there stays.)
            if (coming.length > answer.length) {
              face?.hears(
                coming.startsWith(answer)
                    ? coming.substring(answer.length)
                    : coming,
              );
              answer = coming;
              _tell();
            }
          case 'done' when !done:
            done = _answered(message, event.data);
          case 'marks':
            _marked(event.data);
          case 'error':
            // (The backend has tried twice: now the learner decides.)
            lost(pauses.length);
        }
      },
      onError: (Object e) {
        _listening.remove(line);
        lost(tries, e is ApiException ? e : null);
      },
      onDone: () {
        _listening.remove(line);
        lost(pauses.length);
      },
      cancelOnError: true,
    );
    if (_gone) {
      unawaited(line.cancel());
    } else {
      _listening.add(line);
    }
  }

  /// The backend has both. False: it can't be read.
  bool _answered(Unsent message, Map<String, dynamic> event) {
    final mine = ChatLine.fromJson(event['message']);
    final theirs = ChatLine.fromJson(event['answer']);
    if (mine == null || theirs == null) return false;
    final page = data;
    final first = page?.opening;
    final added = [
      // His first line begins the conversation, once it is answered.
      if (first != null && first.key == message.opening && mine.seq == 1)
        ChatLine(
          conversation: mine.conversation,
          seq: 0,
          speaker: theirs.speaker,
          text: first.text,
          at: mine.at,
        ),
      mine,
      theirs,
    ];
    final ids = {for (final line in added) line.id};
    data = ChatPageData(
      tutor: message.tutor,
      lines: [
        for (final line in page?.lines ?? const <ChatLine>[])
          if (!ids.contains(line.id)) line,
        ...added,
      ],
      left: event['left'] is int ? event['left'] as int : null,
      maxChars: page?.maxChars ?? 1000,
    );
    _changed++;
    _forgetUnsent();
    _keep();
    face?.done();
    _tell();
    return true;
  }

  void _marked(Map<String, dynamic> event) {
    final id = '${event['conversation']}/${event['seq']}';
    _changeLine(id, (line) => line.having(marks: ChatLine.marksOf(event)));
  }

  /// The message or its answer didn't come through.
  void _lost(
    Unsent message,
    int tries,
    ApiException? error, {
    bool reached = false,
  }) {
    if (_gone || unsent?.key != message.key) return;
    final code = error?.statusCode;
    if (code == 429) {
      // The day's messages are written: the text isn't lost.
      handedBack = message.text;
      data = (data ?? ChatPageData(tutor: message.tutor)).withLeft(0);
      _forgetUnsent();
      _tell();
      return;
    }
    final Duration? pause = switch (code) {
      409 => tries < _busyTries ? busyPause : null,
      _ when error != null && !error.retryable => null,
      _ => tries < pauses.length ? pauses[tries] : null,
    };
    if (pause != null) {
      _timer?.cancel();
      _timer = Timer(pause, () => unawaited(_send(tries + 1)));
      return;
    }
    answer = '';
    sending = reached ? Sending.noAnswer : Sending.failed;
    face?.failed();
    if (!reached && (error?.retryable ?? false)) return _lookLater();
    _tell();
  }

  // ---- "Antwort melden" ------------------------------------------------------------

  /// Whether the backend has the report.
  Future<bool> report(ChatLine line, ReportReason reason) async {
    final h = host();
    try {
      await h.api.send(
        'POST',
        '/v1/notebook/conversations/${line.conversation}/lines/${line.seq}/report',
        body: {'reason': reason.name},
        guard: h.guard,
      );
    } on ApiException {
      return false;
    }
    _changeLine(line.id, (line) => line.having(reported: true));
    return true;
  }

  // ---- Small things ----------------------------------------------------------------

  void _changeLine(String id, ChatLine Function(ChatLine line) change) {
    final page = data;
    if (_gone || page == null) return;
    data = ChatPageData(
      tutor: page.tutor,
      lines: [
        for (final line in page.lines) line.id == id ? change(line) : line,
      ],
      opening: page.opening,
      left: page.left,
      maxChars: page.maxChars,
    );
    _changed++;
    _keep();
    _tell();
  }

  /// (A phone that can't keep it shows it all the same.)
  void _keep({String? etag}) =>
      host().docs?.write(mineKey, data!.toJson(), etag: etag).ignore();

  void _tell() {
    if (!_gone) notifyListeners();
  }

  static final _random = Random.secure();

  static String _newKey() => [
    'chat-',
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// The page closes. What is on its way goes on at the backend, and is there
  /// the next time.
  @override
  void dispose() {
    _gone = true;
    _timer?.cancel();
    for (final line in _listening) {
      unawaited(line.cancel());
    }
    super.dispose();
  }
}
