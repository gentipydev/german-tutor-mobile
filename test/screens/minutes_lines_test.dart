import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/spoken_progress.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';

import 'clip_checks.dart';

// The tutor page's gift (2026-12-18, "deine 10 Minuten") is timed by hand to
// these exact recordings, as the mic page's lines are. If it is re-recorded
// (record_greetings.py minutes_gift), these fail until that tutor's line
// (Nico's: minutes_lines.dart, Emma's: emma_minutes.dart) is re-timed.
void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _gift(tutor));
  }
}

void _gift(Tutor tutor) {
  final OnboardingLine line = tutor.lines.minutes.gift;
  final clip = ClipFrames(line.clip);

  test('one line, its own clip, the same words for every tutor', () {
    expect(tutor.lines.minutes.all, [line]);
    expect(line.clip, '${tutor.clips}/minutes/gift.m4a');
    expect(
      line.text,
      'Ich schenke dir jede Woche zehn Minuten mit\u00A0mir. '
      'Tipp einfach aufs Mikro!',
    );
    // A gift, never a price.
    expect(line.text, isNot(matches(RegExp('gratis|kostenlos|frei'))));
    // Its words are true where the minutes come back every week.
    expect(tutor.lines.minutes.period, MinutesPeriod.week);
  });

  // It ends in their smile (wide), as the mic page's lines do.
  fitsItsClip(clip, line.mouth, last: TutorViseme.wide);

  test('they start at once, so their voice comes with the words', () {
    expect(
      clip.loud.indexOf(true) * ClipFrames.frameMs,
      lessThanOrEqualTo(100),
    );
  });

  test('it ends at end, then they are quiet', () {
    expect(clip.near(line.end, clip.offset), isNotEmpty);
    expect(clip.quietFor(line.end + 30, clip.length), isTrue);
    expect(line.end, lessThan(clip.length));
  });

  test('every word has its time, in order, within the line', () {
    expect(SpokenProgress.timed(line), isTrue);
    final starts = tutor.lines.words[line.clip]!;
    expect(starts, hasLength(SpokenText.words(line.text).length));
    expect(starts, orderedEquals([...starts]..sort()));
    expect(starts.last, lessThan(line.end));
    // The page lights the minutes on "zehn" and glances at the orb on
    // "Mikro": both are words it can find.
    expect(SpokenProgress.wordAt(line, 'zehn'), isNotNull);
    expect(SpokenProgress.wordAt(line, 'Mikro'), isNotNull);
    expect(
      clip.quietFor(
        SpokenProgress.wordAt(line, 'zehn')!,
        SpokenProgress.wordAt(line, 'zehn')! + 120,
      ),
      isFalse,
    );
  });

  test('every m and p has its lips together', () {
    final shut = [
      for (final key in line.mouth.keys)
        if (key.$2 == TutorViseme.bmp) key.$1,
    ];
    // Minuten, mit, mir, Tipp, Mikro.
    expect(shut, hasLength(5));
  });

  test('their face: encouraging, one nod on "zehn", a blink in the pause', () {
    expect(line.face.first.at, 0);
    expect(line.face.first.mood, TutorMood.encouraging);
    final nods = [
      for (final cue in line.face)
        if (cue.gesture == TutorGesture.nod) cue.at,
    ];
    expect(nods, hasLength(1));
    final ten = SpokenProgress.wordAt(line, 'zehn')!;
    expect(nods.single - ten, inInclusiveRange(0, 120));
    expect(clip.quietFor(nods.single + 60, nods.single + 250), isFalse);
    final blinks = [
      for (final cue in line.face)
        if (cue.gesture == TutorGesture.blink) cue.at,
    ];
    expect(blinks, hasLength(1));
    expect(clip.quietFor(blinks.single - 30, blinks.single + 150), isTrue);
  });

  test('its English for A0 and A1 only', () {
    expect(line.hint, isNotEmpty);
    for (final level in CefrLevel.values) {
      final shown = level == CefrLevel.a0 || level == CefrLevel.a1;
      expect(line.hintFor(level), shown ? line.hint : isNull);
    }
  });
}
