import '../../../theme/app_tokens.dart';

/// When what happens as a sentence turns into the next one (2026-12-23), one
/// thing after the other: what was, goes; the words that change places are
/// lifted, carried and set down while the others make room; the letters and
/// words that are new come in; and once the words stand, the sign draws
/// itself.
///
/// Every `t` is the share of [change] that has passed.
abstract final class StageTiming {
  /// The words, from one state to the next.
  static const change = Duration(milliseconds: 1300);

  /// The sign of the new state, from the moment its words stand.
  static const draw = Duration(milliseconds: 500);

  /// A state's sign alone, as the stage first shows it.
  static const sign = Duration(milliseconds: 750);

  /// How far letters roll, of their line's height.
  static const roll = 0.55;

  /// Soft off the mark and soft into place.
  static double smooth(double x) {
    final p = x.clamp(0.0, 1.0);
    return p * p * (3 - 2 * p);
  }

  /// The app's spring from rest: it takes about 610 ms, and is as good as
  /// there after 400 ([_there]).
  static double _settle(double x) =>
      AppMotion.settle.transform(x.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  static const _spring = 0.47, _there = 0.31;

  /// How far what goes is gone: words, letters, tags and lines.
  static double go(double t) => smooth(t / 0.20);

  // ---- A word that flies -----------------------------------------------------

  /// How far it is along its way, and how high (1: the whole lift).
  static double along(double t) => smooth((t - 0.10) / 0.52);
  static double up(double t) => smooth(t / 0.16) * _down(t);
  static double _down(double t) => 1 - smooth((t - 0.56) / 0.16);

  /// The same for one that was in the air already, [from] of the lift.
  static double upFrom(double from, double t) =>
      (from + (1 - from) * smooth(t / 0.16)) * _down(t);

  /// By now it stands.
  static const landed = 0.72;

  /// How far its own letters have made room for new ones: before it is
  /// carried far.
  static double inner(double t) => smooth((t - 0.04) / 0.24);

  // ---- The others --------------------------------------------------------------

  /// How far a word that stays on its line has made room. [flight]: whether
  /// others fly meanwhile. [alone]: nothing goes, comes or turns, so there is
  /// nothing to wait for.
  static double slide(double t, {required bool flight, bool alone = false}) =>
      flight
      ? smooth((t - 0.12) / 0.48)
      : _settle((t - (alone ? 0 : 0.12)) / _spring);

  /// How far a new word has come in.
  static double come(double t, {required bool flight}) =>
      smooth((t - comeFrom(flight: flight)) / 0.30);
  static double comeFrom({required bool flight}) => flight ? 0.55 : 0.30;

  /// How far letters that began to roll in at [from] have come.
  static double letters(double t, double from) => _settle((t - from) / _spring);

  /// When a word's new letters begin to roll in: at once, or, where letters
  /// or words that stay have to make [room] first, once they have. [air]: a
  /// word that flies has its room on its own tile.
  static double lettersFrom({
    required bool room,
    required bool flight,
    required bool air,
  }) => switch ((room, air, flight)) {
    (false, _, _) => 0.15,
    (true, true, _) => 0.26,
    (true, false, true) => 0.46,
    (true, false, false) => 0.25,
  };

  // ---- When the words stand ------------------------------------------------------

  /// When words that slide, new words, and letters that began at [from] can
  /// be read where they belong; and when they have come to rest.
  static double slid({required bool flight, bool alone = false}) =>
      flight ? 0.60 : (alone ? 0 : 0.12) + _there;
  static double came({required bool flight}) => comeFrom(flight: flight) + 0.25;
  static double lettersCame(double from) => from + _there;
  static double slideRests({required bool flight, bool alone = false}) =>
      flight ? 0.60 : (alone ? 0 : 0.12) + _spring;
  static double comeRests({required bool flight}) =>
      comeFrom(flight: flight) + 0.30;
  static double lettersRest(double from) => from + _spring;
}
