import 'package:flutter/foundation.dart';

import '../live/voice_clip.dart';
import '../tutors/tutors.dart';
import '../widgets/spoken_text.dart';
import 'onboarding_lines.dart';

/// How far Nico has got in each line he says on a page, word by word, for
/// the captions that light up as he speaks ([SpokenText]).
///
/// A line shown before he says it waits unlit ([start]); while he says it,
/// its [cues] light each word as it's heard (from [Tutors.wordStarts], the
/// forced alignment of the installed clips); once he's through it, or stops,
/// or it goes by without his voice, it's [whole]. A line without word times
/// is always whole.
class SpokenProgress {
  /// A word lights this long before the aligner says it starts: the
  /// aligner is usually a little late, and a caption that leads its sound a
  /// hair reads as in time with it (the sign-in's captions lead by 100 ms).
  static const leadMs = 80;

  final _said = <OnboardingLine, ValueNotifier<int>>{};

  /// How many words of [line] he has said; for [SpokenText.said].
  ValueListenable<int> of(OnboardingLine line) => _of(line);

  ValueNotifier<int> _of(OnboardingLine line) =>
      _said[line] ??= ValueNotifier(timed(line) ? 0 : count(line));

  /// Whether [line] has word times (else it's always shown whole).
  static bool timed(OnboardingLine line) {
    final starts = Tutors.wordStarts(line.clip);
    return starts != null && starts.length == count(line);
  }

  /// How many words [line] has, as shown.
  static int count(OnboardingLine line) => SpokenText.words(line.text).length;

  /// [line] is about to be said: unlit.
  void start(OnboardingLine line) {
    if (timed(line)) _of(line).value = 0;
  }

  /// [line] is through, stopped or not to be heard: all lit.
  void whole(OnboardingLine line) => _of(line).value = count(line);

  /// The cues that light [line]'s words as the player gets to them, each run
  /// through [guard] (the page's "only while this line runs"); none for a
  /// line without word times.
  List<ClipCue> cues(
    OnboardingLine line, {
    VoidCallback Function(VoidCallback action)? guard,
  }) {
    if (!timed(line)) return const [];
    final starts = Tutors.wordStarts(line.clip)!;
    final said = _of(line);
    return [
      for (final (i, start) in starts.indexed)
        ClipCue(
          Duration(milliseconds: start < leadMs ? 0 : start - leadMs),
          (guard ?? (a) => a)(() {
            if (said.value < i + 1) said.value = i + 1;
          }),
        ),
    ];
  }

  /// When the word of [line] that holds [part] starts, in ms into its clip;
  /// null if it has none, or no word times.
  static int? wordAt(OnboardingLine line, String part) {
    if (!timed(line)) return null;
    final words = SpokenText.words(line.text);
    final i = words.indexWhere((w) => w.contains(part));
    return i < 0 ? null : Tutors.wordStarts(line.clip)![i];
  }

  void dispose() {
    for (final said in _said.values) {
      said.dispose();
    }
    _said.clear();
  }
}
