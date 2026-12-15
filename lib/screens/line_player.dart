import 'dart:async';

import 'package:flutter/foundation.dart';

import '../live/viseme_track.dart';
import '../live/voice_clip.dart';
import '../widgets/tutor_character.dart';
import 'onboarding_lines.dart';
import 'spoken_progress.dart';

/// Makes the clip Nico speaks a line with: the asset path, his mouth and the
/// line's mouth track. [VoiceClip.new] plays the recording; tests pass silent
/// ones.
typedef VoiceMaker = VoiceClip Function(
  String asset,
  TutorLipSync lipSync, {
  VisemeTrack? track,
});

/// Something to do [at] ms into a line. [sure]: the page depends on it, so a
/// stall timer backs it up.
typedef LineMoment = ({int at, VoidCallback run, bool sure});

/// Nico's recorded lines on a page, as onboarding plays them
/// (`OnboardingScreen`, which keeps its own copy of the same rules): each
/// line's clip, loaded ahead in the order they may be needed; the line said
/// with what it times run off the recording's own position (or the page's
/// clock if his voice can't play); his voice stopped with his lips closed
/// first; and the page's timers, the line's ones dropped when it's cut short.
///
/// Every load starts in [prefetch], [queue] or [ready]; [settled] says when
/// they are all through. The mic page opens the mic only after that: on iOS
/// a clip's load sets the sound for the whole app, under an open mic.
///
/// A page with many lines (the placement check) keeps only the ones it may
/// need next loaded: [release] lets one go, and it loads afresh when it's
/// wanted again.
class LinePlayer {
  LinePlayer({
    required Iterable<OnboardingLine> lines,
    required this.lipSync,
    required this.alive,
    required this.onFace,
    VoiceMaker? voice,
  }) : _voice = voice ?? VoiceClip.new {
    for (final line in lines) {
      _clips[line] = _make(line);
    }
  }

  /// If his voice stalls, what it times comes anyway, this much late.
  static const stallMs = 500;

  /// Stopped mid-word, his lips get this long to close.
  static const lipsCloseMs = 150;

  /// How long a line may keep the page waiting to load, before it goes by
  /// without his voice; and how long loading one may keep the next waiting.
  static const loadPatience = Duration(milliseconds: 600);
  static const prefetchPatience = Duration(seconds: 2);

  final TutorLipSync lipSync;

  /// His words on screen, lit as he says them (`SpokenText`): each line said
  /// lights its words as they're heard, and all of them once he's through
  /// it, stops, or can't say it. A page shows a line unlit by
  /// [SpokenProgress.start] before he says it.
  final spoken = SpokenProgress();

  /// The page is still up.
  final bool Function() alive;

  /// A moment of his face as he speaks a line ([FaceCue]).
  final void Function(FaceCue cue) onFace;

  final VoiceMaker _voice;
  final _clips = <OnboardingLine, VoiceClip>{};
  final _loading = <OnboardingLine, Future<bool>>{};
  final _loaded = <OnboardingLine, bool>{};
  Future<void>? _prefetching;

  final _timers = <Timer>[];
  final _lineTimers = <Timer>[];
  int _run = 0;
  OnboardingLine? _voiced;
  bool _disposed = false;

  /// Bumped by [next]: what a line left behind checks it.
  int get run => _run;

  /// His voice is in a line and not through it yet.
  bool get voicing => _voiced != null;

  /// Loads [order] one after another, the first ones first, so it never
  /// all happens at once. One that takes too long doesn't hold up the rest.
  void prefetch(List<OnboardingLine> order) {
    _prefetching ??= () async {
      for (final line in order) {
        await load(line).timeout(prefetchPatience, onTimeout: () => false);
        if (_disposed) return;
      }
    }();
  }

  /// Loads [lines] one after another, after whatever is loading in order
  /// already ([prefetch], an earlier queue): for a page that learns as it
  /// goes which lines it may need next.
  void queue(List<OnboardingLine> lines) {
    final before = _prefetching ?? Future<void>.value();
    _prefetching = before.then((_) async {
      for (final line in lines) {
        if (_disposed) return;
        if (!_clips.containsKey(line)) continue;
        await load(line).timeout(prefetchPatience, onTimeout: () => false);
      }
    });
  }

  /// Lets [line]'s clip go (its player is disposed): a fresh one takes its
  /// place and loads when it's next wanted. Never the line his voice is in.
  void release(OnboardingLine line) {
    if (_disposed || identical(_voiced, line)) return;
    final clip = _clips[line];
    if (clip == null) return;
    _clips[line] = _make(line);
    _loading.remove(line);
    _loaded.remove(line);
    unawaited(clip.dispose());
  }

  /// How many of the lines are loaded (or loading) now.
  int get held => _loading.length;

