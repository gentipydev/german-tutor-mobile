import 'tutor.dart';

/// Every text with a tutor's name in it, with the forms that go with the
/// name: in one place, so no page can be about the wrong one.
extension TutorTexts on Tutor {
  // The carousel.
  String get learnWith => 'Mit $name lernen';
  String get learnWithEn => 'Learn with $name';
  String get stayWith => 'Bei $name bleiben';
  String get stayWithEn => 'Stay with $name';

  /// "Emma, Tutorin, 2 von 2": who is in the middle, for screen readers.
  String placeOf(int place, int count) =>
      '$name, ${gender.noun}, $place von $count';

  // The tutor page.
  String get tapToTalk => 'Tap to start talking with $name';
  String get isThinking => '$name is thinking';
  String get unreachable =>
      "$name can't be reached right now. Please try again in a moment.";
  String get micToTalk =>
      'Allow the microphone in Settings to talk with $name.';

  /// The card after a free conversation.
  String get talkWith => 'Gespräch mit $name';

  // The notebook: each German, and its English help line.
  String get talk => 'Mit $name sprechen';
  String get notesHere =>
      'Nach jedem Gespräch notiert $name hier Wörter, Übungen und einen '
      'kurzen Rückblick.';
  String get notesHereEn =>
      'After each conversation, $name notes words, practice and a short '
      'recap here.';
  String get nothingToPractise =>
      'Noch nichts zu üben. Was öfter vorkommt, notiert $name hier.';
  String get nothingToPractiseEn =>
      'Nothing to practise yet. What keeps coming up, $name notes here.';
  String get stillWriting => '$name schreibt noch ${gender.their} Notizen …';
  String get stillWritingEn =>
      '$name is still writing ${gender.theirEn} notes…';
  String get stillLooking => '$name schaut noch drüber …';
  String get stillLookingEn => '$name is still looking it over…';
  String get explainedIt => '$name hat es erklärt';
  String get explainedItEn => '$name explained it';
  String get recast => '$name hat es im Gespräch verbessert.';
  String get recastEn => '$name corrected it in the conversation.';
}
