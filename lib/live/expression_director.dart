import 'dart:async';

import 'package:flutter/foundation.dart';

import '../widgets/tutor_character.dart';
import '../widgets/tutor_life.dart';
import '../widgets/tutor_mouth.dart';
import 'text_cues.dart';

/// Who is holding the floor, from the audio on both sides.
enum ConversationPhase { idle, listening, thinking, speaking }

/// Things the lesson itself knows (a graded answer, a new card). They beat
/// anything derived from speech. The live demo fires them from buttons.
enum LessonEvent { correct, incorrect, newWord, hint, complete }

/// What the voice sounded like over a phrase ("how he's saying it").
enum ProsodyCue {
  /// Higher and livelier than his baseline, and loud: smiling talk.
  excited,

  /// Pitch rose at the end of the phrase.
  rising,

  /// One stressed syllable well above the phrase: an eyebrow beat.
  emphasis,
}

/// Turns the three inputs (what is said, how it's said, what the learner
/// does) plus lesson events into a held mood, the talking flag and a few
/// rate-limited gestures for `TutorCharacter`.
///
/// Rules (from the design brief):
/// - lesson events win over text, text wins over audio, audio over the
///   phase's base mood;
/// - the mood changes at most every [moodDwell] (lesson events excepted)
///   and only after a wish has been stable for [settle], so he never
///   flickers; Rive blends the change;
/// - gestures are rate-limited ([gestureGap], [sameGestureGap]);
/// - with [reduceMotion], only held moods: no gestures (the face also skips
///   glances and live lip movement then).
///
/// Pure logic with an injectable [clock]; call [tick] ~20 times a second.
class ExpressionDirector extends ChangeNotifier {
  ExpressionDirector({Duration Function()? clock, this.grins = false})
    : _clock = clock ?? _stopwatchClock();

  /// Whether he may take on a mood that grins ([FlexMouth.grins]). Off since
  /// 2026-12-26 (the user's choice): in a grin he talks with two fixed
  /// smiles, with no round mouth and no opening that follows his voice. The
  /// words that asked for one keep their gesture; his face stays the
  /// phase's own.
  final bool grins;

  bool _allowed(TutorMood mood) => grins || !FlexMouth.grins.contains(mood);

  static Duration Function() _stopwatchClock() {
    final sw = Stopwatch()..start();
    return () => sw.elapsed;
  }

  static const moodDwell = Duration(seconds: 2);
  static const settle = Duration(milliseconds: 250);
  static const gestureGap = Duration(milliseconds: 2500);
  static const sameGestureGap = Duration(seconds: 6);

  /// A gesture that couldn't play at once may wait this long for its turn.
  static const gesturePatience = Duration(milliseconds: 1200);

  /// The learner's silence after which he looks like he's thinking.
  static const thinkingAfter = Duration(milliseconds: 600);
  static const thinkingMax = Duration(seconds: 8);

  /// How long a tutor text mood lasts while he talks, and after his turn.
  static const textHold = Duration(seconds: 4);
  static const afterTurnHold = Duration(milliseconds: 2500);
  static const askingHold = Duration(seconds: 10);
  static const studentHold = Duration(seconds: 6);
  static const prosodyHold = Duration(seconds: 3);
  static const lessonHold = Duration(milliseconds: 3500);

  /// Listening nods ("mm-hm") in the learner's pauses.
  static const backchannelAfterSpeech = Duration(milliseconds: 1500);
  static const backchannelPause = Duration(milliseconds: 300);
  static const backchannelGap = Duration(seconds: 5);

  final Duration Function() _clock;

  bool reduceMotion = false;

  // ---- Outputs --------------------------------------------------------

  TutorMood get mood => _mood;
  ConversationPhase get phase => _phase;
  bool get talking => _phase == ConversationPhase.speaking;

  /// Why the current mood is showing, for the debug line.
  String get reason => _reason;

