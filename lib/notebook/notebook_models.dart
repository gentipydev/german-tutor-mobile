/// What the backend's notebook routes return (`/v1/notebook…`,
/// NOTEBOOK_HANDOFF.md §2.1), as immutable values. Every `fromJson` ignores
/// keys it doesn't know, so a newer backend never breaks the app; a value
/// it can't read falls back to the safe default (nothing, or zero).
library;

import 'dart:math' as math;

/// A conversation's review, as the app shows it: done (its recap and
/// corrections show), still to come, or not coming.
enum ReviewStatus {
  done,
  reviewing,
  none;

  static ReviewStatus parse(Object? value) => switch (value) {
    'done' => done,
    'reviewing' => reviewing,
    _ => none,
  };
}

/// How a word came: the tutor taught it, the learner asked, asked to keep
/// it, or it came with a topic they finished.
enum WordSource {
  taught,
  asked,
  saved,
  topic;

  static WordSource parse(Object? value) => switch (value) {
    'asked' => asked,
    'saved' => saved,
    'topic' => topic,
    _ => taught,
  };
}

/// Where a pattern stands: being practised, getting better, mastered.
enum PatternStatus {
  active,
  improving,
  resolved;

  static PatternStatus parse(Object? value) => switch (value) {
    'improving' => improving,
    'resolved' => resolved,
    _ => active,
  };
}

enum Speaker { tutor, learner }

typedef Json = Map<String, dynamic>;

String _text(Json json, String key) => switch (json[key]) {
  final String s => s,
  _ => '',
};

String? _maybeText(Json json, String key) => switch (json[key]) {
  final String s when s.trim().isNotEmpty => s,
  _ => null,
};

int _int(Json json, String key) => switch (json[key]) {
  final int n => n,
  final double n => n.round(),
  _ => 0,
};

int? _maybeInt(Json json, String key) => switch (json[key]) {
  final int n => n,
  _ => null,
};

bool _bool(Json json, String key) => json[key] == true;

DateTime _date(Json json, String key) =>
    _maybeDate(json, key) ??
    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

DateTime? _maybeDate(Json json, String key) => switch (json[key]) {
  final String s => DateTime.tryParse(s),
  _ => null,
};

List<T> _list<T>(Json json, String key, T Function(Json) read) => [
  for (final item in json[key] is List ? json[key] as List : const [])
    if (item is Map<String, dynamic>) read(item),
];

T? _maybe<T>(Json json, String key, T Function(Json) read) =>
    switch (json[key]) {
      final Map<String, dynamic> m => read(m),
      _ => null,
    };

class NotebookStats {
  const NotebookStats({
    this.conversations = 0,
    this.minutes = 0,
    this.words = 0,
    this.practising = 0,
    this.improving = 0,
    this.mastered = 0,
  });

  factory NotebookStats.fromJson(Json json) => NotebookStats(
    conversations: _int(json, 'conversations'),
    minutes: _int(json, 'minutes'),
    words: _int(json, 'words'),
    practising: _int(json, 'practising'),
    improving: _int(json, 'improving'),
    mastered: _int(json, 'mastered'),
  );

  final int conversations, minutes, words, practising, improving, mastered;
}

/// What a conversation is called and when it was, whatever else is known of it.
abstract interface class TalkHead {
  String get id;

  /// What it was about, in two to four words ("Kuchen und Weihnachten"), by
  /// its review; null for one before 2026-12-26.
  String? get titleDe;
  String? get titleEn;
  DateTime get startedAt;
  int get minutes;

  /// Written, not spoken: it has no minutes.
  bool get written;

  /// Who it was with (`Tutors.whoTaught`); null for Nico.
  String? get tutor;
}

/// The newest conversation, for the overview's recap card.
class LatestConversation implements TalkHead {
  const LatestConversation({
    required this.id,
    required this.startedAt,
    required this.minutes,
    required this.status,
    this.titleDe,
    this.titleEn,
    this.recapDe,
    this.recapEn,
    this.tutor,
    this.written = false,
  });

