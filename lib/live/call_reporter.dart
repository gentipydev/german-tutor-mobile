import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// What only the phone knows about a call, for a backend that watches it (its
/// app/watch/): how the tutor's voice plays and whether the mouth moves with
/// it, what the page shows, what the microphone leaves out, and what goes
/// wrong in the app.
///
/// It says nothing until the backend asks for it (`call.watch`), and takes no
/// part in the call: nothing here changes what the learner hears or sees.
/// Once a second it sends what has happened, as `call.log`: `{"at": ms, "log":
/// [{"at": ms, "k": "beat", …}]}`, in the time since the tap that began the
/// call. What happens while there is no line waits for the next one.
///
/// - `start`: when each step of the start was done;
/// - `beat`, once a second: how long each of them was heard, the shapes of the
///   mouth, late pictures ([_beat]);
/// - `heard`, `quiet`: the tutor's voice begins and ends in the speaker;
///   `gap`: it was cut off in a word, with so much of it here and not played;
/// - `turn`: whose turn the page shows; `shown`: the words it showed;
/// - `face`, `gesture`: what the face does, and why;
/// - `error`: something went wrong in the app;
/// - and what the session [add]s.
class CallReporter {
  CallReporter(this._clock);

  /// Runs from the tap that began the call.
  final Stopwatch _clock;
  int get _now => _clock.elapsedMilliseconds;

  /// Whether somebody watches this call.
  bool get on => _send != null;

  /// Sends one page of the log; false if there is no line now.
  bool Function(Map<String, Object?> page)? _send;
  Timer? _timer;

  final _log = <Map<String, Object?>>[];

  /// One page's most, as the backend takes it; and what is kept at most while
  /// there is no line.
  static const _page = 200, _kept = 1000;

  /// The learner has tapped: a new call.
  void begins() {
    ends();
    _log.clear();
    _steps.clear();
    _clock
      ..reset()
      ..start();
    _position = -1;
    _heardAt = _heardSince = _dryAt = null;
    _turn = _mood = _gesture = '';
    _left = _headphones = false;
    _captions.clear();
    _clear();
  }

  /// When each step of the start was done. They are kept also before anybody
  /// asks, which is once most of them are over.
  final _steps = <String, int>{};
  void step(String name) => _steps.putIfAbsent(name, () => _now);

