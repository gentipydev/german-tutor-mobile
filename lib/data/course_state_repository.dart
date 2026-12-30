import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../grammar/grammar_learner.dart';
import '../grammar/practice.dart';
import '../grammar/rule_memory.dart';
import '../grammar/rule_practice.dart';
import '../notebook/notebook_models.dart';
import '../review/review_scheduler.dart' show Recall;
import 'app_data.dart';
import 'doc_store.dart';
import 'outbox.dart';

/// A card the learner has: its state as the phone last wrote it, and when.
@immutable
class KeptCard {
  const KeptCard(this.state, this.at);

  final Map<String, dynamic> state;
  final DateTime at;

  Map<String, dynamic> toJson() => {'state': state, 'at': at.toIso8601String()};

  static KeptCard? fromJson(Object? json) {
    if (json is! Map) return null;
    final state = json['state'], at = DateTime.tryParse('${json['at']}');
    if (state is! Map || at == null) return null;
    return KeptCard(Map<String, dynamic>.from(state), at);
  }
}

/// One day of practice: seconds on the course's pages (counted on the
/// phone) and live seconds (as the allowance said after a call).
@immutable
class PracticeDay {
  const PracticeDay({this.seconds = 0, this.live = 0});

  final int seconds, live;

  int get total => seconds + live;

  /// The calendar day of [at], as the days are kept ("2026-12-17").
  static String nameOf(DateTime at) {
    final l = at.toLocal();
    String two(int n) => '$n'.padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)}';
  }

  Map<String, dynamic> toJson() => {'s': seconds, 'l': live};

  static PracticeDay fromJson(Object? json) => json is Map
      ? PracticeDay(
          seconds: (json['s'] as num?)?.toInt() ?? 0,
          live: (json['l'] as num?)?.toInt() ?? 0,
        )
      : const PracticeDay();

  PracticeDay merge(PracticeDay other) => PracticeDay(
    seconds: math.max(seconds, other.seconds),
    live: math.max(live, other.live),
  );
}

/// A word of the notebook the review may ask about: one the tutor taught,
/// or the learner asked about (`GET /v1/me/course`'s `words`).
@immutable
class NotebookReviewWord {
  const NotebookReviewWord({
    required this.id,
    required this.lemma,
    required this.pos,
    this.article,
    this.gloss,
  });

  static NotebookReviewWord? fromJson(Object? json) {
    if (json is! Map || json['id'] is! num || json['lemma'] is! String) {
      return null;
    }
    final article = json['article'];
    return NotebookReviewWord(
      id: (json['id'] as num).toInt(),
      lemma: json['lemma'] as String,
      pos: '${json['pos'] ?? 'other'}',
      article: const {'der', 'die', 'das'}.contains(article)
          ? article as String
          : null,
      gloss: json['gloss'] is String && (json['gloss'] as String).isNotEmpty
          ? json['gloss'] as String
          : null,
    );
  }

  final int id;
  final String lemma, pos;
  final String? article, gloss;

  String get full => article == null ? lemma : '$article $lemma';
}

