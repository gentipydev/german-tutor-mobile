// Every recorded clip as the recorder's build leaves it (2026-12-10, the
// clean pass: german-tutor-backend/scripts/record_greetings.py), read from its
// WAV master in audio_masters/ (the app plays the AAC made from it,
// test/audio/clip_files_test.dart): one loudness
// from the first greeting to the last placement line, no pause over 550 ms,
// soft ends, nothing near full scale.
//
// What this can't see is checked by tools/face_check/voice_clean_2026_12_10/
// audit.py: the stream's seams, mouth clicks in pauses, and what a speech
// recogniser hears.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';

import '../audio/masters.dart';

/// The recorder's LEVEL: the speech RMS every clip is brought to.
const _level = 2540.1;

/// The recorder's MAX_PAUSE_MS.
const _longestPauseMs = 550;

class _Clip {
  _Clip(String asset) {
    final (rate, bytes) = pcm16MonoFromWav(masterBytes(asset));
    this.rate = rate;
    samples = Int16List.sublistView(bytes);
  }

  late final int rate;
  late final Int16List samples;

  /// The RMS of each 10 ms frame from sample [from] to [to].
  List<double> frames([int from = 0, int? to]) {
    final size = rate ~/ 100;
    final end = to ?? samples.length;
    return [
      for (var i = from; i + size <= end; i += size)
        math.sqrt(
          samples
                  .sublist(i, i + size)
                  .fold<double>(0, (sum, v) => sum + v * v) /
              size,
        ),
    ];
  }

  /// Which frames count as sound: above 8 % of the 95th percentile, as the
  /// recorder and the guards read it.
  static List<bool> loud(List<double> rms) {
    final sorted = [...rms]..sort();
    final floor = sorted[((rms.length - 1) * 0.95).floor()] * 0.08;
    return [for (final r in rms) r > floor];
  }

  /// The RMS of the frames that count as sound, in dB against [_level].
  static double levelDb(List<double> rms) {
    final mask = loud(rms);
    var sum = 0.0, n = 0;
    for (var i = 0; i < rms.length; i++) {
      if (mask[i]) {
        sum += rms[i] * rms[i];
        n++;
      }
    }
    return 20 * math.log(math.sqrt(sum / n) / _level) / math.ln10;
  }
}

void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _clips(tutor));
  }
}

void _clips(Tutor tutor) {
  final lines = tutor.lines, greetings = tutor.lines.greetings.all;
  final clips = <String>[
    for (final g in greetings) g.clip,
    lines.welcome.clip,
    for (final l in lines.onboarding.all) l.clip,
    for (final l in lines.mic.all) l.clip,
    for (final l in lines.placement.all) l.clip,
    for (final l in lines.warmUp.all) l.clip,
  ];

  // The carousel's: each greeting without the invitation, and that alone.
  final alone = [for (final g in greetings) g.aloneClip, lines.invitation.clip];

  test('there are 78 of them, each its own file', () {
    expect(clips.toSet(), hasLength(78));
  });

  test('every recording in their folder is one a page says, and the other '
      'way round', () {
    final folder = 'assets/${tutor.clips}';
    final there = {
      for (final part in [
        'greetings',
        'onboarding',
        'mic',
        'placement',
        'warmup',
      ])
        for (final file in Directory('$folder/$part').listSync(recursive: true))
          if (file.path.endsWith('.m4a')) file.path,
    };
    expect(there, {
      for (final clip in [...clips, ...alone]) 'assets/$clip',
    });
    final masters = {
      for (final part in [
        'greetings',
        'onboarding',
        'mic',
        'placement',
        'warmup',
      ])
        for (final file in Directory(
          masterOf('${tutor.clips}/$part/x.m4a').replaceFirst('/x.wav', ''),
        ).listSync(recursive: true))
          if (file.path.endsWith('.wav')) file.path,
    };
    expect(masters, {
      for (final clip in [...clips, ...alone]) masterOf(clip),
    });
  });

  for (final asset in [...clips, ...alone]) {
    test('$asset: one loudness, soft ends, no long pause', () {
      final clip = _Clip(asset);
      expect(clip.rate, 24000);
      final rms = clip.frames();
      expect(_Clip.levelDb(rms).abs(), lessThan(0.5), reason: 'its loudness');
      final peak = clip.samples.fold<int>(0, (m, v) => math.max(m, v.abs()));
      expect(peak, lessThanOrEqualTo((0.9 * 32767).ceil()), reason: 'its peak');
      // It comes in from nothing and dies away to nothing (the recorder's
      // fades), so starting or cutting it can't click.
      final edge = clip.rate ~/ 1000;
      for (var i = 0; i < edge; i++) {
        expect(clip.samples[i].abs(), lessThan(40), reason: 'its start');
        expect(
          clip.samples[clip.samples.length - 1 - i].abs(),
          lessThan(40),
          reason: 'its end',
        );
      }
      // No pause longer than the recorder leaves.
      final mask = _Clip.loud(rms);
      final first = mask.indexOf(true), last = mask.lastIndexOf(true);
      var quiet = 0;
      for (var i = first; i <= last; i++) {
        quiet = mask[i] ? 0 : quiet + 1;
        expect(
          quiet * 10,
          lessThanOrEqualTo(_longestPauseMs),
          reason: 'a pause at ${i * 10} ms',
        );
      }
    });
  }

  // A greeting's clip is two takes: both as loud as every other clip, so the
  // first thing he says is neither louder nor quieter than what follows.
  for (final g in greetings) {
    test('${g.clip}: the greeting and the invitation are equally loud', () {
      final clip = _Clip(g.clip);
      final cut = g.inviteAt * clip.rate ~/ 1000;
      expect(_Clip.levelDb(clip.frames(0, cut)).abs(), lessThan(0.5));
      expect(_Clip.levelDb(clip.frames(cut)).abs(), lessThan(0.5));
    });
  }
}
