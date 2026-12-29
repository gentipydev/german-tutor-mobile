// The units' recordings as the app ships them (the course, phase 2,
// 2026-12-17; german-tutor-backend/scripts/record_units.py, then
// tools/audio/build_clips.py): every word and line of the recorded units in
// Emma's voice, each line with its word times and its frames (a face speaks it in
// Probe), each word without (only heard), all under the size the course
// allows.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/live/clip_frames.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';

import '../course/fake_sound.dart'
    show fixtureClipTexts, notRecorded, recordedClipTexts;
import 'masters.dart';

/// All the units' audio together stays under this (3.4).
const _limit = 8 * 1000 * 1000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final texts = recordedClipTexts();
  final index = jsonDecode(
    File('assets/audio/units/emma/index.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final clips = BundledUnitClips.parse('emma', index);

  test('every word and line of a recorded unit has Emma\'s recording, and '
      'nothing else is there', () {
    expect(texts, hasLength(196));
    expect(texts.keys.where((k) => k.contains('/w_')), hasLength(92));
    expect(clips.keys.toSet(), texts.keys.toSet());
  });

  test('the units not recorded yet are units of the course, without a single '
      'recording', () {
    final units = {
      for (final key in fixtureClipTexts().keys) key.split('/')[0],
    };
    expect(units, containsAll(notRecorded));
    expect(units.difference(notRecorded), hasLength(12));
    expect(
      clips.keys.where((key) => notRecorded.contains(key.split('/').first)),
      isEmpty,
    );
  });

  test('a word is only heard: no frames, no word times', () {
    for (final MapEntry(:key, :value) in clips.entries) {
      if (!key.contains('/w_')) continue;
      expect(value.face, isFalse, reason: key);
      expect(value.starts, isNull, reason: key);
      expect(
        File('assets/${FramesFile.pathOf(value.asset)}').existsSync(),
        isFalse,
        reason: key,
      );
    }
  });

  test('a line has its frames and a start for each word as shown, in '
      'order, within the clip', () {
    for (final MapEntry(:key, :value) in clips.entries) {
      if (!key.contains('/l_')) continue;
      expect(value.face, isTrue, reason: key);
      expect(
        File('assets/${FramesFile.pathOf(value.asset)}').existsSync(),
        isTrue,
        reason: key,
      );
      final starts = value.starts;
      expect(starts, isNotNull, reason: '$key has no word times');
      expect(
        starts,
        hasLength(SpokenText.words(texts[key]!).length),
        reason: key,
      );
      for (var i = 1; i < starts!.length; i++) {
        expect(starts[i], greaterThanOrEqualTo(starts[i - 1]), reason: key);
      }
      // The first word early on (the clip starts 60 ms before its sound),
      // the last before the end.
      expect(starts.first, lessThan(600), reason: key);
      expect(starts.last, lessThan(value.length.inMilliseconds), reason: key);
    }
  });

  test('lengths are sane, and the index says the master\'s', () {
    for (final MapEntry(:key, :value) in clips.entries) {
      final ms = value.length.inMilliseconds;
      final word = key.contains('/w_');
      expect(
        ms,
        word ? inInclusiveRange(350, 2500) : inInclusiveRange(700, 9000),
        reason: key,
      );
      final (rate, pcm) = pcm16MonoFromWav(masterBytes(value.asset));
      expect(ms, ((pcm.lengthInBytes ~/ 2) * 1000 / rate).round(), reason: key);
    }
  });

  test('all of it together is under 8 MB', () {
    final size = Directory('assets/audio/units')
        .listSync(recursive: true)
        .whereType<File>()
        .fold<int>(0, (n, f) => n + f.lengthSync());
    expect(size, lessThan(_limit));
  });
}
