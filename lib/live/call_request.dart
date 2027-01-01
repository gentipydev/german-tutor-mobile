import 'package:flutter/foundation.dart';

/// One conversation with the tutor, asked for from anywhere in the app
/// (`PlaceHost.call`). With nothing in it: a free one.
@immutable
class CallRequest {
  const CallRequest({
    this.topic,
    this.mission = false,
    this.play,
    this.item,
    this.round,
    this.title,
    this.phrases = const [],
  });

  /// The topic it is about (`?topic=`), by its id.
  final String? topic;

  /// It is that topic's Sprechzeit (`?mode=mission`): a role play with one
  /// goal and a time limit.
  final bool mission;

  /// A conversation with a script of its own (`?play=appointments&item=…`):
  /// the feature that has it, by its name, and which one of its.
  final String? play, item;

  /// Which of its rounds, where a [play] has some (`&round=2`). Beside [item],
  /// which also says where its page opens after the call.
  final int? round;

  /// What it is, under the tutor until it starts; in English for A0–A1.
  final ({String de, String en})? title;

  /// The sentences to use in it, where its result says only their numbers
  /// (a [play]'s own: the backend doesn't keep the words).
  final List<({String de, String en})> phrases;

  @override
  bool operator ==(Object other) =>
      other is CallRequest &&
      other.topic == topic &&
      other.mission == mission &&
      other.play == play &&
      other.item == item &&
      other.round == round &&
      other.title == title &&
      listEquals(other.phrases, phrases);

  @override
  int get hashCode => Object.hash(
    topic,
    mission,
    play,
    item,
    round,
    title,
    Object.hashAll(phrases),
  );

  @override
  String toString() =>
      'CallRequest(topic: $topic, mission: $mission, play: $play, '
      'item: $item, round: $round)';
}
