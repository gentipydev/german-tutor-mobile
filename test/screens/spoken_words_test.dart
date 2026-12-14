import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/spoken_progress.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';

/// The lines whose words are shown as he says them: all of onboarding's,
/// and the placement check's but his reactions (said, never shown).
List<OnboardingLine> _shown(Tutor tutor) {
  final placement = tutor.lines.placement;
  return [
    ...tutor.lines.onboarding.all,
    ...placement.all.where(
      (line) =>
          !placement.right.contains(line) &&
          !placement.wrong.contains(line) &&
          !placement.unsure.contains(line),
    ),
  ];
}

void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _words(tutor));
  }
}

void _words(Tutor tutor) {
  final spokenWordStarts = tutor.lines.words;

  test('every shown line has a start for each of its words, in order, '
      'within its clip', () {
    for (final line in _shown(tutor)) {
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
      final line = tutor.lines.onboarding.bridge;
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
      final line = tutor.lines.placement.results[level]!;
      final at = SpokenProgress.wordAt(line, level.code);
      expect(at, isNotNull, reason: '${level.code} is in "${line.text}"');
      expect(at, lessThan(line.end));
    }
    // A0's result says no level.
    expect(
      SpokenProgress.wordAt(tutor.lines.placement.results[CefrLevel.a0]!, 'A0'),
      isNull,
    );
  });

  test('the carousel\'s greetings have one too, "Ich" and the name among '
      'them', () {
    for (final greeting in tutor.lines.greetings.all) {
      final starts = spokenWordStarts[greeting.aloneClip]!;
      final words = SpokenText.words('${greeting.text} Ich bin ${tutor.name}.');
      expect(starts, hasLength(words.length), reason: greeting.aloneClip);
      expect(starts, orderedEquals([...starts]..sort()));
      final ich = starts[words.length - 3], name = starts.last;
      expect((ich - greeting.introAt).abs(), lessThanOrEqualTo(60));
      expect((name - greeting.nameAt).abs(), lessThanOrEqualTo(110));
    }
  });
}