  factory LatestConversation.fromJson(Json json) => LatestConversation(
    id: _text(json, 'id'),
    startedAt: _date(json, 'started_at'),
    minutes: _int(json, 'minutes'),
    status: ReviewStatus.parse(json['status']),
    titleDe: _maybeText(json, 'title_de'),
    titleEn: _maybeText(json, 'title_en'),
    recapDe: _maybeText(json, 'recap_de'),
    recapEn: _maybeText(json, 'recap_en'),
    tutor: _maybeText(json, 'tutor'),
    written: _bool(json, 'written'),
  );

  @override
  final String id;
  @override
  final DateTime startedAt;
  @override
  final int minutes;
  final ReviewStatus status;
  @override
  final String? titleDe, titleEn;
  final String? recapDe, recapEn;

  @override
  final String? tutor;
  @override
  final bool written;
}

class PatternRef {
  const PatternRef({required this.key, required this.labelDe});

  factory PatternRef.fromJson(Json json) =>
      PatternRef(key: _text(json, 'key'), labelDe: _text(json, 'label_de'));

  final String key, labelDe;
}

class NotebookOverview {
  const NotebookOverview({
    this.name,
    required this.level,
    required this.help,
    this.stats = const NotebookStats(),
    this.latest,
    this.justMastered = const [],
    this.upNext,
    this.reviewing = false,
  });

  factory NotebookOverview.fromJson(Json json) => NotebookOverview(
    name: _maybeText(json, 'name'),
    level: _text(json, 'level'),
    help: _bool(json, 'help'),
    stats:
        _maybe(json, 'stats', NotebookStats.fromJson) ?? const NotebookStats(),
    latest: _maybe(json, 'latest', LatestConversation.fromJson),
    justMastered: _list(json, 'just_mastered', PatternRef.fromJson),
    upNext: _maybe(json, 'up_next', PatternRef.fromJson),
    reviewing: _bool(json, 'reviewing'),
  );

  /// The learner's first name, for their lines in a transcript; null
  /// without one ("Ich" there).
  final String? name;

  /// The learner's level, e.g. "A1".
  final String level;

  /// Show the English help lines (A0 and A1 only).
  final bool help;
  final NotebookStats stats;
  final LatestConversation? latest;
  final List<PatternRef> justMastered;
  final PatternRef? upNext;

  /// A conversation that ended minutes ago is being reviewed: look again soon.
  final bool reviewing;

  /// Nothing in it yet: no conversation, no word, and nothing to practise
  /// (the mistakes of an exam letter are there without a conversation).
  bool get isEmpty =>
      latest == null &&
      stats.words == 0 &&
      stats.practising + stats.improving + stats.mastered == 0;
}

class NotebookWord {
  const NotebookWord({
    required this.id,
    required this.lemma,
    this.article,
    this.pos = 'other',
    this.gloss,
    this.source = WordSource.taught,
    this.timesSeen = 1,
    required this.firstSeenAt,
    required this.lastSeenAt,
    this.isNew = false,
    this.tutor,
    this.topicTitle,
    this.talkId,
    this.talkTitle,
    this.sentence,
  });

  factory NotebookWord.fromJson(Json json) => NotebookWord(
    topicTitle: _maybeText(json, 'topic_title'),
    talkId: _maybeText(json, 'talk_id'),
    talkTitle: _maybeText(json, 'talk_title'),
    sentence: _maybeText(json, 'sentence'),
    id: _int(json, 'id'),
    lemma: _text(json, 'lemma'),
    article: switch (json['article']) {
      final String a when const {'der', 'die', 'das'}.contains(a) => a,
      _ => null,
    },
    pos: _maybeText(json, 'pos') ?? 'other',
    gloss: _maybeText(json, 'gloss'),
    source: WordSource.parse(json['source']),
    timesSeen: _int(json, 'times_seen'),
    firstSeenAt: _date(json, 'first_seen_at'),
    lastSeenAt: _date(json, 'last_seen_at'),
    isNew: _bool(json, 'new'),
    tutor: _maybeText(json, 'tutor'),
  );

  final int id;
  final String lemma;

  /// der, die or das; null for words without one (verbs, phrases).
  final String? article;
  final String pos;
  final String? gloss;
  final WordSource source;
  final int timesSeen;
  final DateTime firstSeenAt, lastSeenAt;

  /// First met in the latest reviewed conversation.
  final bool isNew;

