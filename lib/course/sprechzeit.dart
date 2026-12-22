import 'package:flutter/foundation.dart';

import '../cheatsheet/cheat_sheet_items.dart';
import '../topics/topic_models.dart';
import 'allowance.dart';

/// A unit's Sprechzeit (the course, phase 3): the same situation as its
/// dialogue, live with the tutor, with one goal and a time limit. Started
/// from Fertig, the unit's card, Heute and the orb stage; the backend gives
/// the call the mission's instructions (`/v1/live?topic=…&mode=mission`).
class SprechzeitOffer {
  const SprechzeitOffer({required this.topic, required this.minutes});

  final Topic topic;

  /// How long it lasts, in whole minutes: the level's, or what is left
  /// today when that is less.
  final int minutes;

  /// "Sprechzeit · 4 Min." (a card's title).
  String get title => label(minutes);

  /// "Sprechzeit: Beim Bäcker · 4 Min." (the orb stage's offer).
  String get line => 'Sprechzeit: ${topic.titleDe} · $minutes Min.';
  String get lineEn =>
      'Speaking time: ${topic.titleEn.isEmpty ? topic.titleDe : topic.titleEn}'
      ' · $minutes min.';

  static String label(int minutes) => 'Sprechzeit · $minutes Min.';

  /// A level's Sprechzeit before the backend has said (its defaults).
  static int defaultMinutes(TopicLevel level) => switch (level) {
    TopicLevel.a0 => 3,
    TopicLevel.a1 => 4,
    _ => 5,
  };

  /// Its length for [topic] now: the allowance's, else the level's.
  static int minutesFor(Topic topic, LiveAllowance? allowance, DateTime now) =>
      allowance?.missionMinutesAt(now) ?? defaultMinutes(topic.level);

  /// The Sprechzeit the orb stage offers first: the first unit, in course
  /// order, whose stations are done and whose Sprechzeit isn't; none while
  /// the day's minutes are used up.
  static SprechzeitOffer? next(
    List<Topic> units,
    LiveAllowance? allowance,
    DateTime now,
  ) {
    if (allowance != null && !allowance.canStartAt(now)) return null;
    for (final unit in units) {
      if (unit.hasSprechzeit && unit.finished && !unit.sprechzeitDone) {
        return SprechzeitOffer(
          topic: unit,
          minutes: minutesFor(unit, allowance, now),
        );
      }
    }
    return null;
  }

  /// The unit's three phrases as the Spickzettel's first items in its
  /// Sprechzeit, each with a line of the unit's dialogue that uses it
  /// ([detail], when the phone has it) or its meaning.
  static List<CheatSheetItem> sheetItems(Topic topic, TopicDetail? detail) {
    final mission = topic.course?.mission;
    if (mission == null) return const [];
    final said = [
      for (final line in detail?.dialogue?.lines ?? const <DialogueLine>[])
        if (!line.partner) (line.said, line.saidEn),
    ];
    return [
      for (final p in mission.phrases)
        PhraseItem(
          phrase: Said(p.de, p.en),
          example: switch (said.where((s) => uses(p.de, s.$1)).firstOrNull) {
            (final de, final en) => Said(de, en),
            null => Said(p.de, p.en),
          },
        ),
    ];
  }

  /// Whether [text] uses [phrase]: its words in order ("…" is the slot).
  static bool uses(String phrase, String text) {
    final want = _words(phrase);
    final got = _words(text);
    if (want.isEmpty) return false;
    for (var i = 0; i <= got.length - want.length; i++) {
      var j = 0;
      while (j < want.length && got[i + j] == want[j]) {
        j++;
      }
      if (j == want.length) return true;
    }
    return false;
  }

  static List<String> _words(String text) => [
    for (final m in RegExp(
      r"[\p{L}\p{N}]+(?:['’][\p{L}]+)*",
      unicode: true,
    ).allMatches(text))
      m.group(0)!.toLowerCase(),
  ];
}

/// How a call the backend ended, or refused, is said under the orb: calm,
/// never an error.
abstract final class CallEndings {
  static const limit = 'Die Zeit ist um. Gut gemacht!';
  static const limitEn = "Time's up. Well done!";
  static const idle = 'Das Gespräch ist zu Ende.';
  static const idleEn = 'The conversation has ended.';
  static const lost = 'Die Verbindung ist weg.';
  static const lostEn = 'The connection was lost.';
  static const dropped = '$lost Tippe, um weiterzureden.';
  static const droppedEn = '$lostEn Tap to carry on.';

  /// What the page says for [reason] ("limit", "idle", "allowance", or the
  /// app's own "dropped" and "left"). The
  /// day's minutes running out ends a call as its own time does: warmly;
  /// the minutes' offer says they're back tomorrow (2026-12-18).
  static (String, String) of(String reason) => switch (reason) {
    'idle' || 'left' => (idle, idleEn),
    'dropped' => (dropped, droppedEn),
    _ => (limit, limitEn),
  };

  /// The same on the call's card, which lies over the orb: nothing to tap.
  static (String, String) onCard(String reason) =>
      reason == 'dropped' ? (lost, lostEn) : of(reason);
}

/// What Fertig needs to lead a unit on to the tutor (the course, phase 3):
/// Probe (free, offline) and the Sprechzeit (live, limited). The gate makes
/// it; the Themen page hands it down.
class SpeakingBridge {
  const SpeakingBridge({
    required this.tutorId,
    required this.tutorName,
    required this.onSprechzeit,
    this.onProbe,
    this.allowance,
    this.offline,
  });

  /// The learner's tutor: Probe is there where they recorded the lines.
  final String tutorId;
  final String tutorName;

  /// "Sprechzeit · 4 Min.": the Themen page goes, the tutor page comes and
  /// the call starts by itself.
  final ValueChanged<Topic> onSprechzeit;

  /// "Probe mit Emma": the dialogue spoken with the tutor's recordings, on
  /// the tutor page. Null: no Probe yet.
  final ValueChanged<Topic>? onProbe;

  /// The learner's live minutes as the phone has them (null: not known, or
  /// no limits).
  final LiveAllowance? Function()? allowance;

  /// Whether the backend can't be reached now: the Sprechzeit needs it.
  final bool Function()? offline;

  /// Whether Probe is there for [topic] (its lines recorded by the tutor).
  bool probeFor(Topic topic) =>
      onProbe != null &&
      topic.course != null &&
      topic.probeVoices.contains(tutorId);
}
