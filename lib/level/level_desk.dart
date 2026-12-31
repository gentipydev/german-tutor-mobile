import 'dart:async';

import '../cheatsheet/cheat_sheet_setup.dart';
import '../course/course_switches.dart';
import '../course/level_check.dart';
import '../learner/learner_api.dart';
import '../learner/learner_profile.dart';
import 'level_change.dart';
import 'level_offer.dart';

/// What the tutor's page asks about the learner's level: what is suggested, and
/// what it would change for them.
typedef LevelQuestion = ({LevelOffer offer, LevelChange change});

/// The suggestion of another level, for one run of the app: whether there is
/// something to ask, and what the answer does. It belongs to the gate: the
/// tutor's page, which asks, is built anew each time they come back to it.
///
/// The backend says what fits ([LearnerApi.levelOffer]). Whether this is the
/// moment is the phone's to know: [mayAsk] at most once in a run, never upwards
/// while the Stufen-Check offers the way there itself, and only as long as they
/// are at the level it speaks of. The page adds that nothing is in the way.
class LevelDesk {
  LevelDesk(
    this._learners, {
    required this.course,
    required this.sheet,
    required this.sheetAt,
    required this.check,
    this.wish = '',
  });

  final LearnerApi _learners;

  /// Who gets the course, and the learner's Spickzettel: whether it is on, and
  /// whether it is by itself at a level.
  final CourseSwitches Function() course;
  final CheatSheetPrefs? Function() sheet;
  final bool Function(CefrLevel level) sheetAt;

  /// Where they stand with the Stufen-Check; null: not known (yet).
  final CheckStanding? Function() check;

  /// `Env.levelOffer`: a suggestion of one's own choice, for trying it out.
  final String wish;

  bool _asked = false, _talked = false;

  /// What there is to ask now; null: nothing (any more).
  LevelQuestion? get question {
    final learner = _learners.keptSettings;
    final level = learner?.level;
    if (learner == null || level == null) return null;
    final offer = LevelOffer.tryOut(wish, level) ?? _learners.levelOffer;
    if (offer == null) return null;
    if (offer.kind == LevelStep.up &&
        !offer.isTryOut &&
        check() != CheckStanding.closed) {
      return null;
    }
    final prefs = sheet();
    return (
      offer: offer,
      change: LevelChange.of(
        learner,
        offer.to,
        course: course(),
        sheetAt: prefs == null
            ? null
            : (level) => prefs.isOn(byDefault: sheetAt(level)),
      ),
    );
  }

  bool get mayAsk => !_asked && question != null;

  /// The page has asked: not again before the next start, whatever they say or
  /// don't say.
  void asked() => _asked = true;

  /// What they said to [offer], which still stands ([question]). A level they
  /// take is theirs at once, as the profile on the phone has it.
  void answer(LevelOffer offer, {required bool taken}) =>
      unawaited(_learners.answerLevel(offer, taken: taken));

  /// A conversation ended: its review, half a minute later, may bring one.
  void talkEnded() => _talked = true;

  /// The review of the last conversation is written.
  void reviewed() {
    _ask();
    _talked = false;
  }

  /// The tutor's page comes (again): the review may be written by now.
  void visited() => _ask();

  void _ask() {
    if (_talked && !_asked) unawaited(_learners.refreshLevelOffer());
  }

  /// Another learner: nothing of the last one's.
  void forget() => _asked = _talked = false;
}
