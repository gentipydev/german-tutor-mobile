/// Whose turn it is in a call.
enum CallTurn {
  /// The tutor talks, or has only paused.
  tutor,

  /// The learner talks, or may.
  learner,

  /// The learner has finished and the tutor hasn't begun to answer, or is
  /// looking something up.
  thinking,
}

/// Whose turn it is, for the page: the orb's colour and size, and what a tap
/// on it does. (The tutor's face has faster rules of its own,
/// `ExpressionDirector`: a face may change its mind. A sign that says "now
/// you" may not.)
///
/// GPT-Live says nothing about turns: its voice is one long stream, silence
/// included. So the tutor's turn ends with a pause, and how long that has to
/// be depends on the words before it. In a call of ten minutes (2026-12-25)
/// she paused for half a second or more forty times inside her own turns,
/// between two sentences or in the middle of one, and with one length for all
/// of them the page would have said "now you" about thirty times too early.
/// What has come of the voice and isn't heard yet says more: whether the
/// pause is over in a moment. (An hour of recorded calls: 16 times too early
/// with it, 46 without; waiting 0.2 s longer instead, 19 times, and every
/// real change is late.)
///
/// Pure logic. The session tells it what it hears, and [tick]s it.
class CallTurns {
  /// How long the tutor is quiet before the turn is the learner's: after a
  /// question, after a full sentence, in the middle of one.
  static const afterQuestion = Duration(milliseconds: 500);
  static const afterSentence = Duration(milliseconds: 800);
  static const midSentence = Duration(milliseconds: 1600);

  /// How long the learner is quiet before the tutor is thinking about the
  /// answer: longer than the pauses in their own sentences. (Half of the
  /// answers begin within 2.1 s.)
  static const thinkingAfter = Duration(milliseconds: 1200);

  /// No answer after this long: the tutor waits for more of the learner's.
  static const thinkingMost = Duration(seconds: 8);

  /// The tutor says that they look something up, and is quiet for up to 3.3 s
  /// before they say what it is.
  static const lookupMost = Duration(milliseconds: 4000);

  /// Once it has been the learner's turn for this long, and they have said
  /// nothing, the page tells them that they may ([waiting]). It counts from
  /// when they can be heard: with the microphone just turned on, they know.
  static const remindAfter = Duration(seconds: 6);

  /// Between two words nobody has stopped talking.
  static const _betweenWords = Duration(milliseconds: 250);

  /// A voice this short under the learner's takes no turn from them ("Mhm").
  static const _aside = Duration(milliseconds: 500);

  /// So soon after the tutor's last word the voice to it is still to come, so
  /// a pause now is one between two sentences. (Of 50 changes in seven calls,
  /// 2026-12-29 and 30, 8 came too early, and before 6 of these the last word
  /// was younger than this; of the 42 right ones two come 0.1 s later.)
  static const _voiceToCome = Duration(milliseconds: 1400);

  /// The words of an answer come no longer than this before they are heard.
  static const _wordsAhead = Duration(milliseconds: 1200);

  /// Whose turn it is. Until somebody is heard, the tutor is about to greet.
  CallTurn get now => _turn;
  CallTurn _turn = CallTurn.thinking;

  /// It has been the learner's turn for [remindAfter], and they have said
  /// nothing in it.
  bool get waiting => _waiting;
  bool _waiting = false;

  /// What [tick] said last of the two.
  (CallTurn, bool) _told = (CallTurn.thinking, false);

  /// The time, as [tick] had it last.
  Duration _at = Duration.zero;

  /// The greeting is waited for since; null: somebody has been heard.
  Duration? _greetingSince = Duration.zero;

  /// When the tutor was last heard, since when without a pause, when words of
  /// theirs last came (they come a little before they are heard), and the end
  /// of those.
  Duration? _heard, _voiceSince, _saidAt;
  String _said = '';

  /// The tutor's next sound is here, and is heard in a moment.
  bool _soon = false;

  /// What the tutor has said since they went to look something up; null: they
  /// haven't.
  String? _sinceLookup;

  /// The learner's voice is heard now, and when it last was. Whether words of
  /// theirs came in this turn (a cough has none), and when the last ones did.
  bool _speaks = false, _hasWords = false;
  Duration? _quietSince, _wordsAt;

  /// When this turn became the learner's, and since when they can be heard.
  Duration _turnSince = Duration.zero, _openSince = Duration.zero;

  /// The tutor is on the line.
  void begins() => _greetingSince = _at;

  /// Words of the tutor's have come.
  void tutorSaid(String delta) {
    _saidAt = _at;
    final said = _said + delta;
    _said = said.substring(said.length > 24 ? said.length - 24 : 0);
    if (_sinceLookup case final before?) _sinceLookup = before + delta;
  }

  /// Words of the learner's have come: whether they are of a turn of theirs.
  /// (The last ones may come once the tutor has begun to answer.)
  bool learnerSaid() {
    if (_turn == CallTurn.tutor) {
      final heard = _heard;
      if (_soon || heard == null || _at - heard < afterQuestion) return false;
      _give(CallTurn.learner); // in a pause of the tutor's
    } else if (_saidAt case final said? when _hasWords && !_speaks) {
      if (_at - said < _wordsAhead) return false; // the answer is here
    }
    _wordsAt = _at;
    return _hasWords = true;
  }

