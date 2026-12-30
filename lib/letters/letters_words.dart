import 'letter_models.dart';

/// One thing on the screen, in German, with its English for A0–A1.
typedef Both = ({String de, String en});

/// Every word of the exam letter's page that isn't the learner's or the
/// exam's own. Never whether they would pass: a sum, and "ungefähr".
abstract final class LetterWords {
  // ---- The menu
  static const Both title = (de: 'Prüfungsbrief', en: 'Exam letter');
  static const Both line = (
    de: 'Schreiben wie im DTZ, mit Punkten.',
    en: 'Writing as in the DTZ, with points.',
  );

  // ---- Before it
  static const close = 'Schließen';
  static const Both what = (
    de: 'Zwei Aufgaben zur Wahl und 30 Minuten Zeit, wie in der Prüfung.',
    en: 'Two tasks to choose from and 30 minutes, as in the exam.',
  );
  static const Both then = (
    de:
        'Danach gibt es Punkte nach den vier Kriterien der Prüfung. Die Fehler '
        'sind im Text markiert.',
    en:
        "Then there are points by the exam's four criteria. The mistakes are "
        'marked in the text.',
  );
  static const Both noHelp = (
    de: 'Ohne Wörterbuch und ohne Autokorrektur.',
    en: 'No dictionary and no autocorrect.',
  );
  static Both left(int n) => switch (n) {
    0 => noneLeft,
    1 => (de: 'Ein Brief ist noch frei.', en: 'One more letter is free.'),
    _ => (de: 'Noch $n Briefe.', en: '$n more letters.'),
  };
  static const Both more = (de: 'Mehr Briefe', en: 'More letters');
  static const Both begin = (de: 'Anfangen', en: 'Begin');
  static const Both mine = (de: 'Geschriebene Briefe', en: 'Written letters');
  static String to(String name) => 'An $name';
  static const Both beingMarked = (de: 'wird bewertet', en: 'being marked');
  static const Both unmarked = (de: 'nicht bewertet', en: 'not marked');

  /// Under everything: what this is, and what it isn't.
  static const Both ours = (
    de:
        'Eine Übung von Sprechi mit eigenen Aufgaben, kein Angebot der '
        'Prüfungsstellen. Die Punkte schätzt eine KI.',
    en:
        "Practice by Sprechi with our own tasks, not by the exam's makers. "
        'An AI estimates the points.',
  );

  // ---- The rule for B1
  static const Both rule = (
    de: 'Was braucht man für B1?',
    en: 'What does it take for B1?',
  );
  static const speaking = 'Sprechen';
  static const listening = 'Hören und Lesen';
  static const writing = 'Schreiben';
  static const and = 'und', or = 'oder';
  static const Both ruleSays = (
    de:
        'B1 im Sprechen, B1 in einem der beiden schriftlichen Teile und '
        'mindestens A2 im anderen.',
    en:
        'B1 in speaking, B1 in one of the two written parts, and at least A2 '
        'in the other.',
  );
  static const Both ruleWriting = (
    de:
        'Im Schreiben gibt es bis zu 20 Punkte: ab 15 ist es B1, ab 7 A2. Mit '
        'weniger als 7 gibt es kein B1.',
    en:
        'Writing gives up to 20 points: B1 from 15, A2 from 7. With fewer than '
        '7 there is no B1.',
  );

  // ---- The tasks
  static const Both choose = (de: 'Welche Aufgabe?', en: 'Which task?');
  static const Both points = (
    de: 'Zu diesen vier Punkten:',
    en: 'About these four points:',
  );
  static const Both take = (de: 'Diese Aufgabe', en: 'This task');
  static const Both other = (de: 'Andere Aufgabe', en: 'The other task');
  static const Both theTask = (de: 'Die Aufgabe', en: 'The task');
  static const Both drop = (de: 'Brief weglegen', en: 'Put the letter away');
  static const Both reallyDrop = (
    de: 'Der Text wird gelöscht. Das kostet keinen Brief.',
    en: 'The text will be deleted. It costs no letter.',
  );

  /// Of one on its way: it may have arrived after all, and only the answer
  /// was lost. (Then it is in the list.)
  static const Both reallyDropHere = (
    de: 'Der Text wird vom Handy gelöscht.',
    en: 'The text will be deleted from the phone.',
  );
  static const Both yesDrop = (de: 'Löschen', en: 'Delete');
  static const Both noDrop = (de: 'Behalten', en: 'Keep');

  // ---- Writing
  static Both time(Duration left) {
    if (left <= Duration.zero) return timeOver;
    final n = (left.inSeconds + 59) ~/ 60;
    return n <= 1
        ? (de: 'Noch eine Minute', en: 'One more minute')
        : (de: 'Noch $n Minuten', en: '$n more minutes');
  }

  static const Both timeOver = (de: 'Die Zeit ist um.', en: 'The time is up.');
  static const Both onlyHandIn = (
    de: 'Jetzt kann der Brief nur noch abgegeben werden.',
    en: 'Now the letter can only be handed in.',
  );
  static const field = 'Der Brief';
  static String words(int n) => n == 1 ? '1 Wort' : '$n Wörter';
  static const Both handIn = (de: 'Abgeben', en: 'Hand in');
  static const Both reallyHandIn = (
    de: 'Danach lässt sich nichts mehr ändern.',
    en: 'After that nothing can be changed.',
  );
  static const Both writeOn = (de: 'Weiterschreiben', en: 'Go on writing');
  static Both tooShort(int words) => (
    de: 'Für Punkte braucht der Brief mindestens $words Wörter.',
    en: 'For points the letter needs at least $words words.',
  );
  static const Both full = (
    de: 'Länger kann der Brief nicht sein.',
    en: "The letter can't be any longer.",
  );
  static const Both anew = (de: 'Neu anfangen', en: 'Begin again');