  Stream<TutorGesture> get gestures => _gestures.stream;

  /// The last gesture played and why (debug).
  String get lastGesture => _lastGestureNote;

  TutorMood _mood = TutorMood.neutral;
  ConversationPhase _phase = ConversationPhase.idle;
  String _reason = 'start';
  String _lastGestureNote = '–';
  final _gestures = StreamController<TutorGesture>.broadcast();

  // ---- Input state ----------------------------------------------------

  bool _tutorSpeaking = false;
  bool _studentSpeaking = false;
  Duration? _studentStart;
  Duration? _studentEnd;
  Duration? _tutorStart;
  bool _nodThisPause = false;
  Duration _lastBackchannel = const Duration(days: -1);

  _Hold? _lesson;
  _Hold? _tutorText;
  _Hold? _studentText;
  _Hold? _prosody;

  TutorMood? _candidate;
  Duration _candidateSince = Duration.zero;
  Duration _lastMoodChange = const Duration(days: -1);

  Duration _lastGesture = const Duration(days: -1);
  final _lastByGesture = <TutorGesture, Duration>{};
  (TutorGesture, Duration, String)? _pendingGesture;

  Duration get _now => _clock();

  // ---- Inputs ---------------------------------------------------------

  /// Tutor audio is (or stops being) audible.
  void setTutorSpeaking(bool speaking) {
    if (speaking == _tutorSpeaking) return;
    _tutorSpeaking = speaking;
    final now = _now;
    if (speaking) {
      // A learner cue (e.g. reassuring after "ich weiß nicht") carries into
      // the start of his answer, until his own words give a mood.
      _tutorStart = now;
      _flare();
    } else {
      // After his turn: feedback moods linger a little, a question waits
      // for the answer, the rest lets go quickly.
      final t = _tutorText;
      if (t != null && t.mood != TutorMood.asking) {
        final lingers = const {
          TutorMood.delighted,
          TutorMood.proud,
          TutorMood.happy,
          TutorMood.amused,
          TutorMood.reassuring,
          TutorMood.greeting,
        }.contains(t.mood);
        final until = now + (lingers ? afterTurnHold : settle);
        if (until < t.until) _tutorText = t.copyUntil(until);
      }
      _prosody = null;
    }
    tick();
  }

  /// The learner's voice is (or stops being) heard.
  void setStudentSpeaking(bool speaking) {
    if (speaking == _studentSpeaking) return;
    _studentSpeaking = speaking;
    final now = _now;
    if (speaking) {
      if (_studentEnd == null ||
          now - _studentEnd! > const Duration(milliseconds: 900)) {
        _studentStart = now; // a new utterance, not a resumed one
      }
      _nodThisPause = false;
      // The learner answers: a waiting question (or any tutor mood) yields
      // to listening.
      _tutorText = null;
    } else {
      _studentEnd = now;
    }
    tick();
  }

  /// A tutor sentence (or its start) is being heard now.
  void tutorCue(TextCue cue) {
    final now = _now;
    final hold = cue.mood == TutorMood.asking ? askingHold : textHold;
    _tutorText = _allowed(cue.mood)
        ? _Hold(cue.mood, now + hold, 'tutor: "${cue.reason}"')
        : null;
    _studentText = null; // his own words take over
    tick();
  }

  /// A gesture tied to what the tutor says, e.g. the tilt at a question's
  /// end or a nod on praise.
  void tutorGesture(TutorGesture gesture, String why) =>
      _requestGesture(gesture, 'tutor: $why');

  /// A learner sentence was transcribed.
  void studentCue(TextCue cue) {
    _studentText = _allowed(cue.mood)
        ? _Hold(cue.mood, _now + studentHold, 'learner: "${cue.reason}"')
        : null;
    final g = cue.gesture;
    if (g != null) _requestGesture(g, 'learner: ${cue.reason}');
    tick();
  }

