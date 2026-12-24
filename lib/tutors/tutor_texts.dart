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

  /// The card before the first conversation: that the tutor is an AI, what
  /// goes to whom, what is kept, and from what age, each German with its
  /// English. The learner agrees to exactly this: when it changes,
  /// `VoiceConsent.current` goes up.
  (String, String) get isAnAi =>
      ('$name antwortet mit KI', '$name answers with AI');
  List<(String, String)> get voiceGoes => [
    (
      'Im Gespräch gehen Stimme, Lernprofil und ${name}s Notizen an OpenAI '
          '(USA).',
      "In a conversation, your voice, your learning profile and $name's "
          'notes go to OpenAI (USA).',
    ),
    (
      'Sprechi speichert Text, nie die Stimme.',
      'Sprechi keeps text, never your voice.',
    ),
    (
      'In den Einstellungen änderbar.',
      'You can change this in the settings.',
    ),
    // (The last one: right above the button it speaks of.)
    (
      '„Einverstanden“ heißt auch: 16 oder älter.',
      '“I agree” also means: 16 or older.',
    ),
  ];

  /// The same in the settings (which say du), under "Erlaubt": a yes can be
  /// said there too, without the card.
  String get voiceGoesTo =>
      'Ab 16 Jahren. Im Gespräch gehen deine Stimme, dein Lernprofil und '
      '${name}s Notizen an OpenAI (USA).';
  String get voiceGoesToEn => 'From age 16. ${voiceGoes.first.$2}';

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