  /// The backend watches this call.
  void watch(bool Function(Map<String, Object?> page) send) {
    if (on) return;
    _send = send;
    add('start', {..._steps});
    _tickAt = _now;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _beat());
    SchedulerBinding.instance.addTimingsCallback(_onFrames);
    _flutterError = FlutterError.onError;
    FlutterError.onError = _onFlutterError;
    _asyncError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = _onAsyncError;
  }

  /// The call is over, and its line still there: the rest is sent.
  void ends() {
    if (!on) return;
    for (final who in [..._captions.keys]) {
      _caption(who, '');
    }
    _sendPages();
    _send = null;
    _timer?.cancel();
    _clock.stop();
    SchedulerBinding.instance.removeTimingsCallback(_onFrames);
    // (Somebody who came after this one keeps their place.)
    if (FlutterError.onError == _onFlutterError) {
      FlutterError.onError = _flutterError;
    }
    if (PlatformDispatcher.instance.onError == _onAsyncError) {
      PlatformDispatcher.instance.onError = _asyncError;
    }
  }

  void add(String kind, [Map<String, Object?> data = const {}]) {
    if (!on || _log.length >= _kept) return;
    _log.add({'at': _now, 'k': kind, ...data});
  }

  void _sendPages() {
    while (_log.isNotEmpty) {
      final page = _log.sublist(0, math.min(_page, _log.length));
      if (!_send!({'at': _now, 'log': page})) return;
      _log.removeRange(0, page.length);
    }
  }

  // ---- Once a second --------------------------------------------------

  int _spoke = 0, _spoken = 0, _lost = 0, _dropped = 0, _behind = 0;
  int _frames = 0, _late = 0, _stall = 0;
  final _shapes = <String>{};
  bool _muted = false;

  void _clear() {
    _spoke = _spoken = _lost = _dropped = _behind = 0;
    _frames = _late = _stall = 0;
    _shapes.clear();
  }

  void _beat() {
    add('beat', {
      // The tutor: heard for so many ms, with so many shapes of the mouth; how
      // far behind what has arrived; what was thrown away unheard.
      'spoke': _spoke,
      'mouth': _shapes.length,
      'behind': _behind,
      if (_dropped > 0) 'dropped': _dropped,
      // The learner: heard for so many ms, and for so many not sent.
      'spoken': _spoken,
      'lost': _lost,
      if (_muted) 'muted': true,
      // The picture: how many, how many of them late, and the longest time the
      // app did nothing at all.
      'frames': _frames,
      'late': _late,
      'stall': _stall,
      'mb': ProcessInfo.currentRss >> 20,
    });
    _clear();
    _sendPages();
  }

  /// Later than this, a picture is missed at 60 in a second.
  static const _budget = Duration(microseconds: 16667);

  void _onFrames(List<FrameTiming> timings) {
    _frames += timings.length;
    _late += timings
        .where((t) => t.buildDuration > _budget || t.rasterDuration > _budget)
        .length;
  }

  // ---- The voice, and what the page shows -----------------------------

  /// Where the player was last; when the voice was last heard, and since when;
  /// since when nothing plays although it was in a word.
  int _position = -1;
  int? _heardAt, _heardSince, _dryAt;
  int _tickAt = 0, _dryBehind = 0;

  /// A stretch of the voice is over after this long without sound. A shorter
  /// stop of the player than [_noGap] is only how exactly this can see it.
  static const _pause = 500, _noGap = 60;

  /// The session's 60 Hz tick: the voice is played up to [position] (samples),
  /// [behind] ms after it came, and has [sound] in it there; [midWord]: so has
  /// the last of it that has come.
  void tick({
    required int position,
    required bool sound,
    required bool midWord,
    required int behind,
    required String mouth,
    required String turn,
    required bool muted,
    required bool headphones,
  }) {
    final now = _now, passed = now - _tickAt;
    _tickAt = now;
    if (!_left) _stall = math.max(_stall, passed);
    _behind = math.max(_behind, behind);
    _muted = muted;

    // (Before the player begins, it stands at a sound nobody hears yet.)
    final plays = _position >= 0 && position != _position;
    _position = position;
    if (plays) {
      if (_dryAt case final since? when now - since >= _noGap) {
        add('gap', {'ms': now - since, 'behind': _dryBehind});
      }
      _dryAt = null;
    } else if (midWord && _heardSince != null && _dryAt == null) {
      _dryAt = now - passed;
      _dryBehind = behind;
    }

    if (plays && sound) {
      _spoke += passed;
      _shapes.add(mouth);
      if (_heardSince == null) {
        _heardSince = now;
        add('heard', {'behind': behind});
        if (!_steps.containsKey('heard')) {
          step('heard');
          add('start', {..._steps});
        }
      }
      _heardAt = now;
    } else if (_heardSince case final since?
        when now - _heardAt! >= _pause && _dryAt == null) {
      add('quiet', {'at': _heardAt, 'ms': _heardAt! - since});
      _heardSince = null;
    }

    if (turn != _turn) add('turn', {'whose': _turn = turn});
    if (headphones != _headphones) {
      add('headphones', {'on': _headphones = headphones});
    }
  }

  /// The tutor was stopped: what was still to be heard never will be.
  void stopped(String why) {
    _dryAt = null;
    add('stopped', {'why': why});
  }

  /// So much of the voice was thrown away, because the tutor was stopped.
  void dropped(int ms) => _dropped += ms;

  /// The learner has left the app, and is back in it. (An app that stands
  /// still meanwhile does so rightly.) The backend hears of it at once: the
  /// line is about to go.
  void left() {
    stopped('left');
    _left = true;
    if (on) _sendPages();
  }

  void back() {
    _left = false;
    _tickAt = _now;
    add('back');
  }

  bool _left = false, _headphones = false;
  String _turn = '', _mood = '', _gesture = '';
  final _captions = <String, String>{};

  /// What the page shows of the face and the words.
  void page({
    required String mood,
    required String why,
    required String gesture,
    required String tutorCaption,
    required String learnerCaption,
  }) {
    if (mood != _mood) add('face', {'mood': _mood = mood, 'why': why});
    if (gesture != _gesture) add('gesture', {'what': _gesture = gesture});
    _caption('tutor', tutorCaption);
    _caption('learner', learnerCaption);
  }

  /// Words are only ever added to a caption. Once it says something else, the
  /// ones before are all that was shown of that turn.
  void _caption(String who, String words) {
    final before = _captions[who] ?? '';
    if (identical(before, words)) return;
    if (before.isNotEmpty && !words.startsWith(before)) {
      add('shown', {'who': who, 'text': before});
    }
    _captions[who] = words;
  }

  // ---- The microphone -------------------------------------------------

  /// A piece of the microphone's sound, [ms] long: whether the learner
  /// [speaks] in it, or may, and it was [leftOut].
  void mic({required int ms, required bool speaks, required bool leftOut}) {
    if (speaks) _spoken += ms;
    if (leftOut) _lost += ms;
  }

  // ---- What goes wrong ------------------------------------------------

  FlutterExceptionHandler? _flutterError;
  ErrorCallback? _asyncError;

  void _onFlutterError(FlutterErrorDetails details) {
    _wrong(details.exceptionAsString(), details.stack, '${details.context}');
    _flutterError?.call(details);
  }

  bool _onAsyncError(Object error, StackTrace stack) {
    _wrong('$error', stack, null);
    return _asyncError?.call(error, stack) ?? false;
  }

  void _wrong(String what, StackTrace? stack, String? doing) {
    final where = '$stack'
        .split('\n')
        .firstWhere((l) => l.contains('german_tutor_mobile'), orElse: () => '');
    add('error', {
      'text': what.length > 400 ? what.substring(0, 400) : what,
      'doing': ?doing,
      if (where.isNotEmpty) 'where': where.trim(),
    });
  }
}
