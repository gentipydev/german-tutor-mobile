import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../live/viseme_estimator.dart';
import '../screens/onboarding_lines.dart';
import '../widgets/tutor_character.dart';
import '../widgets/placement/tutor_outline.dart';
import 'tutor_figure.dart';
import 'tutor_lines.dart';

/// Whether a tutor is "er" or "sie": the forms their texts take.
enum TutorGender {
  male(noun: 'Tutor', their: 'seine', theirEn: 'his'),
  female(noun: 'Tutorin', their: 'ihre', theirEn: 'her');

  const TutorGender({
    required this.noun,
    required this.their,
    required this.theirEn,
  });

  /// What they are: "Tutor", "Tutorin".
  final String noun;

  /// "Nico schreibt noch seine Notizen", "Emma schreibt noch ihre Notizen";
  /// and in English.
  final String their, theirEn;
}

/// Someone who teaches: everything about them, as data. The pages show and
/// say whatever the tutor they're given has (`TutorPresence.tutor`), so a new
/// tutor is a new entry in `Tutors.all`, with a Rive file, recordings and
/// line data, and no change to any page.
@immutable
class Tutor {
  const Tutor({
    required this.id,
    required this.name,
    required this.gender,
    required this.teaches,
    required this.teachesEn,
    required this.figure,
    required this.outline,
    required this.voice,
    required this.clips,
    required this.lines,
  });

  /// What the backend calls them (`app/tutor/registry.py`), and the app's
  /// store of the learner's choice.
  final String id;

  final String name;
  final TutorGender gender;

  /// How they teach, in a few words, for the carousel; and in English.
  final String teaches, teachesEn;

  /// Their face, and the room it takes on the page.
  final TutorFigure figure;
  final TutorOutline outline;

  final TutorVoice voice;

  /// The folder with their recordings, under `assets/`.
  final String clips;

  /// What they say from them.
  final TutorLines lines;

  /// "Hallo! Ich bin Emma.": how they introduce themselves in the carousel at
  /// this time of day, as a line like any other: a brow flash as they start, a
  /// nod on their name, a blink in the greeting's long pause if it has one.
  OnboardingLine introduction(DateTime now) {
    final greeting = lines.greetings.at(now);
    return OnboardingLine(
      text: '${greeting.text} Ich bin $name.',
      clip: greeting.aloneClip,
      mouth: greeting.alone,
      end: greeting.introEnd,
      face: [
        FaceCue(math.max(1, greeting.browAt), gesture: TutorGesture.browFlash),
        if (greeting.pauseAt case final at?)
          FaceCue(at, gesture: TutorGesture.blink),
        FaceCue(greeting.nodAt, gesture: TutorGesture.nod),
      ],
    );
  }

  @override
  String toString() => 'Tutor($id)';
}

/// A tutor's voice.
@immutable
class TutorVoice {
  const TutorVoice(this.name, {this.vowels = const VowelBands()});

  /// GPT-Live's name for it. The recordings are takes of it; in a live
  /// lesson the backend picks it.
  final String name;

  /// How the mouth reads vowels off it in a live lesson, where nothing is
  /// timed by hand.
  final VowelBands vowels;
}
