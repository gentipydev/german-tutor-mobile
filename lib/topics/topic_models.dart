/// What the backend's topic routes return (`/v1/topics…`): the topics, one
/// topic's steps, a learner's results. Immutable values; every `fromJson`
/// ignores keys it doesn't know. A step the app can't show (a kind it
/// doesn't know, or one that's incomplete) makes the whole topic unreadable
/// ([FormatException]): half a training would score wrong.
library;

import '../learner/learner_profile.dart';

typedef Json = Map<String, dynamic>;

/// Each topic's line drawing.
enum TopicDrawing {
  bakery,
  doctor,
  weekend,
  station;

  static TopicDrawing parse(Object? value) => switch (value) {
    'doctor' => doctor,
    'weekend' => weekend,
    'station' => station,
    _ => bakery,
  };
}

String _text(Json json, String key) => switch (json[key]) {
  final String s => s,
  _ => '',
};

String? _maybe(Json json, String key) => switch (json[key]) {
  final String s when s.trim().isNotEmpty => s,
  _ => null,
};

int _int(Json json, String key) => switch (json[key]) {
  final int n => n,
  final num n => n.round(),
  _ => 0,
};

DateTime? _time(Json json, String key) => switch (json[key]) {
  final String s => DateTime.tryParse(s),
  _ => null,
};

String _need(Json json, String key) {
  final value = _maybe(json, key);
  if (value == null) throw FormatException('missing "$key"', json);
  return value;
}

List<Json> _list(Json json, String key) => switch (json[key]) {
  final List<dynamic> l => [for (final e in l) e as Json],
  _ => throw FormatException('missing "$key"', json),
};

/// A learner's results in one topic: their best (the larger share right),
/// their last, how often they finished it.
class TopicProgress {
  const TopicProgress({
    required this.bestCorrect,
    required this.bestTotal,
    required this.lastCorrect,
    required this.lastTotal,
    required this.timesDone,
    this.lastDoneAt,
  });

  factory TopicProgress.fromJson(Json json) => TopicProgress(
    bestCorrect: _int(json, 'best_correct'),
    bestTotal: _int(json, 'best_total'),
    lastCorrect: _int(json, 'last_correct'),
    lastTotal: _int(json, 'last_total'),
    timesDone: _int(json, 'times_done'),
    lastDoneAt: _time(json, 'last_done_at'),
  );

  final int bestCorrect, bestTotal, lastCorrect, lastTotal, timesDone;
  final DateTime? lastDoneAt;

  /// As the backend sends it (kept on the device by `LocalTopics`).
  Json toJson() => {
    'best_correct': bestCorrect,
    'best_total': bestTotal,
    'last_correct': lastCorrect,
    'last_total': lastTotal,
    'times_done': timesDone,
    if (lastDoneAt case final at?) 'last_done_at': at.toIso8601String(),
  };

  /// Whether [correct] of [total] is a larger share than [thanCorrect] of
  /// [thanTotal] (compared exactly, as the backend does).
  static bool better(int correct, int total, int thanCorrect, int thanTotal) =>
      correct * thanTotal > thanCorrect * total;

  /// Their results after finishing once more with [correct] of [total], as
  /// the backend folds them (app/topics/rules.py): shown at once, before the
  /// backend has answered.
  static TopicProgress fold(
    TopicProgress? old,
    int correct,
    int total,
    DateTime at,
  ) {
    if (old == null) {
      return TopicProgress(
        bestCorrect: correct,
        bestTotal: total,
        lastCorrect: correct,
        lastTotal: total,
        timesDone: 1,
        lastDoneAt: at,
      );
    }
    final up = better(correct, total, old.bestCorrect, old.bestTotal);
    return TopicProgress(
      bestCorrect: up ? correct : old.bestCorrect,
      bestTotal: up ? total : old.bestTotal,
      lastCorrect: correct,
      lastTotal: total,
      timesDone: old.timesDone + 1,
      lastDoneAt: at,
    );
  }
}

/// A topic as the list shows it.
class Topic {
  const Topic({
    required this.id,
    required this.level,
    required this.titleDe,
    required this.titleEn,
    required this.blurbDe,
    required this.blurbEn,
    required this.drawing,
    required this.minutes,
    required this.stepCount,
    required this.questions,
    this.progress,
  });

