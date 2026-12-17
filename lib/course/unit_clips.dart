import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../tutors/tutors.dart';

/// A recorded word or dialogue line of a unit (the course, 2026-12-17), in
/// one tutor's voice: `assets/audio/units/<tutor>/<topic>/<w|l>_<id>.m4a`,
/// made from its master by tools/audio/build_clips.py.
@immutable
class UnitClip {
  const UnitClip({
    required this.tutor,
    required this.key,
    required this.length,
    this.starts,
    this.face = false,
  });

  /// Whose voice it is (a tutor's id).
  final String tutor;

  /// `<topic>/w_<word id>` or `<topic>/l_<line id>`.
  final String key;

  final Duration length;

  /// When each word of the line as shown starts, in ms into the clip (split
  /// at spaces, as `SpokenText.words` splits it); null for a word, or a line
  /// whose words couldn't be timed.
  final List<int>? starts;

  /// It has its frames (`.frames`), so a tutor's face can speak it.
  final bool face;

  /// The path under `assets/`.
  String get asset => 'audio/units/$tutor/$key.m4a';

  @override
  bool operator ==(Object other) =>
      other is UnitClip && other.tutor == tutor && other.key == key;

  @override
  int get hashCode => Object.hash(tutor, key);

  @override
  String toString() => 'UnitClip($tutor/$key)';
}

/// The units' recordings: which words and lines can be heard, and in whose
/// voice (the course, 3.4).
///
/// Every word and line is recorded per tutor. Once both tutors have a line,
/// the learner's own tutor speaks the partner's lines and the other tutor
/// the model of the learner's lines ([line]); until then whoever has it
/// speaks it (Emma's recordings came first: every learner hears her). A
/// word is the learner's tutor's where they have it ([word]).
///
/// What this phone has is read once at start-up ([BundledUnitClips.load],
/// the clips bundled with the app) and kept in [current], so the pages ask
/// synchronously whether something can be heard: a station without its
/// sound is left out, not broken. A download cache can take the bundle's
/// place behind this interface later.
abstract class UnitClips {
  const UnitClips();

  /// [tutor]'s clip of [key]; null if they haven't recorded it.
  UnitClip? of(String tutor, String key);

  /// What this phone has (none until start-up has read it, and in tests).
  static UnitClips current = none;

  static const UnitClips none = _NoClips();

  static String wordKey(String topic, String wordId) => '$topic/w_$wordId';
  static String lineKey(String topic, String lineId) => '$topic/l_$lineId';

  /// The voices, the learner's tutor's first.
  static List<String> _voices(String? tutor) => [
    ?tutor,
    for (final t in Tutors.all)
      if (t.id != tutor) t.id,
  ];

  UnitClip? _first(String key, Iterable<String> voices) {
    for (final voice in voices) {
      if (of(voice, key) case final clip?) return clip;
    }
    return null;
  }

  /// The word [wordId] of [topic]: in the learner's tutor's ([tutor]) voice
  /// if they have it, else another's; null if nobody recorded it.
  UnitClip? word(String topic, String wordId, {String? tutor}) =>
      _first(wordKey(topic, wordId), _voices(tutor));

  /// The line [lineId] of [topic]: a [partner]'s line in the learner's
  /// tutor's voice, the learner's own line (its model) in another tutor's,
  /// where both have it; else whoever has it; null if nobody did.
  UnitClip? line(
    String topic,
    String lineId, {
    required bool partner,
    String? tutor,
  }) {
    final voices = _voices(tutor);
    return _first(
      lineKey(topic, lineId),
      partner ? voices : [...voices.skip(1), ...voices.take(1)],
    );
  }

  /// Whether every line in [lineIds] of [topic] can be heard.
  bool hasLines(String topic, Iterable<String?> lineIds) =>
      lineIds.isNotEmpty &&
      lineIds.every(
        (id) => id != null && _first(lineKey(topic, id), _voices(null)) != null,
      );

  /// Whether the word [wordId] of [topic] can be heard.
  bool hasWord(String topic, String? wordId) =>
      wordId != null && word(topic, wordId) != null;
}

class _NoClips extends UnitClips {
  const _NoClips();

  @override
  UnitClip? of(String tutor, String key) => null;
}

/// The clips bundled with the app: each tutor's `index.json` in
/// `assets/audio/units/<tutor>/` (build_clips.py writes it), with every
/// clip's length and a line's word starts.
class BundledUnitClips extends UnitClips {
  BundledUnitClips(this._clips);

  /// tutor → key → clip.
  final Map<String, Map<String, UnitClip>> _clips;

  /// Every tutor's index; a tutor without one (not recorded yet) has none.
  static Future<BundledUnitClips> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final clips = <String, Map<String, UnitClip>>{};
    for (final tutor in Tutors.all) {
      try {
        final json = await assets.loadString(indexOf(tutor.id), cache: false);
        clips[tutor.id] = parse(tutor.id, jsonDecode(json));
      } catch (_) {
        // Not recorded (or not readable): this tutor says none of them.
      }
    }
    return BundledUnitClips(clips);
  }

  /// Where [tutor]'s index is, under the bundle.
  static String indexOf(String tutor) => 'assets/audio/units/$tutor/index.json';

  /// The clips an index lists; anything it can't read is left out.
  static Map<String, UnitClip> parse(String tutor, Object? json) {
    final clips = json is Map ? json['clips'] : null;
    if (clips is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in clips.entries)
        if (key is String && value is Map && value['ms'] is int)
          key: UnitClip(
            tutor: tutor,
            key: key,
            length: Duration(milliseconds: value['ms'] as int),
            face: value['face'] == true,
            starts: switch (value['starts']) {
              final List<dynamic> s when s.every((v) => v is int) =>
                List<int>.unmodifiable(s.cast<int>()),
              _ => null,
            },
          ),
    };
  }

  /// How many clips [tutor] has.
  int countOf(String tutor) => _clips[tutor]?.length ?? 0;

  @override
  UnitClip? of(String tutor, String key) => _clips[tutor]?[key];
}