  /// Every load started so far, and the prefetch, are through, loaded or
  /// not.
  Future<void> get settled async {
    await _prefetching;
    while (true) {
      final pending = [..._loading.values];
      await Future.wait(pending);
      if (_loading.length == pending.length) return;
    }
  }

  /// Loads [line], unless it's already loading or loaded. What a released
  /// clip's load finds out is forgotten: the fresh one loads on its own.
  Future<bool> load(OnboardingLine line) {
    final clip = _clips[line]!;
    return _loading[line] ??= clip.load().then(
      (loaded) {
        if (identical(_clips[line], clip)) _loaded[line] = loaded;
        return loaded;
      },
      onError: (Object _) {
        if (identical(_clips[line], clip)) _loaded[line] = false;
        return false;
      },
    );
  }

  VoiceClip _make(OnboardingLine line) =>
      _voice(line.clip, lipSync, track: line.mouth);

  /// Whether [line] can play with his voice, waiting for its load at most
  /// [loadPatience].
  Future<bool> ready(OnboardingLine line) async =>
      _loaded[line] ??
      await load(line).timeout(loadPatience, onTimeout: () => false);

  /// Runs [action] [ms] from now, if the page is still up.
  void at(int ms, VoidCallback action) => _timers.add(
    Timer(Duration(milliseconds: ms), () {
      if (alive()) action();
    }),
  );

  /// Runs [action] [ms] from now, unless the line running now is cut short
  /// ([next]) first.
  void lineAt(int ms, VoidCallback action) {
    final run = _run;
    _lineTimers.add(
      Timer(Duration(milliseconds: ms), () {
        if (alive() && run == _run) action();
      }),
    );
  }

  /// [action], only while the line that asked for it is still running.
  VoidCallback now(VoidCallback action) {
    final run = _run;
    return () {
      if (alive() && run == _run) action();
    };
  }

  /// Something new starts: what the last line left to come is dropped.
  void next() {
    _run++;
    hush();
  }

  /// Drops the line's timers (not his voice).
  void hush() {
    for (final timer in _lineTimers) {
      timer.cancel();
    }
    _lineTimers.clear();
  }

  /// He says [line]: each of [moments] comes as he gets to it, and what his
  /// face does, read off the player; or kept by the page's clock if his
  /// voice can't play ([voiced] false).
  void say(OnboardingLine line, bool voiced, List<LineMoment> moments) {
    final timed = <LineMoment>[
      for (final cue in line.face)
        if (cue.at > 0) (at: cue.at, run: () => onFace(cue), sure: false),
      ...moments,
      // All his words lit once he's through them (also if his voice stalls).
      (at: line.end, run: () => spoken.whole(line), sure: true),
    ];
    line.face.where((cue) => cue.at == 0).forEach(onFace);
    if (voiced) {
      _voiced = line;
      unawaited(
        _clips[line]!.play(
          cues: [
            ClipCue(
              Duration(milliseconds: line.end),
              now(() => _voiced = null),
            ),
            for (final moment in timed)
              ClipCue(Duration(milliseconds: moment.at), now(moment.run)),
            // Each word lights up as it's heard.
            ...spoken.cues(line, guard: now),
          ],
        ),
      );
      // If his voice stalls, the page doesn't wait for it.
      for (final moment in timed) {
        if (moment.sure) lineAt(moment.at + stallMs, moment.run);
      }
    } else {
      // Read, not heard: all lit at once.
      spoken.whole(line);
      for (final moment in timed) {
        lineAt(moment.at, moment.run);
      }
    }
  }

  /// Stops his voice if it isn't through its line: also one that stalled
  /// and that the page went on without, so it can't come back over the next
  /// line. One that has finished is left alone (stopping it would take his
  /// mouth from the next). Cut off mid-word, his lips close before his mood
  /// has his mouth back, as at the end of a line. With [fade] his voice
  /// fades out ([VoiceClip.fadeOut]) rather than breaking off: the learner
  /// is leaving him, not answering.
  void stopVoice({bool fade = false}) {
    final line = _voiced;
    if (line == null) return;
    _voiced = null;
    // What he didn't get to say of it stays readable.
    spoken.whole(line);
    unawaited(fade ? _clips[line]!.fadeOut() : _clips[line]!.stop());
    lipSync.set(viseme: TutorViseme.closed, level: 0, held: false);
    at(lipsCloseMs, () {
      if (_voiced == null) lipSync.stop();
    });
  }

  void dispose() {
    _disposed = true;
    spoken.dispose();
    for (final timer in [..._timers, ..._lineTimers]) {
      timer.cancel();
    }
    for (final clip in _clips.values) {
      unawaited(clip.dispose());
    }
  }
}