  factory Topic.fromJson(Json json) => Topic(
    id: _need(json, 'id'),
    level: CefrLevel.fromWire(json['level']) ?? CefrLevel.a1,
    titleDe: _need(json, 'title_de'),
    titleEn: _text(json, 'title_en'),
    blurbDe: _text(json, 'blurb_de'),
    blurbEn: _text(json, 'blurb_en'),
    drawing: TopicDrawing.parse(json['drawing']),
    minutes: _int(json, 'minutes'),
    stepCount: _int(json, 'step_count'),
    questions: _int(json, 'questions'),
    progress: switch (json['progress']) {
      final Json p => TopicProgress.fromJson(p),
      _ => null,
    },
  );

  final String id;
  final CefrLevel level;
  final String titleDe, titleEn, blurbDe, blurbEn;
  final TopicDrawing drawing;
  final int minutes, stepCount, questions;

  /// The learner's; null until they finish it once.
  final TopicProgress? progress;

  Topic withProgress(TopicProgress? progress) => Topic(
    id: id,
    level: level,
    titleDe: titleDe,
    titleEn: titleEn,
    blurbDe: blurbDe,
    blurbEn: blurbEn,
    drawing: drawing,
    minutes: minutes,
    stepCount: stepCount,
    questions: questions,
    progress: progress,
  );
}

class TopicList {
  const TopicList({required this.help, required this.topics});

  factory TopicList.fromJson(Json json) => TopicList(
    help: json['help'] == true,
    topics: [
      for (final t in switch (json['topics']) {
        final List<dynamic> l => l,
        _ => const <dynamic>[],
      })
        Topic.fromJson(t as Json),
    ],
  );

  /// English help lines, for A0 and A1.
  final bool help;
  final List<Topic> topics;
}

/// One key word: as written (a noun without its article), its article if
/// it's a noun, and what it means.
class TopicWord {
  const TopicWord({
    required this.de,
    required this.pos,
    required this.en,
    this.article,
    this.plural,
  });

  factory TopicWord.fromJson(Json json) => TopicWord(
    de: _need(json, 'de'),
    pos: _text(json, 'pos'),
    en: _need(json, 'en'),
    article: switch (json['article']) {
      final String a when const {'der', 'die', 'das'}.contains(a) => a,
      _ => null,
    },
    plural: _maybe(json, 'plural'),
  );

  final String de, pos, en;
  final String? article, plural;

  /// With its article: "die Brezel".
  String get full => article == null ? de : '$article $de';
}

/// A step of a training, the right answer first wherever there is a
/// choice (the page shuffles).
sealed class TopicStep {
  const TopicStep();

  /// How many of the learner's answers it scores.
  int get questions;

  static TopicStep fromJson(Json json) => switch (json['kind']) {
    'words' => WordsStep([
      for (final w in _list(json, 'words')) TopicWord.fromJson(w),
    ]),
    'dialogue' => DialogueStep.fromJson(json),
    'gap' => GapStep(
      sentence: _need(json, 'sentence'),
      options: _strings(json, 'options'),
      en: _text(json, 'en'),
    ),
    'build' => BuildStep(
      sentence: _need(json, 'sentence'),
      tiles: _strings(json, 'tiles'),
      en: _text(json, 'en'),
    ),
    'article' => ArticleStep(
      noun: _need(json, 'noun'),
      article: switch (json['article']) {
        final String a when const {'der', 'die', 'das'}.contains(a) => a,
        _ => throw FormatException('an article step without its article', json),
      },
      en: _text(json, 'en'),
    ),
    'match' => MatchStep([
      for (final p in _list(json, 'pairs'))
        (de: _need(p, 'de'), en: _need(p, 'en')),
    ]),
    final kind => throw FormatException('a step the app can\'t show: $kind'),
  };

  static List<String> _strings(Json json, String key) {
    final list = switch (json[key]) {
      final List<dynamic> l => [for (final e in l) '$e'],
      _ => const <String>[],
    };
    if (list.length < 2) throw FormatException('too few "$key"', json);
    return list;
  }
}

class WordsStep extends TopicStep {
  const WordsStep(this.words);

  final List<TopicWord> words;

  @override
  int get questions => 0;
}