  /// The topic it belongs to ("Im Supermarkt"), whatever its [source]; null:
  /// none.
  final String? topicTitle;

  /// Whose conversation it first came up in; null for Nico's.
  final String? tutor;

  /// That conversation, what it is called, and a sentence of it with the word
  /// ("Der Kuchen ist im Backofen."); null: there is none.
  final String? talkId, talkTitle, sentence;
}

class WordPage {
  const WordPage({this.items = const [], this.next});

  factory WordPage.fromJson(Json json) => WordPage(
    items: _list(json, 'items', NotebookWord.fromJson),
    next: _maybeText(json, 'next'),
  );

  final List<NotebookWord> items;

  /// The cursor for the next page; null on the last.
  final String? next;
}

class PracticeExample {
  const PracticeExample({required this.said, required this.correct});

  factory PracticeExample.fromJson(Json json) => PracticeExample(
    said: _text(json, 'said'),
    correct: _text(json, 'correct'),
  );

  final String said, correct;
}

/// How far a pattern is from "Geschafft", in the course (2026-12-21). It takes
/// both: speaking (used right on so many different days and so often, since it
/// last slipped) and practice of its rule. (The backend decides,
/// `app/brain/mastery.py` and `app/grammar/practice.py`; this is what the card
/// shows.)
class Mastery {
  const Mastery({
    required this.days,
    required this.daysNeeded,
    required this.uses,
    required this.usesNeeded,
    this.spoken = false,
    this.practised = true,
  });

  /// Null for a pattern sent without it (B1 and above, an older backend).
  static Mastery? maybe(Object? json) => switch (json) {
    {
      'days': final int days,
      'days_needed': final int daysNeeded,
      'uses': final int uses,
      'uses_needed': final int usesNeeded,
    } =>
      Mastery(
        days: days,
        daysNeeded: daysNeeded,
        uses: uses,
        usesNeeded: usesNeeded,
        spoken: json['spoken'] == true,
        practised: json['practised'] != false,
      ),
    _ => null,
  };

  final int days, daysNeeded, uses, usesNeeded;

  /// Speaking has shown enough of it; practice has.
  final bool spoken, practised;

  /// What is still missing, in words.
  ({String de, String en}) get left => switch (daysNeeded - days) {
    _ when spoken && !practised => (
      de: 'beim Sprechen klappt es, jetzt noch die Regel üben',
      en: 'It works when speaking; now practise the rule',
    ),
    > 1 && final n => (
      de: 'noch an $n Tagen richtig benutzen',
      en: 'Use it right on $n more days',
    ),
    1 => (
      de: 'noch an einem Tag richtig benutzen',
      en: 'Use it right on one more day',
    ),
    _ => (
      de: 'noch ein paarmal richtig benutzen',
      en: 'Use it right a few more times',
    ),
  };
}

class PracticePattern {
  const PracticePattern({
    required this.key,
    required this.labelDe,
    this.descriptionDe = '',
    this.descriptionEn = '',
    this.status = PatternStatus.active,
    this.occurrences = 0,
    this.sessionsSeen = 0,
    this.correctUses = 0,
    this.cleanSessions = 0,
    required this.lastSeenAt,
    this.examples = const [],
    this.mastery,
  });

  factory PracticePattern.fromJson(Json json) => PracticePattern(
    key: _text(json, 'key'),
    labelDe: _text(json, 'label_de'),
    descriptionDe: _text(json, 'description_de'),
    descriptionEn: _text(json, 'description_en'),
    status: PatternStatus.parse(json['status']),
    occurrences: _int(json, 'occurrences'),
    sessionsSeen: _int(json, 'sessions_seen'),
    correctUses: _int(json, 'correct_uses'),
    cleanSessions: _int(json, 'clean_sessions'),
    lastSeenAt: _date(json, 'last_seen_at'),
    examples: _list(json, 'examples', PracticeExample.fromJson),
    mastery: Mastery.maybe(json['mastery']),
  );

  /// Clean conversations in a row that make a pattern mastered where the
  /// backend sends no [mastery] (its CLEAN_TO_RESOLVE).
  static const cleanToMaster = 3;

  final String key, labelDe, descriptionDe, descriptionEn;
  final PatternStatus status;
  final int occurrences, sessionsSeen, correctUses, cleanSessions;
  final DateTime lastSeenAt;

