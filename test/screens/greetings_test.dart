import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_analyzer.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

/// Shapes the mouth makes while talking (not resting or closed).
const _talking = {
  TutorViseme.open,
  TutorViseme.wide,
  TutorViseme.round,
  TutorViseme.fv,
  TutorViseme.tongue,
  TutorViseme.sh,
  TutorViseme.ee,
};

/// A clip's 10 ms frames, and what counts as sound in it: louder than 8 %
/// of its loud end (95th percentile).
class _Clip {
  _Clip(String asset)
    : frames = VoiceClip.analyse(File('assets/$asset').readAsBytesSync()) {
    final sorted = [for (final f in frames) f.rms]..sort();
    final floor = sorted[(sorted.length * 0.95).floor()] * 0.08;
    loud = [for (final f in frames) f.rms > floor];
  }

  final List<VoiceFrame> frames;
  late final List<bool> loud;

  static final frameMs = VoiceAnalyzer.frame.inMilliseconds;

  int get length => frames.length * frameMs;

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
  bool quietFor(int fromMs, int toMs) => !loud
      .sublist(fromMs ~/ frameMs, (toMs ~/ frameMs).clamp(0, frames.length))
      .contains(true);
}

/// The checks every hand-timed mouth must pass against its clip.
void _fitsItsClip(
  _Clip clip,
  VisemeTrack mouth, {
  TutorViseme last = TutorViseme.closed,
}) {
  final frames = clip.frames, loud = clip.loud;
  TutorViseme shapeAt(int i) =>
      mouth.at(Duration(milliseconds: i * _Clip.frameMs));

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
        if (loud[i] && shapeAt(i) == TutorViseme.rest) i * _Clip.frameMs,
    ];
    expect(resting, isEmpty, reason: 'ms with sound but no shape');
  });

  test('it only talks near sound (within 100 ms)', () {
    const near = 10; // frames
    final talkingInSilence = <int>[];
    for (var i = 0; i < frames.length; i++) {
      if (!_talking.contains(shapeAt(i))) continue;
      final from = (i - near).clamp(0, frames.length - 1);
      final to = (i + near).clamp(0, frames.length - 1);
      if (!loud.sublist(from, to + 1).contains(true)) {
        talkingInSilence.add(i * _Clip.frameMs);
      }
    }
    expect(talkingInSilence, isEmpty, reason: 'ms of talking in silence');
  });

  test('it is mostly open while he talks (closures are short)', () {
    var sound = 0, shut = 0;
    for (var i = 0; i < frames.length; i++) {
      if (!loud[i]) continue;
      sound++;
      final s = shapeAt(i);
      if (s == TutorViseme.closed || s == TutorViseme.bmp) shut++;
    }
    expect(shut / sound, lessThan(0.25));
  });
}

void main() {
  test('the greeting follows the time of day', () {
    Greeting at(int hour) => greetingFor(DateTime(2026, 11, 29, hour));
    expect(at(4).text, 'Na, noch wach?');
    expect(at(5).text, 'Guten Morgen!');
    expect(at(10).text, 'Guten Morgen!');
    expect(at(11).text, 'Hallo!');
    expect(at(17).text, 'Hallo!');
    expect(at(18).text, 'Guten Abend!');
    expect(at(23).text, 'Guten Abend!');
    expect(at(0).text, 'Na, noch wach?');
  });

  // The tracks and the moments are timed by hand to these exact recordings.
  // If a take is re-recorded, or the pause changes, these fail until
  // greetings.dart is re-timed.
  for (final greeting in Greeting.all) {
    group(greeting.clip, () {
      final clip = _Clip(greeting.clip);
      final frames = clip.frames, near = clip.near, onset = clip.onset;
      final offset = clip.offset, quietFor = clip.quietFor;
      int invitation(int ms) => greeting.inviteAt + ms;

      _fitsItsClip(clip, greeting.mouth);

      test('"Ich bin Nico." starts at introAt, after a pause', () {
        expect(near(greeting.introAt, onset), isNotEmpty);
        expect(quietFor(greeting.introAt - 150, greeting.introAt - 10), isTrue);
      });

      test('the invitation starts at inviteAt, after a pause', () {
        expect(
          quietFor(greeting.inviteAt - 250, greeting.inviteAt + 50),
          isTrue,
        );
        expect(near(invitation(55), onset), isNotEmpty, reason: 'its hummed M');
      });

      test('"Google" and "Facebook" start where the screen says', () {
        expect(near(invitation(Invitation.google), onset), isNotEmpty);
        // The f is a hiss, quiet but high: its share of the top band jumps.
        bool hiss(int i) =>
            frames[i].bands[4] > 0.3 && frames[i - 1].bands[4] < 0.15;
        expect(near(invitation(Invitation.facebook), hiss), isNotEmpty);
      });

      test('"an," ends at lookBack, then a pause; "sprechen." ends it', () {
        expect(near(invitation(Invitation.lookBack), offset), isNotEmpty);
        final pause = invitation(Invitation.lookBack) + 20;
        expect(quietFor(pause, pause + 250), isTrue);
        expect(near(invitation(Invitation.end), offset), isNotEmpty);
        expect(quietFor(invitation(Invitation.end) + 30, clip.length), isTrue);
      });
    });
  }

  group(Welcome.clip, () {
    final clip = _Clip(Welcome.clip);

    _fitsItsClip(clip, Welcome.mouth, last: TutorViseme.wide);

    test('he starts at once, so his voice comes with the words', () {
      expect(clip.loud.indexOf(true) * _Clip.frameMs, lessThanOrEqualTo(100));
    });

    test('the z, the w and the k are where his mouth shapes them', () {
      int first(TutorViseme shape) =>
          Welcome.mouth.keys.firstWhere((key) => key.$2 == shape).$1;
      // The z's s is a hiss: its share of the top band jumps.
      bool hiss(int i) =>
          clip.frames[i].bands[4] > 0.3 && clip.frames[i - 1].bands[4] < 0.15;
      expect(clip.near(first(TutorViseme.tongue), hiss), isNotEmpty);
      expect(clip.near(first(TutorViseme.fv), clip.onset), isNotEmpty);
      // The lips round as the k closes, the sound dropping out.
      expect(clip.near(first(TutorViseme.round), clip.offset), isNotEmpty);
    });

    test('"willkommen." ends at end, then he is quiet', () {
      expect(clip.near(Welcome.end, clip.offset), isNotEmpty);
      expect(clip.quietFor(Welcome.end + 30, clip.length), isTrue);
    });
  });
}
