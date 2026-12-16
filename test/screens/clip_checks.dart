// The checks every hand-timed mouth must pass against its recording, shared
// by the greetings' and onboarding's guard tests.

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_analyzer.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

import '../audio/masters.dart';

/// Shapes the mouth makes while talking (not resting or closed).
const talkingShapes = {
  TutorViseme.open,
  TutorViseme.wide,
  TutorViseme.round,
  TutorViseme.fv,
  TutorViseme.tongue,
  TutorViseme.sh,
  TutorViseme.ee,
};

/// A clip's 10 ms frames, read from its WAV master (the frames the app
/// ships with it: test/audio/clip_files_test.dart), and what counts as sound
/// in it: louder than 8 % of its loud end (95th percentile).
class ClipFrames {
  ClipFrames(String asset) : frames = VoiceClip.analyse(masterBytes(asset)) {
    final sorted = [for (final f in frames) f.rms]..sort();
    final floor = sorted[(sorted.length * 0.95).floor()] * 0.08;
    loud = [for (final f in frames) f.rms > floor];
    faintHiss = [for (final f in frames) f.zcr > 0.4 && f.rms > floor * 0.25];
  }

  final List<VoiceFrame> frames;
  late final List<bool> loud;

  /// Too soft to count as sound, but noise well above a pause's silence: a
  /// voiceless f ("Perfekt", "Schritt für") hisses so for 80 ms or more, a
  /// pause for 30 ms at most, as a t dies away.
  late final List<bool> faintHiss;

  static final frameMs = VoiceAnalyzer.frame.inMilliseconds;

  int get length => frames.length * frameMs;

  /// Where the last sound ends, in ms (the start of the first quiet frame
  /// after it).
  int get soundEnd => (loud.lastIndexOf(true) + 1) * frameMs;

  /// Frames within [slack] ms of [ms] where [edge] holds for frame i.
  List<int> near(int ms, bool Function(int i) edge, {int slack = 30}) => [
    for (
      var i = ((ms - slack) / frameMs).floor().clamp(1, frames.length - 1);
      i <= ((ms + slack) / frameMs).ceil().clamp(1, frames.length - 1);
      i++
    )
      if (edge(i)) i * frameMs,
  ];
  bool onset(int i) => loud[i] && !loud[i - 1];
  bool offset(int i) => !loud[i] && loud[i - 1];

  /// A hiss starting (s, z, f, sch): noise crosses zero far more often than
  /// a voiced sound (above 0.2 per sample against under 0.1), and it wasn't
  /// two frames before.
  bool hiss(int i) => i >= 2 && frames[i].zcr > 0.2 && frames[i - 2].zcr < 0.15;

  bool quietFor(int fromMs, int toMs) => !loud
      .sublist(
        (fromMs ~/ frameMs).clamp(0, frames.length),
        (toMs ~/ frameMs).clamp(0, frames.length),
      )
      .contains(true);
}

/// The pauses in a clip: quiet for [least] ms or more, with sound on both
/// sides, and not a soft voiceless consonant ([ClipFrames.faintHiss]).
List<(int, int)> pausesIn(ClipFrames clip, {int least = 120}) {
  const consonant = 80; // ms
  final pauses = <(int, int)>[];
  final first = clip.loud.indexOf(true);
  final last = clip.loud.lastIndexOf(true);
  for (var i = first; i <= last; i++) {
    if (clip.loud[i]) continue;
    final end = clip.loud.indexOf(true, i);
    var run = 0, longest = 0;
    for (var k = i; k < end; k++) {
      run = clip.faintHiss[k] ? run + ClipFrames.frameMs : 0;
      if (run > longest) longest = run;
    }
    final ms = (end - i) * ClipFrames.frameMs;
    if (ms >= least && longest < consonant) {
      pauses.add((i * ClipFrames.frameMs, end * ClipFrames.frameMs));
    }
    i = end;
  }
  return pauses;
}

/// The checks every hand-timed mouth must pass against its clip, as tests.
///
/// [last] is the shape the track ends in: the one his mood's mouth takes
/// over from when the clip lets go. Once the voice has ended it may hold to
/// the clip's end (a smile held with no sound), as long as it starts
/// within 100 ms of the end of the sound.
///
/// [shutShare] is how much of his talking may be with his lips together: a
/// line that hums ("Hmm…", lips closed) may need more than speech does.
void fitsItsClip(
  ClipFrames clip,
  VisemeTrack mouth, {
  TutorViseme last = TutorViseme.closed,
  double shutShare = 0.25,
}) {
  final frames = clip.frames, loud = clip.loud;
  const near = 10; // frames: 100 ms
  TutorViseme shapeAt(int i) =>
      mouth.at(Duration(milliseconds: i * ClipFrames.frameMs));

  test('its keys are in order, within the clip', () {
    final times = [for (final (ms, _) in mouth.keys) ms];
    expect(times, orderedEquals([...times]..sort()));
    expect(times.toSet(), hasLength(times.length));
    expect(times.first, greaterThanOrEqualTo(0));
    expect(times.last, lessThan(clip.length));
    expect(mouth.keys.last.$2, last);
  });

  test('the mouth never rests while he talks', () {
    final resting = [
      for (var i = 0; i < frames.length; i++)
        if (loud[i] && shapeAt(i) == TutorViseme.rest) i * ClipFrames.frameMs,
    ];
    expect(resting, isEmpty, reason: 'ms with sound but no shape');
  });

  test('it only talks near sound (within 100 ms)', () {
    final lastSound = loud.lastIndexOf(true);
    final talkingInSilence = <int>[];
    for (var i = 0; i < frames.length; i++) {
      final shape = shapeAt(i);
      if (!talkingShapes.contains(shape)) continue;
      // The pose he ends in, held after his voice.
      if (i > lastSound && shape == last) continue;
      final from = (i - near).clamp(0, frames.length - 1);
      final to = (i + near).clamp(0, frames.length - 1);
      if (!loud.sublist(from, to + 1).contains(true)) {
        talkingInSilence.add(i * ClipFrames.frameMs);
      }
    }
    expect(talkingInSilence, isEmpty, reason: 'ms of talking in silence');
  });

  test('it settles into its last shape as his voice ends', () {
    final settles = mouth.keys.last.$1;
    expect(settles, lessThanOrEqualTo(clip.soundEnd + near * 10));
  });

  test('it is mostly open while he talks (closures are short)', () {
    var sound = 0, shut = 0;
    for (var i = 0; i < frames.length; i++) {
      if (!loud[i]) continue;
      sound++;
      final s = shapeAt(i);
      if (s == TutorViseme.closed || s == TutorViseme.bmp) shut++;
    }
    expect(shut / sound, lessThan(shutShare));
  });
}
