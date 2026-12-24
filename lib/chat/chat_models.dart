import 'package:flutter/foundation.dart';

import '../notebook/notebook_models.dart';

/// One line of a written conversation, as the backend has it: its
/// [conversation] and its number there, and for the learner's own the
/// corrections found in it.
@immutable
class ChatLine {
  const ChatLine({
    required this.conversation,
    required this.seq,
    required this.speaker,
    required this.text,
    required this.at,
    this.marks = const [],
    this.reported = false,
  });

  /// Null for anything it can't read.
  static ChatLine? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final at = DateTime.tryParse('${json['at']}');
    return switch (json) {
      {
        'conversation': final String conversation,
        'seq': final int seq,
        'speaker': final String speaker,
        'text': final String text,
      }
          when at != null =>
        ChatLine(
          conversation: conversation,
          seq: seq,
          speaker: speaker == 'learner' ? Speaker.learner : Speaker.tutor,
          text: text,
          at: at,
          marks: marksOf(json),
          reported: json['reported'] == true,
        ),
      _ => null,
    };
  }

  static List<Map<String, dynamic>> marksOf(Map<String, dynamic> json) => [
    if (json['marks'] case final List<dynamic> marks)
      for (final m in marks)
        if (m is Map<String, dynamic>) m,
  ];

  final String conversation;
  final int seq;
  final Speaker speaker;
  final String text;
  final DateTime at;

  /// The corrections as the backend sent them ([corrections] reads them).
  final List<Map<String, dynamic>> marks;

  /// The learner has reported this answer.
  final bool reported;

  bool get mine => speaker == Speaker.learner;

  String get id => '$conversation/$seq';

  List<CorrectionMark> get corrections => [
    for (final m in marks) CorrectionMark.fromJson(m),
  ];

  ChatLine having({List<Map<String, dynamic>>? marks, bool? reported}) =>
      ChatLine(
        conversation: conversation,
        seq: seq,
        speaker: speaker,
        text: text,
        at: at,
        marks: marks ?? this.marks,
        reported: reported ?? this.reported,
      );

  Map<String, dynamic> toJson() => {
    'conversation': conversation,
    'seq': seq,
    'speaker': mine ? 'learner' : 'tutor',
    'text': text,
    'at': at.toUtc().toIso8601String(),
    'marks': marks,
    'reported': reported,
  };
}

/// The tutor's first line while no conversation is open: shown, and its [key]
/// goes with the first message.
typedef ChatOpening = ({String key, String text});

/// `GET /v1/me/chat`, or the phone's copy of it.
@immutable
class ChatPageData {
  const ChatPageData({
    required this.tutor,
    this.lines = const [],
    this.opening,
    this.left,
    this.maxChars = 1000,
  });

  static ChatPageData? fromJson(Map<String, dynamic>? json) {
    if (json == null || json['tutor'] is! String) return null;
    return ChatPageData(
      tutor: json['tutor'] as String,
      lines: [
        if (json['lines'] case final List<dynamic> lines)
          for (final line in lines) ?ChatLine.fromJson(line),
      ],
      opening: switch (json['opening']) {
        {'key': final String key, 'text': final String text} => (
          key: key,
          text: text,
        ),
        _ => null,
      },
      left: json['left'] is int ? json['left'] as int : null,
      maxChars: json['max_chars'] is int ? json['max_chars'] as int : 1000,
    );
  }

  final String tutor;

  /// The oldest first.
  final List<ChatLine> lines;
  final ChatOpening? opening;

  /// How many messages they may still write today; null: not known.
  final int? left;
  final int maxChars;

  ChatPageData withLeft(int? left) => ChatPageData(
    tutor: tutor,
    lines: lines,
    opening: opening,
    left: left,
    maxChars: maxChars,
  );

  Map<String, dynamic> toJson() => {
    'tutor': tutor,
    'lines': [for (final line in lines) line.toJson()],
    if (opening case final o?) 'opening': {'key': o.key, 'text': o.text},
    'left': ?left,
    'max_chars': maxChars,
  };
}

/// A message on its way: it is on the phone until the backend has it and its
/// answer. Its [key] stays the same however often it is sent, so it counts
/// once.
@immutable
class Unsent {
  const Unsent({
    required this.text,
    required this.key,
    required this.at,
    required this.tutor,
    this.opening,
  });

  static Unsent? fromJson(Map<String, dynamic>? json) {
    final at = DateTime.tryParse('${json?['at']}');
    return switch (json) {
      {
        'text': final String text,
        'key': final String key,
        'tutor': final String tutor,
      }
          when at != null =>
        Unsent(
          text: text,
          key: key,
          at: at,
          tutor: tutor,
          opening: json['opening'] as String?,
        ),
      _ => null,
    };
  }

  final String text, key, tutor;
  final DateTime at;

  /// The key of the tutor's first line it answers.
  final String? opening;

  Map<String, dynamic> toJson() => {
    'text': text,
    'key': key,
    'at': at.toUtc().toIso8601String(),
    'tutor': tutor,
    'opening': ?opening,
  };
}