  /// A prosody cue from the tutor's voice while he talks.
  void prosody(ProsodyCue cue) {
    if (!_tutorSpeaking) return;
    switch (cue) {
      case ProsodyCue.excited:
        if (!_allowed(TutorMood.happy)) return;
        _prosody = _Hold(TutorMood.happy, _now + prosodyHold, 'voice: lively');
      case ProsodyCue.rising:
        // Only when the words didn't already say it.
        if (_tutorText == null) {
          _prosody = _Hold(
            TutorMood.asking,
            _now + prosodyHold,
            'voice: rising pitch',
          );
          _requestGesture(TutorGesture.tilt, 'voice: rising pitch');
        }
      case ProsodyCue.emphasis:
        _requestGesture(TutorGesture.browFlash, 'voice: stress');
        _flare();
    }
    tick();
  }

  void lessonEvent(LessonEvent event) {
    final (mood, gesture) = switch (event) {
      LessonEvent.correct => (TutorMood.proud, TutorGesture.nod),
      LessonEvent.incorrect => (TutorMood.reassuring, null),
      LessonEvent.newWord => (TutorMood.explaining, TutorGesture.browFlash),
      LessonEvent.hint => (TutorMood.encouraging, TutorGesture.wink),
      LessonEvent.complete => (
        grins ? TutorMood.delighted : TutorMood.proud,
        TutorGesture.bounce,
      ),
    };
    _lesson = _Hold(mood, _now + lessonHold, 'lesson: ${event.name}');
    if (gesture != null) _requestGesture(gesture, 'lesson: ${event.name}');
    tick();
  }

  void reset() {
    _tutorSpeaking = _studentSpeaking = false;
    _studentStart = _studentEnd = _tutorStart = null;
    _lesson = _tutorText = _studentText = _prosody = null;
    _pendingGesture = null;
    _candidate = null;
    _apply(ConversationPhase.idle, TutorMood.neutral, 'reset');
  }

  // ---- Arbitration ----------------------------------------------------

  void tick() {
    final now = _now;
    final phase = _phaseAt(now);

    _backchannel(now, phase);
    _retryPendingGesture(now);

    // Expire holds.
    bool live(_Hold? h) => h != null && h.until > now;
    if (!live(_lesson)) _lesson = null;
    if (!live(_tutorText)) _tutorText = null;
    if (!live(_studentText)) _studentText = null;
    if (!live(_prosody)) _prosody = null;

    final (desired, why, urgent) = switch ((
      _lesson,
      _tutorText,
      _studentText,
      _prosody,
    )) {
      (final l?, _, _, _) => (l.mood, l.why, true),
      (_, final t?, _, _) => (t.mood, t.why, false),
      (_, _, final s?, _) => (s.mood, s.why, false),
      (_, _, _, final p?) => (p.mood, p.why, false),
      _ => (_baseMood(phase), 'phase: ${phase.name}', false),
    };

    var mood = _mood;
    var reason = _reason;
    if (desired == _mood) {
      _candidate = null;
      reason = why;
    } else {
      if (_candidate != desired) {
        _candidate = desired;
        _candidateSince = now;
      }
      final settled = urgent || now - _candidateSince >= settle;
      final dwelt = urgent || now - _lastMoodChange >= moodDwell;
      if (settled && dwelt) {
        mood = desired;
        reason = why;
        _lastMoodChange = now;
        _candidate = null;
      }
    }
    _apply(phase, mood, reason);
  }

  void _apply(ConversationPhase phase, TutorMood mood, String reason) {
    if (phase == _phase && mood == _mood && reason == _reason) return;
    _phase = phase;
    _mood = mood;
    _reason = reason;
    notifyListeners();
  }

