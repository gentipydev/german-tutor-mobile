import 'package:flutter/foundation.dart';

import '../notebook/notebook_models.dart';
import '../exam/exam_sheet.dart';

/// One of the exam's tasks: a situation, and four points to write about.
@immutable
class LetterTask {
  const LetterTask({
    required this.id,
    required this.to,
    required this.situation,
    required this.write,
    required this.points,
  });

  final String id, to, situation;

  /// "Schreiben Sie ihr eine E-Mail."
  final String write;
  final List<String> points;

  static LetterTask? fromJson(Object? json) => switch (json) {
    {
      'id': final String id,
      'to': final String to,
      'situation': final String situation,
      'write': final String write,
      'points': final List<dynamic> points,
    } =>
      LetterTask(
        id: id,
        to: to,
        situation: situation,
        write: write,
        points: [for (final p in points) '$p'],
      ),
    _ => null,
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'to': to,
    'situation': situation,
    'write': write,
    'points': points,
  };
}

/// Where a letter is that was handed in.
enum LetterStatus {
  waiting,
  marking,
  marked,

  /// It couldn't be marked. It costs nothing.
  failed;

  static LetterStatus of(Object? wire) =>
      values.where((s) => s.name == wire).firstOrNull ?? waiting;

  bool get onItsWay => this == waiting || this == marking;
}

/// A letter in the learner's list.
@immutable
class LetterBrief {
  const LetterBrief({
    required this.id,
    required this.to,
    required this.status,
    required this.at,
    this.points,
    this.roughly,
  });

  final String id, to;
  final LetterStatus status;
  final DateTime at;
  final double? points;
  final String? roughly;

  static LetterBrief? fromJson(Object? json) => switch (json) {
    {
      'id': final String id,
      'to': final String to,
      'status': final Object status,
      'handed_in_at': final String at,
    } =>
      LetterBrief(
        id: id,
        to: to,
        status: LetterStatus.of(status),
        at: DateTime.parse(at),
        points: (json['points'] as num?)?.toDouble(),
        roughly: json['roughly'] as String?,
      ),
    _ => null,
  };
}

/// `GET /v1/me/letters`: the two tasks to choose from now, how many letters are
/// left, and the learner's own, the newest first.
@immutable
class LettersData {
  const LettersData({
    required this.tasks,
    required this.left,
    required this.letters,
    this.minutes = 30,
    this.minWords = 10,
    this.maxChars = 3000,
  });

  final List<LetterTask> tasks;
  final int left, minutes, minWords, maxChars;
  final List<LetterBrief> letters;

  static LettersData? fromJson(Object? json) => switch (json) {
    {
      'tasks': final List<dynamic> tasks,
      'left': final int left,
      'letters': final List<dynamic> letters,
    } =>
      LettersData(
        tasks: [for (final t in tasks) ?LetterTask.fromJson(t)],
        left: left,
        letters: [for (final l in letters) ?LetterBrief.fromJson(l)],
        minutes: json['minutes'] as int? ?? 30,
        minWords: json['min_words'] as int? ?? 10,
        maxChars: json['max_chars'] as int? ?? 3000,
      ),
    _ => null,
  };
}

/// How much of one of the task's points is in the letter.
enum PointDone {
  clear,

  /// It is there, but whoever reads it has to guess something.
  helped,
  missing;

  static PointDone of(Object? wire) =>
      values.where((d) => d.name == wire).firstOrNull ?? missing;
}

@immutable
class PointSeen {
  const PointSeen({
    required this.point,
    required this.done,
    this.said,
    this.better,
  });

  final String point;
  final PointDone done;
  final String? said, better;

  static PointSeen? fromJson(Object? json) => switch (json) {
    {'point': final String point, 'done': final Object done} => PointSeen(
      point: point,
      done: PointDone.of(done),
      said: json['said'] as String?,
      better: json['better'] as String?,
    ),
    _ => null,
  };
}

/// A letter with its result, once it has one ([sheet]).
@immutable
class Letter {
  const Letter({
    required this.id,
    required this.to,
    required this.status,
    required this.at,
    required this.text,
    required this.seconds,
    this.again = false,
    this.sheet,
    this.points = const [],
    this.marks = const [],
  });