/// What the course keeps of a learner beyond the topics (the course, phase
/// 4): the review's cards and the grammar cards' "geübt" marks, their days
/// of practice, and from the backend the notebook's words and patterns to
/// review. Shown from the phone at once, refreshed behind
/// (`GET /v1/me/course`, with its ETag), written on the phone first and sent
/// through the outbox (`course.cards`: the latest edit of a card wins;
/// `course.day`: a day's count only grows). Wiped with the learner.
///
/// Its own documents: `course.mine` (the backend's answer), `course.cards`
/// and `course.days` (the phone's, folded with the backend's: a card's later
/// edit, a day's greater count).
class CourseStateRepository extends ChangeNotifier implements GrammarLearner {
  CourseStateRepository(this._data, this.owner, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppData _data;

  /// Whose: never another's.
  final String owner;
  final DateTime Function() _clock;

  static const path = '/v1/me/course';
  static const cardsPath = '/v1/me/course/cards';
  static const daysPath = '/v1/me/course/days';
  static const mineKey = 'course.mine';
  static const cardsKey = 'course.cards';
  static const daysKey = 'course.days';

  /// What goes in one request (the backend takes 300).
  static const batch = 200;

  final _cards = <String, KeptCard>{};
  final _days = <String, PracticeDay>{};

  /// The cards kept here and not handed to the outbox yet.
  final _unsent = <String>{};
  var _words = const <NotebookReviewWord>[];
  var _patterns = const <PracticePattern>[];
  Future<void>? _warming;
  bool _disposed = false, _read = false, _warmed = false;

  DocStore? get _docs => _data.docsFor(owner);
  bool _guard() => _data.currentUser() == owner && _data.owner == owner;

  /// The learner's cards, by key.
  Map<String, KeptCard> get cards => Map.unmodifiable(_cards);

  /// Their days of practice, by day ("2026-12-17", their own calendar).
  Map<String, PracticeDay> get days => Map.unmodifiable(_days);

  /// The notebook's words to review, newest first.
  List<NotebookReviewWord> get words => _words;

  /// The patterns being practised or getting better (as Üben has them).
  List<PracticePattern> get patterns => _patterns;

  /// Whether the backend's answer has been read once (this run or kept).
  bool get known => _read;

  /// A grammar card's mark among the cards ("g:case.accusative").
  static String grammarKey(String pattern) => 'g:$pattern';

  /// The card with a rule's practice ("rule:case.accusative").
  static String ruleKey(String pattern) => 'rule:$pattern';

  @override
  OwnExample? ownExample(String pattern) {
    for (final p in _patterns) {
      if (p.key != pattern) continue;
      for (final e in p.examples) {
        if (e.said.trim().isNotEmpty && e.said.trim() != e.correct.trim()) {
          return (said: e.said.trim(), correct: e.correct.trim());
        }
      }
    }
    return null;
  }

  @override
  bool practised(String pattern) => marksOf(pattern).practised;

  @override
  PracticeMarks marksOf(String pattern) => marksIn(_cards, pattern);

  /// What [cards] say of the learner's rounds on [pattern]'s grammar card.
  static PracticeMarks marksIn(Map<String, KeptCard> cards, String pattern) {
    final card = cards[grammarKey(pattern)];
    return PracticeMarks.fromState(card?.state, edited: card?.at);
  }

  /// When the learner was last through a round of [pattern]'s card; null: never.
  DateTime? practisedAt(String pattern) => marksOf(pattern).finishedAt;

  @override
  void answered(String pattern, String mark, {required bool right}) =>
      unawaited(
        keepCards({
          grammarKey(pattern): marksOf(pattern)
              .answered(mark, right: right)
              .toState(),
          ..._ruleAnswered(pattern, right: right),
        }),
      );

  /// All that is kept of a rule: its practice, and when it is due again.
  RuleMemory memoryOf(String pattern) =>
      RuleMemory.fromState(_cards[ruleKey(pattern)]?.state);

  @override
  RulePractice practiceOf(String pattern) => memoryOf(pattern).practice;

  @override
  DateTime? lastPractised(String pattern) => lastIn(_cards, pattern);

  /// When something of [pattern] was last written into [cards]: each answer
  /// writes its rule's card, a round its grammar card as well.
  static DateTime? lastIn(Map<String, KeptCard> cards, String pattern) {
    final round = cards[grammarKey(pattern)]?.at;
    final answer = cards[ruleKey(pattern)]?.at;
    if (round == null || answer == null) return round ?? answer;
    return round.isAfter(answer) ? round : answer;
  }

  @override
  void practisedRule(String pattern, {required bool right}) =>
      unawaited(keepCards(_ruleAnswered(pattern, right: right)));

  /// The rule's card after one more answer now.
  Map<String, Map<String, dynamic>> _ruleAnswered(
    String pattern, {
    required bool right,
  }) => _rule(pattern, _answeredNow(pattern, right: right));

  RuleMemory _answeredNow(String pattern, {required bool right}) {
    final now = _clock();
    return memoryOf(pattern)
        .answered(right: right, at: now, today: PracticeDay.nameOf(now));
  }

  RuleMemory _recalledNow(RuleMemory memory, Recall recall) {
    final now = _clock();
    return memory.recalled(recall, at: now, today: PracticeDay.nameOf(now));
  }

  Map<String, Map<String, dynamic>> _rule(String pattern, RuleMemory memory) =>
      {ruleKey(pattern): memory.into(_cards[ruleKey(pattern)]?.state)};

  @override
  void practisedNow(String pattern, {Recall? how}) => unawaited(
    saveCards({
      grammarKey(pattern): marksOf(pattern).finished(at: _clock()).toState(),
      if (how != null) ..._rule(pattern, _recalledNow(memoryOf(pattern), how)),
    }),
  );

  @override
  void recalled(String pattern, String mark, Recall recall) {
    final right = recall == Recall.knew;
    unawaited(
      keepCards({
        grammarKey(pattern): marksOf(pattern)
            .answered(mark, right: right)
            .toState(),
        ..._rule(
          pattern,
          _recalledNow(_answeredNow(pattern, right: right), recall),
        ),
      }),
    );
  }

  /// Reads what's kept (once): the page shows it in its first frame.
  Future<void> warm() => _warming ??= () async {
    try {
      await _data.claim(owner);
      final docs = _docs;
      if (docs == null) return;
      _fold(docs.peek(mineKey)?.json);
      final cards = docs.peek(cardsKey)?.json ?? const {};
      for (final MapEntry(:key, :value) in cards.entries) {
        if (KeptCard.fromJson(value) case final card?) _keepLater(key, card);
      }
      final days = docs.peek(daysKey)?.json ?? const {};
      for (final MapEntry(:key, :value) in days.entries) {
        _days[key] = (_days[key] ?? const PracticeDay()).merge(
          PracticeDay.fromJson(value),
        );
      }
      _changed();
    } catch (e) {
      debugPrint('CourseState: nothing kept on the phone ($e)');
    } finally {
      _warmed = true;
    }
  }();

  /// Asks the backend (with the kept ETag); what's new is folded in. Never
  /// throws: offline, the phone's copy stands.
  Future<void> refresh() async {
    await warm();
    final docs = _docs;
    try {
      final kept = docs?.peek(mineKey);
      final answer = await _data.api.get(path, etag: kept?.etag, guard: _guard);
      if (_disposed) return;
      if (answer.notModified) {
        await _sendMissing(kept?.json ?? const {});
        return;
      }
      final json = answer.json ?? const {};
      await docs?.write(mineKey, json, etag: answer.etag);
      _fold(json);
      await _keepLocal();
      _changed();
      await _sendMissing(json);
    } catch (e) {
      debugPrint('CourseState: as kept ($e)');
    }
  }

  void _fold(Map<String, dynamic>? json) {
    if (json == null) return;
    _read = true;
    for (final c in json['cards'] as List? ?? const []) {
      if (c is! Map) continue;
      final at = DateTime.tryParse('${c['edited_at']}');
      final state = c['state'];
      if (c['key'] is! String || at == null || state is! Map) continue;
      _keepLater(
        c['key'] as String,
        KeptCard(Map<String, dynamic>.from(state), at),
      );
    }
    for (final d in json['days'] as List? ?? const []) {
      if (d is! Map || d['day'] is! String) continue;
      final day = PracticeDay(
        seconds: (d['seconds'] as num?)?.toInt() ?? 0,
        live: (d['live_seconds'] as num?)?.toInt() ?? 0,
      );
      final key = d['day'] as String;
      _days[key] = (_days[key] ?? const PracticeDay()).merge(day);
    }
    _words = [
      for (final w in json['words'] as List? ?? const [])
        ?NotebookReviewWord.fromJson(w),
    ];
    _patterns = [
      for (final p in json['patterns'] as List? ?? const [])
        if (p is Map<String, dynamic>) PracticePattern.fromJson(p),
    ];
  }

  void _keepLater(String key, KeptCard card) {
    final now = _cards[key];
    if (now == null || now.at.isBefore(card.at)) _cards[key] = card;
  }

  Future<void> _keepLocal() async {
    final docs = _docs;
    if (docs == null) return;
    await docs.write(cardsKey, {
      for (final MapEntry(:key, :value) in _cards.entries) key: value.toJson(),
    });
    await docs.write(daysKey, {
      for (final MapEntry(:key, :value) in _days.entries) key: value.toJson(),
    });
  }

  /// [changed] cards are the learner's now (a review's answers, a grammar
  /// card practised): kept on the phone at once, and sent with [sendKept].
  /// A review keeps each answer as it comes and sends them all together when
  /// it ends.
  Future<void> keepCards(Map<String, Map<String, dynamic>> changed) async {
    if (changed.isEmpty) return;
    // (Kept in the same moment once the phone's own have been read: what is
    // asked for right after an answer knows of it.)
    if (!_warmed) await warm();
    final at = _clock().toUtc();
    for (final MapEntry(:key, :value) in changed.entries) {
      _cards[key] = KeptCard(value, at);
      _unsent.add(key);
    }
    _changed();
    await _keepLocal();
  }

  /// Sends the cards kept and not sent yet, through the outbox.
  Future<void> sendKept() async {
    final keys = _unsent.toList();
    _unsent.clear();
    for (var i = 0; i < keys.length; i += batch) {
      await _send(OpKind.courseCards, cardsPath, {
        'cards': [
          for (final key in keys.skip(i).take(batch))
            {
              'key': key,
              'state': _cards[key]!.state,
              'edited_at': _cards[key]!.at.toIso8601String(),
            },
        ],
      });
    }
  }

  /// [keepCards] and [sendKept] in one.
  Future<void> saveCards(Map<String, Map<String, dynamic>> changed) async {
    await keepCards(changed);
    await sendKept();
  }

  /// What the phone kept and the backend doesn't have (the app was closed in
  /// the middle of a review): sent again, unless it is on its way already.
  Future<void> _sendMissing(Map<String, dynamic> json) async {
    final theirs = <String, DateTime>{
      for (final c in json['cards'] as List? ?? const [])
        if (c is Map && c['key'] is String)
          c['key'] as String: ?DateTime.tryParse('${c['edited_at']}'),
    };
    final missing = [
      for (final MapEntry(:key, :value) in _cards.entries)
        if (theirs[key]?.isBefore(value.at) ?? true) key,
    ];
    if (missing.isEmpty || !_data.usable) return;
    final waiting = await _data.outbox.waiting(owner, kind: OpKind.courseCards);
    if (waiting.isNotEmpty || _disposed) return;
    _unsent.addAll(missing);
    await sendKept();
  }

  /// [seconds] more of practice on [day] (the learner's calendar), and the
  /// day's [live] seconds as now known: kept at once, sent behind.
  Future<void> addPractice(String day, {int seconds = 0, int? live}) async {
    if (seconds <= 0 && live == null) return;
    await warm();
    final was = _days[day] ?? const PracticeDay();
    final now = PracticeDay(
      seconds: math.min(86400, was.seconds + math.max(0, seconds)),
      live: math.min(86400, math.max(was.live, live ?? 0)),
    );
    if (now.seconds == was.seconds && now.live == was.live) return;
    _days[day] = now;
    _changed();
    await _keepLocal();
    await _send(OpKind.courseDay, daysPath, {
      'days': [
        {'day': day, 'seconds': now.seconds, 'live_seconds': now.live},
      ],
    });
  }

  Future<void> _send(
    String kind,
    String path,
    Map<String, Object?> body,
  ) async {
    try {
      if (!_data.usable || _data.owner != owner) {
        await _data.api.send('POST', path, body: body, guard: _guard);
        return;
      }
      final queued = await _data.outbox.add(
        kind: kind,
        method: 'POST',
        path: path,
        body: body,
      );
      unawaited(queued.sent.then((_) {}, onError: (_) {}));
    } catch (e) {
      debugPrint('CourseState: not sent ($e)');
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