  ConversationPhase _phaseAt(Duration now) {
    if (_tutorSpeaking) return ConversationPhase.speaking;
    if (_studentSpeaking) return ConversationPhase.listening;
    final end = _studentEnd;
    if (end != null) {
      final since = now - end;
      final answered = _tutorStart != null && _tutorStart! > end;
      if (!answered) {
        if (since < thinkingAfter) return ConversationPhase.listening;
        if (since < thinkingMax) return ConversationPhase.thinking;
      }
    }
    return ConversationPhase.idle;
  }

  static TutorMood _baseMood(ConversationPhase phase) => switch (phase) {
    ConversationPhase.idle => TutorMood.neutral,
    ConversationPhase.listening => TutorMood.attentive,
    ConversationPhase.thinking => TutorMood.thinking,
    // Neutral while talking is the "Speaking" look the user liked.
    ConversationPhase.speaking => TutorMood.neutral,
  };

  /// A small nod in the learner's pauses once they've talked a while.
  void _backchannel(Duration now, ConversationPhase phase) {
    if (_studentSpeaking || _nodThisPause) return;
    final start = _studentStart, end = _studentEnd;
    if (start == null || end == null || end < start) return;
    if (_tutorStart != null && _tutorStart! > end) return;
    final pause = now - end;
    if (pause < backchannelPause || pause > thinkingAfter) return;
    if (end - start < backchannelAfterSpeech) return;
    if (now - _lastBackchannel < backchannelGap) return;
    _nodThisPause = true;
    _lastBackchannel = now;
    _requestGesture(TutorGesture.nod, 'listening: learner paused');
  }

  // ---- Gestures -------------------------------------------------------

  /// The learner is leaving (signing out): one calm nod, a "bis bald".
  void farewell() => _requestGesture(TutorGesture.nod, 'farewell');

  /// The learner comes back to the menu with a station done, or takes a step
  /// up: one calm nod, without a word.
  void acknowledge() => _requestGesture(TutorGesture.nod, 'station done');

  /// A gesture a recorded line asks for on one of its words (the tutor
  /// page's gift, 2026-12-18), by the same rules as the conversation's own.
  void cue(TutorGesture gesture) => _requestGesture(gesture, 'line cue');

  /// His nostrils widen a touch as he starts to speak and on a word he
  /// stresses; it plays under the other gestures and doesn't count as one
  /// of them, with a gap of its own ([TutorFlares.gap]).
  late final _flares = TutorFlares(clock: _clock);

  void _flare() {
    if (reduceMotion || !_flares.take()) return;
    _gestures.add(TutorGesture.flare);
  }

  void _requestGesture(TutorGesture g, String why) {
    if (reduceMotion) return;
    final now = _now;
    if (!_tryGesture(g, why, now)) {
      // Keep only the newest wish; an old one is stale by now.
      _pendingGesture = (g, now + gesturePatience, why);
    }
  }

  bool _tryGesture(TutorGesture g, String why, Duration now) {
    if (now - _lastGesture < gestureGap) return false;
    final last = _lastByGesture[g];
    if (last != null && now - last < sameGestureGap) return false;
    _lastGesture = now;
    _lastByGesture[g] = now;
    _lastGestureNote = '${g.name} ← $why';
    _gestures.add(g);
    notifyListeners();
    return true;
  }

  void _retryPendingGesture(Duration now) {
    final p = _pendingGesture;
    if (p == null) return;
    if (reduceMotion || now > p.$2) {
      _pendingGesture = null;
      return;
    }
    // Same-gesture throttling would drop it anyway: give up early.
    final last = _lastByGesture[p.$1];
    if (last != null && now - last < sameGestureGap) {
      if (last + sameGestureGap > p.$2) _pendingGesture = null;
      return;
    }
    if (_tryGesture(p.$1, p.$3, now)) _pendingGesture = null;
  }

  @override
  void dispose() {
    _gestures.close();
    super.dispose();
  }
}

class _Hold {
  const _Hold(this.mood, this.until, this.why);

  final TutorMood mood;
  final Duration until;
  final String why;

  _Hold copyUntil(Duration until) => _Hold(mood, until, why);
}