  /// Newest first.
  final List<PracticeExample> examples;

  /// How far it is from mastered (in the course); null: not said.
  final Mastery? mastery;

  /// The same as a share, for a ring: closed only once it is mastered.
  double get share => switch (mastery) {
    _ when status == PatternStatus.resolved => 1,
    final m? => math.min(
      _nearly,
      (_of(m.days, m.daysNeeded) + _of(m.uses, m.usesNeeded)) / 2,
    ),
    null => math.min(_nearly, cleanSessions / cleanToMaster),
  };

  static const _nearly = 0.9;
  static double _of(int done, int needed) =>
      needed <= 0 ? 1 : (done / needed).clamp(0.0, 1.0);

  /// What is still missing until then, in words; null: nothing.
  ({String de, String en})? get left {
    if (status == PatternStatus.resolved) return null;
    if (mastery case final m?) return m.left;
    final n = cleanToMaster - cleanSessions;
    return n <= 1
        ? (
            de: 'noch 1 Gespräch bis geschafft',
            en: '1 more conversation until mastered',
          )
        : (
            de: 'noch $n Gespräche bis geschafft',
            en: '$n more conversations until mastered',
          );
  }
}

class Practice {
  const Practice({
    this.practising = const [],
    this.improving = const [],
    this.mastered = const [],
  });

  factory Practice.fromJson(Json json) => Practice(
    practising: _list(json, 'practising', PracticePattern.fromJson),
    improving: _list(json, 'improving', PracticePattern.fromJson),
    mastered: _list(json, 'mastered', PracticePattern.fromJson),
  );

  final List<PracticePattern> practising, improving, mastered;

  bool get isEmpty =>
      practising.isEmpty && improving.isEmpty && mastered.isEmpty;
}

/// One row of the conversations list.
class ConversationSummary implements TalkHead {
  const ConversationSummary({
    required this.id,
    required this.startedAt,
    this.minutes = 0,
    this.status = ReviewStatus.none,
    this.titleDe,
    this.titleEn,
    this.recapDe,
    this.recapEn,
    this.corrections = 0,
    this.words = 0,
    this.tutor,
    this.written = false,
  });

  factory ConversationSummary.fromJson(Json json) => ConversationSummary(
    id: _text(json, 'id'),
    startedAt: _date(json, 'started_at'),
    minutes: _int(json, 'minutes'),
    status: ReviewStatus.parse(json['status']),
    titleDe: _maybeText(json, 'title_de'),
    titleEn: _maybeText(json, 'title_en'),
    recapDe: _maybeText(json, 'recap_de'),
    recapEn: _maybeText(json, 'recap_en'),
    corrections: _int(json, 'corrections'),
    words: _int(json, 'words'),
    tutor: _maybeText(json, 'tutor'),
    written: _bool(json, 'written'),
  );

  @override
  final String id;
  @override
  final DateTime startedAt;
  @override
  final int minutes;
  final ReviewStatus status;
  @override
  final String? titleDe, titleEn;
  final String? recapDe, recapEn;
  final int corrections, words;

  @override
  final String? tutor;
  @override
  final bool written;
}

class ConversationPage {
  const ConversationPage({this.items = const [], this.next});

  factory ConversationPage.fromJson(Json json) => ConversationPage(
    items: _list(json, 'items', ConversationSummary.fromJson),
    next: _maybeText(json, 'next'),
  );

  final List<ConversationSummary> items;
  final String? next;
}

class TranscriptTurn {
  const TranscriptTurn({
    required this.seq,
    required this.speaker,
    required this.text,
  });

  factory TranscriptTurn.fromJson(Json json) => TranscriptTurn(
    seq: _int(json, 'seq'),
    speaker: json['speaker'] == 'learner' ? Speaker.learner : Speaker.tutor,
    text: _text(json, 'text'),
  );

  final int seq;
  final Speaker speaker;
  final String text;
}

