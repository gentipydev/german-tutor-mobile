import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/line_player.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

/// A silent clip that notes what it's asked and runs its cues on the clock.
class _Clip extends VoiceClip {
  _Clip(super.asset, super.lipSync, {super.track, this.loading});

  final Completer<bool>? loading;
  final calls = <String>[];
  final _timers = <Timer>[];

  @override
  Future<bool> load() async {
    calls.add('load');
    return await loading?.future ?? true;
  }

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    calls.add('play');
    for (final cue in cues) {
      _timers.add(Timer(cue.at, cue.run));
    }
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    for (final t in _timers) {
      t.cancel();
    }
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    for (final t in _timers) {
      t.cancel();
    }
  }
}

const _a = OnboardingLine(
  text: 'Genau!',
  clip: 'audio/test/a.wav',
  end: 400,
  mouth: VisemeTrack([(0, TutorViseme.open), (380, TutorViseme.wide)]),
);
const _b = OnboardingLine(
  text: 'Richtig!',
  clip: 'audio/test/b.wav',
  end: 500,
  mouth: VisemeTrack([(0, TutorViseme.open), (480, TutorViseme.wide)]),
);

void main() {
  late TutorLipSync lipSync;
  late List<_Clip> made;
  Completer<bool>? nextLoading;

  LinePlayer player() => LinePlayer(
    lines: const [_a, _b],
    lipSync: lipSync,
    alive: () => true,
    onFace: (_) {},
    voice: (asset, lipSync, {track}) {
      final clip = _Clip(asset, lipSync, track: track, loading: nextLoading);
      made.add(clip);
      return clip;
    },
  );

  setUp(() {
    lipSync = TutorLipSync();
    made = [];
    nextLoading = null;
  });

  _Clip clipOf(String asset) => made.lastWhere((c) => c.asset == asset);

  testWidgets('a released line loads afresh and still plays its moments', (
    tester,
  ) async {
    final lines = player();
    lines.load(_a);
    await tester.pump();
    expect(lines.held, 1);
    final first = clipOf(_a.clip);
    lines.release(_a);
    await tester.pump();
    expect(first.calls, contains('dispose'));
    expect(lines.held, 0);
    final fresh = clipOf(_a.clip);
    expect(identical(fresh, first), isFalse);

    var ready = false;
    lines.ready(_a).then((v) => ready = v);
    await tester.pump();
    expect(ready, isTrue);
    expect(fresh.calls, ['load']);

    var reached = false;
    lines.say(_a, true, [(at: 200, run: () => reached = true, sure: true)]);
    expect(lines.voicing, isTrue);
    await tester.pump(const Duration(milliseconds: 450));
    expect(fresh.calls, ['load', 'play']);
    expect(reached, isTrue);
    expect(lines.voicing, isFalse, reason: 'its end cue ran');
    lines.dispose();
  });

  testWidgets('the line his voice is in is never released', (tester) async {
    final lines = player();
    lines.load(_a);
    await tester.pump();
    lines.say(_a, true, const []);
    final playing = clipOf(_a.clip);
    lines.release(_a);
    expect(playing.calls, isNot(contains('dispose')));
    expect(identical(clipOf(_a.clip), playing), isTrue);
    lines.dispose();
  });

  testWidgets("a released clip's late load doesn't count for the fresh one", (
    tester,
  ) async {
    final slow = nextLoading = Completer<bool>();
    final lines = player();
    nextLoading = null;
    lines.load(_a);
    lines.release(_a);
    slow.complete(true);
    await tester.pump();
    expect(lines.held, 0);
    var ready = false;
    lines.ready(_a).then((v) => ready = v);
    await tester.pump();
    expect(ready, isTrue);
    expect(clipOf(_a.clip).calls, ['load']);
    lines.dispose();
  });

  testWidgets('queued lines load one after another, after the prefetch', (
    tester,
  ) async {
    final lines = player();
    lines.prefetch(const [_a]);
    lines.queue(const [_b]);
    await tester.pump();
    expect(clipOf(_a.clip).calls, ['load']);
    expect(clipOf(_b.clip).calls, ['load']);
    var settled = false;
    lines.settled.then((_) => settled = true);
    await tester.pump();
    expect(settled, isTrue);
    expect(lines.held, 2);
    lines.dispose();
  });
}