  final String id, to;
  final LetterStatus status;
  final DateTime at;

  /// Empty: its words are forgotten, the result stays.
  final String text;
  final int seconds;

  /// It couldn't be marked, and may be tried once more.
  final bool again;
  final ExamSheet? sheet;
  final List<PointSeen> points;

  /// The corrections, where they are in [text].
  final List<CorrectionMark> marks;

  static Letter? fromJson(Object? json) => switch (json) {
    {
      'id': final String id,
      'to': final String to,
      'status': final Object status,
      'handed_in_at': final String at,
      'text': final String text,
    } =>
      Letter(
        id: id,
        to: to,
        status: LetterStatus.of(status),
        at: DateTime.parse(at),
        text: text,
        seconds: json['seconds'] as int? ?? 0,
        again: json['again'] == true,
        sheet: ExamSheet.fromJson(json['sheet']),
        points: [
          for (final p in (json['task_points'] as List?) ?? const [])
            ?PointSeen.fromJson(p),
        ],
        marks: [
          for (final m in (json['marks'] as List?) ?? const [])
            if (m is Map<String, dynamic>) CorrectionMark.fromJson(m),
        ],
      ),
    _ => null,
  };
}

/// The letter being written, as the phone keeps it: from "Anfangen" until its
/// result has been seen. Its clock is the time since [startedAt], also while
/// the app is closed, as in the exam.
@immutable
class OpenLetter {
  const OpenLetter({
    required this.tasks,
    required this.startedAt,
    this.minutes = 30,
    this.task,
    this.texts = const {},
    this.key,
    this.seconds,
    this.letter,
  });

  final List<LetterTask> tasks;
  final DateTime startedAt;
  final int minutes;

  /// The task they chose, and what they wrote to each.
  final String? task;
  final Map<String, String> texts;

  /// Handed in: with this key, after so many seconds. It is sent with one key
  /// however often that takes, so it counts once.
  final String? key;
  final int? seconds;

  /// The backend has it, under this id.
  final String? letter;

  LetterTask? get chosen => tasks.where((t) => t.id == task).firstOrNull;
  String get text => texts[task] ?? '';
  bool get handedIn => key != null;

  Duration usedAt(DateTime now) {
    final used = now.difference(startedAt);
    return used.isNegative ? Duration.zero : used;
  }

  Duration leftAt(DateTime now) {
    final left = Duration(minutes: minutes) - usedAt(now);
    return left.isNegative ? Duration.zero : left;
  }

  OpenLetter having({
    String? task,
    bool noTask = false,
    Map<String, String>? texts,
    String? key,
    int? seconds,
    String? letter,
  }) => OpenLetter(
    tasks: tasks,
    startedAt: startedAt,
    minutes: minutes,
    task: noTask ? null : task ?? this.task,
    texts: texts ?? this.texts,
    key: key ?? this.key,
    seconds: seconds ?? this.seconds,
    letter: letter ?? this.letter,
  );

  static OpenLetter? fromJson(Object? json) => switch (json) {
    {
      'tasks': final List<dynamic> tasks,
      'started_at': final String startedAt,
      'texts': final Map<String, dynamic> texts,
    } =>
      OpenLetter(
        tasks: [for (final t in tasks) ?LetterTask.fromJson(t)],
        startedAt: DateTime.parse(startedAt),
        minutes: json['minutes'] as int? ?? 30,
        task: json['task'] as String?,
        texts: {for (final t in texts.entries) t.key: '${t.value}'},
        key: json['key'] as String?,
        seconds: json['seconds'] as int?,
        letter: json['letter'] as String?,
      ),
    _ => null,
  };

  Map<String, dynamic> toJson() => {
    'tasks': [for (final t in tasks) t.toJson()],
    'started_at': startedAt.toUtc().toIso8601String(),
    'minutes': minutes,
    'task': task,
    'texts': texts,
    'key': key,
    'seconds': seconds,
    'letter': letter,
  };
}