  /// The tutor goes to look something up.
  void looksUp() => _sinceLookup = '';

  /// The tutor was stopped, by a tap or by the learner talking over them.
  void stopped() {
    _sinceLookup = null;
    _said = '';
    _give(CallTurn.learner);
  }

  /// A new call.
  void reset() {
    _turn = CallTurn.thinking;
    _at = _greetingSince = _turnSince = _openSince = Duration.zero;
    _heard = _voiceSince = _saidAt = _quietSince = _wordsAt = null;
    _said = '';
    _sinceLookup = null;
    _soon = _speaks = _hasWords = _waiting = false;
    _told = (_turn, _waiting);
  }

  /// It is [now]: whether the tutor was [heard] since the last time, or is
  /// [soon], and whether the learner [speaks]. Not [open]: nobody can hear
  /// them now, with their microphone off or the line gone. True if whose turn
  /// it is, or [waiting], has changed since then.
  bool tick(
    Duration now, {
    required bool heard,
    required bool speaks,
    bool soon = false,
    bool open = true,
  }) {
    _at = now;
    _soon = soon;
    if (heard) {
      final last = _heard;
      if (last == null || now - last >= afterQuestion) _voiceSince = now;
      _heard = now;
    }
    if (_speaks && !speaks) _quietSince = now;
    _speaks = speaks;
    if (heard || speaks) _greetingSince = null;
    if (!open) _openSince = now;

    _give(_next());
    final since = _later(_later(_turnSince, _quietSince), _openSince)!;
    _waiting =
        _turn == CallTurn.learner &&
        !_speaks &&
        !_hasWords &&
        now - since >= remindAfter;
    final said = _told;
    _told = (_turn, _waiting);
    return _told != said;
  }

  void _give(CallTurn turn) {
    if (turn == _turn) return;
    final was = _turn;
    _turn = turn;
    if (turn == CallTurn.tutor) _hasWords = false;
    if (turn != CallTurn.learner) return;
    // What the tutor said before holds no turn any more: only what comes now.
    _heard = _voiceSince = _saidAt = null;
    // (Back from thinking about their words, it is the same turn of theirs.)
    if (was == CallTurn.tutor || !_hasWords) _turnSince = _at;
  }

  CallTurn _next() {
    if (_tutorsTurn) return CallTurn.tutor;
    if (_speaks) {
      _sinceLookup = null;
      return CallTurn.learner;
    }
    if (_looksUp) return CallTurn.thinking;
    if (_greetingSince case final since? when _at - since < thinkingMost) {
      return CallTurn.thinking;
    }
    // (With the first words of the answer here, it is too late to begin.)
    final thinks = _turn == CallTurn.thinking || _saidAt == null;
    if (_hasWords && thinks) {
      final quiet = _at - _learnersEnd;
      if (quiet >= thinkingAfter && quiet < thinkingMost) {
        return CallTurn.thinking;
      }
    }
    return CallTurn.learner;
  }

  /// When the learner was last heard in this turn; where their voice is too
  /// soft for that, when their last words came.
  Duration get _learnersEnd {
    final quiet = _quietSince;
    return quiet != null && quiet >= _turnSince ? quiet : _wordsAt ?? _at;
  }

  /// The tutor is heard, or has only paused.
  bool get _tutorsTurn {
    final heard = _heard;
    if (_speaks) {
      // Both at once: whoever has the turn keeps it, unless the tutor stops,
      // or says more than a "Mhm".
      if (heard == null || _at - heard >= _betweenWords) return false;
      return _turn == CallTurn.tutor || heard - _voiceSince! >= _aside;
    }
    // Their next sound or words are here: it was a pause. (After words of the
    // learner's they answer, and that begins with their voice.)
    if (_turn == CallTurn.tutor) {
      if (_soon) return true;
      if (_saidAt case final said? when _at - said < _voiceToCome) return true;
    }
    final last = _hasWords ? heard : _later(heard, _saidAt);
    return last != null && _at - last < _pause;
  }

  /// How long the tutor's pause has to be, after these words, to end the turn.
  Duration get _pause {
    final words = _said.replaceFirst(_closing, '');
    if (words.endsWith('?')) return afterQuestion;
    return words.endsWith('.') || words.endsWith('!') || words.endsWith('…')
        ? afterSentence
        : midSentence;
  }

  /// The tutor has said that they look something up, and nothing more yet: one
  /// sentence at most, and no question.
  bool get _looksUp {
    final said = _sinceLookup;
    if (said == null) return false;
    final still =
        !said.contains('?') &&
        _sentence.allMatches(said).length <= 1 &&
        _at - (_later(_heard, _quietSince) ?? _at) < lookupMost;
    if (!still) _sinceLookup = null;
    return still;
  }

  static Duration? _later(Duration? a, Duration? b) =>
      a == null || (b != null && b > a) ? b : a;

  static final _sentence = RegExp(r'[.!…]+(?=\s|$)');

  /// Quotation marks, brackets and spaces after a sentence's last sign.
  static final _closing = RegExp('["\'“”‘’«»)\\]\\s]+\$');
}
