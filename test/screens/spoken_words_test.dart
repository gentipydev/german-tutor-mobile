import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/placement_lines.dart';
import 'package:german_tutor_mobile/screens/spoken_progress.dart';
import 'package:german_tutor_mobile/screens/spoken_words.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';

/// The lines whose words are shown as he says them: all of onboarding's,
/// and the placement check's but his reactions (said, never shown).
final _shown = [
  ...OnboardingLine.all,
  ...PlacementLines.all.where(
    (line) =>
        !PlacementLines.right.contains(line) &&
        !PlacementLines.wrong.contains(line) &&
        !PlacementLines.unsure.contains(line),
  ),
];

void main() {
  test('every shown line has a start for each of its words, in order, '
      'within its clip', () {
    for (final line in _shown) {
      final starts = spokenWordStarts[line.clip];
      expect(starts, isNotNull, reason: '${line.clip} has no word times');
      expect(
        starts!.length,
        SpokenText.words(line.text).length,
        reason: '${line.clip}: one start per shown word',
      );
      for (var i = 1; i < starts.length; i++) {
        expect(
          starts[i],
          greaterThanOrEqualTo(starts[i - 1]),
          reason: line.clip,
        );
      }
      expect(starts.first, greaterThanOrEqualTo(0), reason: line.clip);
      expect(starts.last, lessThan(line.end), reason: line.clip);
      expect(SpokenProgress.timed(line), isTrue, reason: line.clip);
    }
  });

  test(
    'a line lights word by word: one cue per word, a little ahead of it',
    () {
      final progress = SpokenProgress();
      addTearDown(progress.dispose);
      const line = OnboardingLine.bridge;
      final said = progress.of(line);
      expect(said.value, 0, reason: 'unlit until he says it');
      final cues = progress.cues(line);
      final starts = spokenWordStarts[line.clip]!;
      expect(cues, hasLength(starts.length));
      for (final (i, cue) in cues.indexed) {
        final ahead = starts[i] - SpokenProgress.leadMs;
        expect(cue.at.inMilliseconds, ahead < 0 ? 0 : ahead);
      }
      cues[2].run();
      expect(said.value, 3);
      cues[1].run(); // late, never back
      expect(said.value, 3);
      progress.whole(line);
      expect(said.value, SpokenText.words(line.text).length);
      progress.start(line);
      expect(said.value, 0);
    },
  );

  test('the level reveal lands on the word that says the level', () {
    for (final level in [
      CefrLevel.a1,
      CefrLevel.a2,
      CefrLevel.b1,
      CefrLevel.b2,
    ]) {
      final line = PlacementLines.results[level]!;
      final at = SpokenProgress.wordAt(line, level.code);
      expect(at, isNotNull, reason: '${level.code} is in "${line.text}"');
      expect(at, lessThan(line.end));
    }
    // A0's result says no level.
    expect(
      SpokenProgress.wordAt(PlacementLines.results[CefrLevel.a0]!, 'A0'),
      isNull,
    );
  });
}
