import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/read_aloud.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/course/unit_sound.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart' show ChoiceStore;
import 'package:german_tutor_mobile/widgets/spoken_text.dart';

/// Every word and line of the fixture's units (test/topics/topics.json) by
/// clip key, with what it says as shown.
Map<String, String> fixtureClipTexts() {
  final json = jsonDecode(
    File('test/topics/topics.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final out = <String, String>{};
  for (final t in json['topics'] as List) {
    final topic = t as Map<String, dynamic>;
    if (topic['course'] == null) continue;
    for (final step in topic['steps'] as List) {
      final s = step as Map<String, dynamic>;
      if (s['kind'] == 'words') {
        for (final w in s['words'] as List) {
          final word = w as Map<String, dynamic>;
          out['${topic['id']}/w_${word['id']}'] = word['article'] == null
              ? word['de'] as String
              : '${word['article']} ${word['de']}';
        }
      }
      if (s['kind'] == 'dialogue') {
        for (final l in s['lines'] as List) {
          final line = l as Map<String, dynamic>;
          final choices = line['choices'] as List?;
          out['${topic['id']}/l_${line['id']}'] =
              (choices == null ? line['de'] : (choices.first as Map)['de'])
                  as String;
        }
      }
    }
  }
  return out;
}

/// The units whose words and lines nobody has recorded yet (2026-12-28). They
/// are whole without their sound (unit_without_recordings_test.dart). Recorded
/// by german-tutor-backend/scripts/record_units.py, a unit goes from this list,
/// and the tests of the recordings ask for its own.
const notRecorded = {
  'deutschkurs',
  'uhrzeit',
  'wetter',
  'adresse',
  'restaurant',
  'weg',
  'hotel',
  'mein_tag',
  'kleidung',
  'reparatur',
  'urlaub',
  'einladung',
};

/// [fixtureClipTexts] of the units that have been recorded.
Map<String, String> recordedClipTexts() => {
  for (final MapEntry(:key, :value) in fixtureClipTexts().entries)
    if (!notRecorded.contains(key.split('/').first)) key: value,
};

/// Recordings for tests: every word and line of the fixture's units in
/// [tutors]' voices (all of them but [without]; with [only], just those).
/// A word lasts 700 ms; a line 250 ms a word and 400 more, its words
/// starting every 250 ms.
class FakeUnitClips extends UnitClips {
  FakeUnitClips({
    this.tutors = const {'emma'},
    this.without = const {},
    this.only,
  });

  final Set<String> tutors;
  final Set<String> without;
  final Set<String>? only;
  late final Map<String, String> texts = fixtureClipTexts();

  static const wordMs = 700, perWordMs = 250;

  @override
  UnitClip? of(String tutor, String key) {
    if (!tutors.contains(tutor) || without.contains(key)) return null;
    if (only != null && !only!.contains(key)) return null;
    final text = texts[key];
    if (text == null) return null;
    final line = key.contains('/l_');
    final words = SpokenText.words(text).length;
    return UnitClip(
      tutor: tutor,
      key: key,
      length: Duration(milliseconds: line ? words * perWordMs + 400 : wordMs),
      starts: line ? [for (var i = 0; i < words; i++) i * perWordMs] : null,
      face: line,
    );
  }
}

/// A sound that plays in the test's own time: each clip for its length
/// (its cues at their times), whatever is said for [lasts]; one at a time.
class FakeUnitSound implements UnitSound {
  FakeUnitSound({
    this.canSay = false,
    this.tells = false,
    this.lasts = const Duration(milliseconds: 600),
  });

  @override
  bool canSay;

  /// Whether its voice tells the word it says; each takes as long as the
  /// others then.
  final bool tells;

  final _saying = ValueNotifier<SaidLetters?>(null);

  @override
  ValueListenable<SaidLetters?> get saying => _saying;

  final Duration lasts;

  /// Everything played or said, in order (a [UnitClip] or the text).
  final played = <Object>[];
  int stops = 0;

  final _playing = ValueNotifier<Object?>(null);
  final _timers = <Timer>[];
  Completer<bool>? _done;

  @override
  ValueListenable<Object?> get playing => _playing;

  void _end(bool heard) {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    final done = _done;
    _done = null;
    _saying.value = null;
    _playing.value = null;
    if (done != null && !done.isCompleted) done.complete(heard);
  }

  @override
  Future<bool> play(UnitClip clip, {List<ClipCue> cues = const []}) {
    _end(false);
    played.add(clip);
    final done = _done = Completer<bool>();
    _playing.value = clip;
    final sheet = CueSheet(cues);
    for (final cue in cues) {
      _timers.add(
        Timer(cue.at < Duration.zero ? Duration.zero : cue.at, () {
          sheet.reach(cue.at);
        }),
      );
    }
    _timers.add(
      Timer(clip.length, () {
        sheet.reach(null);
        _end(true);
      }),
    );
    return done.future;
  }

  @override
  Future<bool> say(String text) {
    if (!canSay) return Future.value(false);
    _end(false);
    played.add(text);
    final done = _done = Completer<bool>();
    _playing.value = text;
    if (tells) {
      final words = RegExp(r'\S+').allMatches(text).toList();
      for (final (i, word) in words.indexed) {
        _timers.add(
          Timer(lasts * (i / words.length), () {
            _saying.value = (from: word.start, to: word.end);
          }),
        );
      }
    }
    _timers.add(Timer(lasts, () => _end(true)));
    return done.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    _end(false);
  }
}

/// [clips] and [sound] are this phone's for the test (set before the
/// topics are read: a step that is heard is shown only with its sound).
FakeUnitSound useSound({UnitClips? clips, FakeUnitSound? sound}) {
  final before = (UnitClips.current, UnitSound.current);
  final fake = sound ?? FakeUnitSound();
  UnitClips.current = clips ?? FakeUnitClips();
  UnitSound.current = fake;
  addTearDown(() {
    fake.stop();
    UnitClips.current = before.$1;
    UnitSound.current = before.$2;
  });
  return fake;
}

/// Whether finished sentences are read out by themselves in the test: off, as
/// at first, or [on].
ReadAloud useReadAloud({bool on = false, ChoiceStore? store}) {
  final before = ReadAloud.current;
  addTearDown(() => ReadAloud.current = before);
  final aloud = ReadAloud.current = ReadAloud(store);
  if (on) aloud.turn(on: true);
  return aloud;
}