/// One reply to choose: German, and its English.
typedef Reply = ({String de, String en});

/// A line of the dialogue: the partner's, the learner's own, or a point
/// where the learner picks a reply ([choices], the right one first).
class DialogueLine {
  const DialogueLine({required this.partner, this.de, this.en, this.choices});

  factory DialogueLine.fromJson(Json json) {
    final partner = json['who'] == 'partner';
    final choices = switch (json['choices']) {
      final List<dynamic> l when l.isNotEmpty => [
        for (final c in l) (de: _need(c as Json, 'de'), en: _text(c, 'en')),
      ],
      _ => null,
    };
    if (choices == null && _maybe(json, 'de') == null) {
      throw FormatException('a line that says nothing', json);
    }
    return DialogueLine(
      partner: partner,
      de: _maybe(json, 'de'),
      en: _maybe(json, 'en'),
      choices: partner ? null : choices,
    );
  }

  final bool partner;
  final String? de, en;
  final List<Reply>? choices;

  bool get asks => choices != null;
}

class DialogueStep extends TopicStep {
  const DialogueStep({
    required this.partnerDe,
    required this.partnerEn,
    required this.lines,
  });

  factory DialogueStep.fromJson(Json json) {
    final partner = switch (json['partner']) {
      final Json p => p,
      _ => throw FormatException('a dialogue without its partner', json),
    };
    return DialogueStep(
      partnerDe: _need(partner, 'de'),
      partnerEn: _text(partner, 'en'),
      lines: [for (final l in _list(json, 'lines')) DialogueLine.fromJson(l)],
    );
  }

  final String partnerDe, partnerEn;
  final List<DialogueLine> lines;

  @override
  int get questions => lines.where((l) => l.asks).length;
}

/// A sentence with one gap (`___`) and words for it, the right one first.
class GapStep extends TopicStep {
  const GapStep({required this.sentence, required this.options, this.en = ''});

  final String sentence;
  final List<String> options;
  final String en;

  @override
  int get questions => 1;
}

/// A sentence with slots, and its tiles in the right order.
class BuildStep extends TopicStep {
  const BuildStep({required this.sentence, required this.tiles, this.en = ''});

  final String sentence;
  final List<String> tiles;
  final String en;

  @override
  int get questions => 1;
}

/// der, die or das for a noun.
class ArticleStep extends TopicStep {
  const ArticleStep({required this.noun, required this.article, this.en = ''});

  final String noun, article;
  final String en;

  @override
  int get questions => 1;
}

/// A word and what it means.
typedef MatchPair = ({String de, String en});

class MatchStep extends TopicStep {
  const MatchStep(this.pairs);

  final List<MatchPair> pairs;

  @override
  int get questions => pairs.length;
}

/// One topic with its steps, as the training needs it.
class TopicDetail {
  const TopicDetail({
    required this.topic,
    required this.help,
    required this.steps,
    this.saved = const {},
  });

  factory TopicDetail.fromJson(Json json) {
    final steps = [for (final s in _list(json, 'steps')) TopicStep.fromJson(s)];
    final topic = Topic.fromJson(json);
    final detail = TopicDetail(
      topic: topic,
      help: json['help'] == true,
      steps: steps,
      saved: {
        for (final w in switch (json['saved']) {
          final List<dynamic> l => l,
          _ => const <dynamic>[],
        })
          '$w',
      },
    );
    if (steps.isEmpty || detail.questions != topic.questions) {
      throw FormatException('steps and questions disagree', json);
    }
    return detail;
  }

  final Topic topic;
  final bool help;
  final List<TopicStep> steps;

  /// Its words the learner has kept in their notebook (`de`).
  final Set<String> saved;

  int get questions => steps.fold(0, (n, s) => n + s.questions);

  List<TopicWord> get words => [
    for (final s in steps)
      if (s case WordsStep(:final words)) ...words,
  ];
}

/// What the backend says to a finished training.
class FinishResult {
  const FinishResult({
    required this.progress,
    required this.improved,
    required this.first,
  });

  factory FinishResult.fromJson(Json json) => FinishResult(
    progress: TopicProgress.fromJson(json['progress'] as Json),
    improved: json['improved'] == true,
    first: json['first'] == true,
  );

  final TopicProgress progress;
  final bool improved, first;
}