  // ---- On its way
  static const Both sending = (
    de: 'Der Brief wird gesendet.',
    en: 'The letter is being sent.',
  );
  static const Both marking = (
    de: 'Der Brief wird bewertet.',
    en: 'The letter is being marked.',
  );
  static const Both takes = (
    de: 'Das dauert etwa eine halbe Minute. Das Ergebnis steht auch später hier.',
    en: 'It takes about half a minute. The result is here later, too.',
  );
  static const Both notSent = (
    de: 'Der Brief ist noch nicht angekommen.',
    en: "The letter hasn't arrived yet.",
  );
  static const Both saved = (
    de: 'Er ist auf dem Handy gespeichert.',
    en: 'It is saved on the phone.',
  );
  static const Both waits = (
    de: 'Er ist auf dem Handy gespeichert, und Sprechi versucht es weiter.',
    en: 'It is saved on the phone, and Sprechi keeps trying.',
  );
  static const Both sendAgain = (de: 'Nochmal senden', en: 'Send again');
  static const Both notMarked = (
    de: 'Die Bewertung hat nicht geklappt. Das kostet keinen Brief.',
    en: "Marking it didn't work. It costs no letter.",
  );
  static const Both noneLeft = (
    de: 'Es ist kein Brief mehr frei.',
    en: 'There is no letter left.',
  );
  static const Both stillHere = (
    de: 'Der Text ist noch auf dem Handy.',
    en: 'The text is still on the phone.',
  );
  static const Both refused = (
    de: 'Dieser Brief konnte nicht angenommen werden.',
    en: "This letter couldn't be taken.",
  );
  static const Both costNothing = (
    de: 'Er hat nichts gekostet.',
    en: 'It cost nothing.',
  );
  static const Both notLoaded = (
    de: 'Der Prüfungsbrief lässt sich gerade nicht laden.',
    en: "The exam letter can't be loaded right now.",
  );
  static const Both notReached = (
    de: 'Das geht gerade nicht. Ist das Handy online?',
    en: "That doesn't work right now. Is the phone online?",
  );
  static const Both retry = (de: 'Nochmal versuchen', en: 'Try again');

  // ---- The result
  static Both sum(int points, int most) =>
      (de: '$points von $most Punkten', en: '$points of $most points');

  /// What the exam makes of such a sum: its rule, not what the learner is. Near
  /// a limit it says so: the points are an estimate, and one or two more or
  /// fewer would be another level.
  static Both means(double points) => switch (points) {
    >= 17 => (
      de: 'In der Prüfung ist das Schreiben ab 15 Punkten B1.',
      en: 'In the exam, writing is B1 from 15 points on.',
    ),
    >= 15 => (
      de: 'In der Prüfung ist das Schreiben ab 15 Punkten B1. Das ist knapp.',
      en: 'In the exam, writing is B1 from 15 points on. This is close.',
    ),
    >= 13 => (
      de:
          'In der Prüfung ist das Schreiben ab 15 Punkten B1. Es fehlt nicht '
          'viel.',
      en: 'In the exam, writing is B1 from 15 points on. Not much is missing.',
    ),
    >= 9 => (
      de: 'In der Prüfung ist das Schreiben ab 7 Punkten A2, ab 15 Punkten B1.',
      en: 'In the exam, writing is A2 from 7 points on, and B1 from 15.',
    ),
    >= 7 => (
      de:
          'In der Prüfung ist das Schreiben ab 7 Punkten A2. Das ist knapp: '
          'Mit weniger gibt es kein B1, auch wenn das Sprechen gut ist.',
      en:
          'In the exam, writing is A2 from 7 points on. This is close: with '
          'fewer there is no B1, even if the speaking is good.',
    ),
    > 0 => (
      de:
          'Mit weniger als 7 Punkten im Schreiben gibt es in der Prüfung kein '
          'B1, auch wenn das Sprechen gut ist.',
      en:
          'With fewer than 7 points in writing there is no B1 in the exam, '
          'even if the speaking is good.',
    ),
    _ => (
      de:
          'Für diesen Text gibt es keine Punkte: Er passt nicht zur Aufgabe, '
          'oder er ist nicht auf Deutsch.',
      en:
          "There are no points for this text: it doesn't fit the task, or it "
          "isn't in German.",
    ),
  };
  static const Both task = (
    de: 'Die vier Punkte der Aufgabe',
    en: "The task's four points",
  );
  static Both done(PointDone done) => switch (done) {
    PointDone.clear => (de: 'klar', en: 'clear'),
    PointDone.helped => (de: 'nicht ganz klar', en: 'not quite clear'),
    PointDone.missing => (de: 'fehlt', en: 'missing'),
  };
  static const Both text = (de: 'Der Brief', en: 'The letter');
  static const Both tap = (
    de: 'Ein Tipp auf die Farbe zeigt, wie es richtig ist.',
    en: 'A tap on the colour shows how it is right.',
  );
  static const Both noMistakes = (
    de: 'Keine sicheren Fehler gefunden.',
    en: 'No certain mistakes found.',
  );
  static const Both forgotten = (
    de: 'Der Text ist nicht mehr gespeichert.',
    en: 'The text is no longer kept.',
  );
  static const Both next = (de: 'Als Nächstes', en: 'What to do next');
  static const Both nextReview = (
    de: 'Die Fehler aus dem Brief kommen beim Wiederholen dran.',
    en: 'The mistakes of the letter come back in the review.',
  );

  // ---- The question before the first letter (`WritingConsent`)
  static const Both anAi = (
    de: 'Eine KI bewertet den Brief',
    en: 'An AI marks the letter',
  );
}