/// A correction the review kept. [start]/[end] mark its words in turn
/// [turnSeq] (UTF-16 offsets, as Dart strings count); both null when they
/// weren't found there, and the app shows it under that line instead.
class CorrectionMark {
  const CorrectionMark({
    required this.turnSeq,
    this.start,
    this.end,
    required this.said,
    required this.correct,
    required this.key,
    required this.labelDe,
    this.descriptionDe = '',
    this.descriptionEn = '',
    this.tutorCorrected = false,
  });

  factory CorrectionMark.fromJson(Json json) {
    final start = _maybeInt(json, 'start'), end = _maybeInt(json, 'end');
    final placed = start != null && end != null && start >= 0 && end > start;
    return CorrectionMark(
      turnSeq: _int(json, 'turn_seq'),
      start: placed ? start : null,
      end: placed ? end : null,
      said: _text(json, 'said'),
      correct: _text(json, 'correct'),
      key: _text(json, 'key'),
      labelDe: _text(json, 'label_de'),
      descriptionDe: _text(json, 'description_de'),
      descriptionEn: _text(json, 'description_en'),
      tutorCorrected: _bool(json, 'tutor_corrected'),
    );
  }

  final int turnSeq;
  final int? start, end;
  final String said, correct, key, labelDe, descriptionDe, descriptionEn;

  /// Nico recast it himself during the conversation.
  final bool tutorCorrected;

  bool get placed => start != null && end != null;
}

class ConversationWord {
  const ConversationWord({
    required this.lemma,
    this.article,
    this.gloss,
    this.source = WordSource.taught,
    this.turnSeq,
  });

  factory ConversationWord.fromJson(Json json) => ConversationWord(
    lemma: _text(json, 'lemma'),
    article: _maybeText(json, 'article'),
    gloss: _maybeText(json, 'gloss'),
    source: WordSource.parse(json['source']),
    turnSeq: _maybeInt(json, 'turn_seq'),
  );

  final String lemma;
  final String? article, gloss;
  final WordSource source;
  final int? turnSeq;
}

class ConversationDetail implements TalkHead {
  const ConversationDetail({
    required this.id,
    required this.startedAt,
    this.minutes = 0,
    this.status = ReviewStatus.none,
    this.titleDe,
    this.titleEn,
    this.recapDe,
    this.recapEn,
    this.turns = const [],
    this.marks = const [],
    this.words = const [],
    this.tutor,
    this.written = false,
  });

  factory ConversationDetail.fromJson(Json json) => ConversationDetail(
    id: _text(json, 'id'),
    startedAt: _date(json, 'started_at'),
    minutes: _int(json, 'minutes'),
    status: ReviewStatus.parse(json['status']),
    titleDe: _maybeText(json, 'title_de'),
    titleEn: _maybeText(json, 'title_en'),
    recapDe: _maybeText(json, 'recap_de'),
    recapEn: _maybeText(json, 'recap_en'),
    turns: _list(json, 'turns', TranscriptTurn.fromJson),
    marks: _list(json, 'marks', CorrectionMark.fromJson),
    words: _list(json, 'words', ConversationWord.fromJson),
    tutor: _maybeText(json, 'tutor'),
    written: _bool(json, 'written'),
  );

  @override
  final String id;
  @override
  final DateTime startedAt;
  @override
  final int minutes;
  final ReviewStatus status;
  @override
  final String? titleDe, titleEn;
  final String? recapDe, recapEn;
  final List<TranscriptTurn> turns;
  final List<CorrectionMark> marks;
  final List<ConversationWord> words;

  @override
  final String? tutor;
  @override
  final bool written;

  /// The learner said enough for a review: the backend reviews nothing with
  /// fewer than two of their turns.
  bool get longEnough =>
      turns.where((t) => t.speaker == Speaker.learner).length >= 2;

  /// The corrections worth a word right after it: one for each rule, at most
  /// [most], what came up most often first.
  List<CorrectionMark> toRemember([int most = 3]) {
    final byRule = <String, List<CorrectionMark>>{};
    for (final m in marks) {
      (byRule[m.key] ??= []).add(m);
    }
    final rules = [for (final same in byRule.values) (same.length, same.first)];
    rules.sort((a, b) {
      final often = b.$1.compareTo(a.$1);
      return often != 0
          ? often
          : marks.indexOf(a.$2).compareTo(marks.indexOf(b.$2));
    });
    return [for (final (_, first) in rules.take(most)) first];
  }
}
