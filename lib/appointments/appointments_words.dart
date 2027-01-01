import '../course/allowance.dart';

/// One thing on the screen, in German, with its English for A0–A1.
typedef Both = ({String de, String en});

/// Every word of the learner's own appointment that isn't the backend's: its
/// page, its card in the menu, Heute's line, the notification.
abstract final class AppointmentWords {
  // ---- The menu and Heute
  static const Both title = (de: 'Termin üben', en: 'Practise an appointment');
  static const Both line = (
    de: 'Amt, Arzt oder ein Brief: vorher einmal üben.',
    en: 'Office, doctor or a letter: practise it first.',
  );
  static const Both tomorrow = (
    de: 'Morgen ist der Termin. Noch einmal üben?',
    en: 'The appointment is tomorrow. Practise once more?',
  );

  static const Both callTomorrow = (
    de: 'Morgen rufst du beim Amt an. Vorher einmal üben?',
    en: 'You phone the office tomorrow. Practise first?',
  );

  /// The card in the menu while one is to come ([at]): "Morgen, 9:30 Uhr".
  static Both toCome(Both at, {required bool letter}) => letter
      ? (
          de: '${at.de}: Anruf beim Amt',
          en: '${at.en}: phone call to the office',
        )
      : at;

  /// Heute on the day itself: what stands on its card.
  static Both onTheDay(Both at, {required bool letter}) => letter
      ? (
          de: '${at.de}: alles für den Anruf beim Amt.',
          en: '${at.en}: everything for the phone call.',
        )
      : (
          de: '${at.de}: alles für den Termin.',
          en: '${at.en}: everything for the appointment.',
        );

  // ---- Making one
  static const Both when = (
    de: 'Wann ist der Termin?',
    en: 'When is the appointment?',
  );
  static const Both dayToday = (de: 'Heute', en: 'Today');
  static const Both dayTomorrow = (de: 'Morgen', en: 'Tomorrow');
  static const Both dayOther = (de: 'Anderer Tag', en: 'Another day');
  static const Both time = (de: 'Um wie viel Uhr?', en: 'At what time?');
  static const Both timePick = (de: 'Uhrzeit wählen', en: 'Choose a time');
  static const Both timeOpen = (
    de: 'Weiß ich noch nicht',
    en: "I don't know yet",
  );
  static const Both where = (de: 'Wo ist der Termin?', en: 'Where is it?');
  static const Both matter = (de: 'Worum geht es?', en: 'What is it about?');
  static const Both matterHint = (
    de: 'In ein paar Worten, auch in deiner Sprache',
    en: 'In a few words, in your own language too',
  );
  static const Both matterPrivate = (
    de:
        'Bitte ohne Namen und Nummern. Gespeichert wird der Text nur auf '
        'diesem Handy.',
    en: 'No names or numbers, please. The text is only stored on this phone.',
  );
  static const Both writing = (
    de: 'Deine drei Sätze werden geschrieben …',
    en: 'Writing your three sentences …',
  );
  static const next = 'Weiter';

  // ---- A letter: they phone the office about it
  static const Both gotLetter = (
    de: 'Ich habe einen Brief vom Amt',
    en: "I've got a letter from an office",
  );
  static const Both gotLetterLine = (
    de: 'Den Anruf beim Amt vorher üben.',
    en: 'Practise the phone call to the office first.',
  );
  static const Both whichLetter = (
    de: 'Was steht im Brief?',
    en: 'What does the letter say?',
  );
  static const Both whenCall = (
    de: 'Wann möchtest du anrufen?',
    en: 'When do you want to phone them?',
  );
  static const Both onlyTheDay = (
    de: 'Nicht der Tag im Brief, sondern der Tag für deinen Anruf.',
    en: 'Not the date in the letter, but the day of your phone call.',
  );

  // ---- The appointment
  static const Both sentences = (
    de: 'Deine drei Sätze',
    en: 'Your three sentences',
  );
  static const Both waiting = (
    de:
        'Ohne Internet sind das allgemeine Sätze. Deine eigenen kommen, '
        'sobald du wieder online bist.',
    en:
        'Without internet these are general sentences. Your own come once '
        "you're online again.",
  );
  // (True of him; but a rehearsal is a conversation, and the learner finds it
  // in the notebook like any other. So both are said.)
  static Both noReason(String tutor) => (
    de:
        '$tutor merkt sich den Tag und den Ort, nicht den Grund. Was ihr beim '
        'Üben sagt, steht danach im Notizbuch.',
    en:
        '$tutor remembers the day and the place, not the reason. What you say '
        'while practising is in the notebook afterwards.',
  );
  static Both noLetter(String tutor) => (
    de:
        '$tutor merkt sich nur den Tag, nicht, was im Brief steht. Was ihr '
        'beim Üben sagt, steht danach im Notizbuch.',
    en:
        '$tutor remembers only the day, not what the letter says. What you say '
        'while practising is in the notebook afterwards.',
  );

  /// The line to show at a counter, for a backend from before it sent one.
  static const Both show = (
    de: 'Ich lerne Deutsch. Bitte sprechen Sie langsam.',
    en: "I'm learning German. Please speak slowly.",
  );
  static const practise = 'Jetzt üben';

  /// A sentence that has worked in a rehearsal, for a screen reader: on the
  /// page it is a small tick.
  static const worked = 'Hat geklappt';
  static const Both sentencesAloud = (
    de: 'Sätze laut üben',
    en: 'Practise them aloud',
  );

  // ---- "Das wirst du gefragt", and practising it without the tutor
  static const Both asked = (
    de: 'Das wirst du gefragt',
    en: 'What they will ask you',
  );

  /// Under the first ones: how many more there are.
  static Both more(int questions) => switch (questions) {
    <= 0 => (de: 'Ohne Live-Minuten.', en: 'Without live minutes.'),
    1 => (
      de: 'Noch eine Frage, ohne Live-Minuten.',
      en: 'One more question, without live minutes.',
    ),
    _ => (
      de: 'Noch $questions Fragen, ohne Live-Minuten.',
      en: '$questions more questions, without live minutes.',
    ),
  };
  static const answer = 'Antworten üben';
  static const Both canAnswer = (
    de: 'So kann man antworten',
    en: 'How you can answer',
  );
  static const Both showAnswers = (
    de: 'Antworten zeigen',
    en: 'Show the answers',
  );
  static const Both showText = (de: 'Text zeigen', en: 'Show the text');
  static const Both slower = (de: 'Langsamer', en: 'More slowly');
  static const Both yourTake = (de: 'Deine Aufnahme', en: 'Your recording');
  static const hearTake = 'Deine Aufnahme anhören';
  static const Both noMic = (
    de: 'Ohne Mikrofon: Antworte laut und vergleiche.',
    en: 'No microphone: answer aloud and compare.',
  );
  static const Both noMicSentence = (
    de: 'Ohne Mikrofon: Lies den Satz laut.',
    en: 'No microphone: read the sentence aloud.',
  );

  static const Both backToIt = (
    de: 'Zurück zum Termin',
    en: 'Back to the appointment',
  );
  static const Both backToCall = (
    de: 'Zurück zum Anruf',
    en: 'Back to the phone call',
  );

  // ---- "Das nehme ich mit"
  static const Both papers = (
    de: 'Das nehme ich mit',
    en: "What I'll take along",
  );
  static const Both papersCall = (
    de: 'Das lege ich bereit',
    en: "What I'll have ready",
  );
  static const Both letterCounts = (
    de: 'Was in deinem Schreiben steht, zählt.',
    en: 'What your letter says is what counts.',
  );
  static const Both addPaper = (de: 'Etwas ergänzen', en: 'Add something');
  static const Both addHint = (
    de: 'Zum Beispiel: Lesebrille',
    en: 'For example: reading glasses',
  );
  static const Both addNow = (de: 'Hinzufügen', en: 'Add');
  static const Both onlyHere = (
    de: 'Das bleibt auf deinem Handy.',
    en: 'This stays on your phone.',
  );
  static String remove(String paper) => '$paper entfernen';

  /// Where they are, for a screen reader: on the page it is a row of dots.
  static String nth(int n, int of, {required bool question}) =>
      '${question ? 'Frage' : 'Satz'} $n von $of';
  static const Both goodToKnow = (de: 'Gut zu wissen', en: 'Good to know');
  static const Both inGermany = (
    de: 'Gilt für Deutschland.',
    en: 'This is for Germany.',
  );
  static const Both noAdvice = (
    de:
        'Zum Üben der Sprache, keine Rechtsberatung. Fragen zu deinen Rechten '
        'beantwortet das Amt oder eine Beratungsstelle.',
    en:
        'For practising the language, no legal advice. The office or an '
        'advice centre answers questions about your rights.',
  );
  static const Both change = (de: 'Ändern', en: 'Change');
  static const Both delete = (de: 'Löschen', en: 'Delete');
  static const Both deleteAsk = (
    de: 'Diesen Termin löschen?',
    en: 'Delete this appointment?',
  );
  static const Both deleteCallAsk = (
    de: 'Diesen Anruf löschen?',
    en: 'Delete this phone call?',
  );
  static const Both keep = (de: 'Behalten', en: 'Keep it');

  /// What the same office is called elsewhere.
  static String alsoCalled(List<String> names) => 'auch: ${names.join(', ')}';

  /// "Geprüft am 24.12.2026 · § 17 BMG".
  static Both checked(DateTime day, String source) => (
    // (A "§" stays with its number.)
    de:
        'Geprüft am ${day.day}.${day.month}.${day.year} · '
        '${source.replaceAll('§ ', '§\u00a0')}',
    en: 'Checked on ${day.day}/${day.month}/${day.year}',
  );

  // ---- The card for the day
  static Both card({required bool letter}) => letter
      ? (de: 'Karte für den Anruf', en: 'Card for the phone call')
      : (de: 'Karte für den Termin', en: 'Card for the appointment');
  static const Both cardLine = (
    de: 'Alles für den Tag, auch ohne Internet.',
    en: 'Everything for the day, also without internet.',
  );
  static const Both loudspeaker = (
    de: 'Mach beim Anruf den Lautsprecher an. Dann kannst du hier mitlesen.',
    en: 'Turn on the loudspeaker for the call. Then you can read along here.',
  );
  static const Both notUnderstood = (
    de: 'Wenn du etwas nicht verstehst',
    en: "If you don't understand something",
  );
  static const Both numbers = (de: 'Wichtige Nummern', en: 'Important numbers');

  // ---- The rehearsal: its rounds, and the minutes it takes
  static Both withTutor(String tutor) =>
      (de: 'Mit $tutor üben', en: 'Practise with $tutor');

  /// The rounds, by their numbers from 1.
  static const List<Both> rounds = [
    (de: 'Langsam', en: 'slowly'),
    (de: 'Normal', en: 'normal speed'),
    (de: 'Wie in echt', en: 'like the real thing'),
  ];

  /// A round that is done, for a screen reader: on the page it is a small tick.
  static const done = 'geschafft';
  static const Both madeUp = (
    de:
        'Du spielst eine erfundene Person. Name und Adresse stehen im Gespräch '
        'auf dem Bildschirm.',
    en:
        'You play a made-up person. Their name and address are on the screen '
        'during the call.',
  );
  static const Both roundTakes = (
    de: 'Eine Runde dauert 2 bis 4 Minuten.',
    en: 'A round takes 2 to 4 minutes.',
  );

  /// What a round takes and, where their minutes are counted, what is left of
  /// them: [minutes], too few for a whole round with [short].
  static Both left(MinutesPeriod period, int minutes, {bool short = false}) {
    final (de, en) = switch (period) {
      MinutesPeriod.day => ('Heute', 'today'),
      MinutesPeriod.week => ('Diese Woche', 'this week'),
    };
    final one = minutes == 1;
    if (short) {
      return (
        de:
            '$de ${one ? 'ist' : 'sind'} noch $minutes '
            '${one ? 'Minute' : 'Minuten'} da. Das ist etwas kurz für eine '
            'ganze Runde.',
        en:
            '$minutes ${one ? 'minute is' : 'minutes are'} left $en. That is a '
            'little short for a whole round.',
      );
    }
    return (
      de: '${roundTakes.de} $de sind noch $minutes da.',
      en: '${roundTakes.en} $minutes are left $en.',
    );
  }

  static Both usedUp(MinutesPeriod period) =>
      (de: MinutesWords.usedUp(period), en: MinutesWords.usedUpEn(period));

  // ---- In the rehearsal: the Spickzettel, and whom they play. (The tutor's page
  // avoids du and Sie.)
  static const Both theSentences = (
    de: 'Die drei Sätze',
    en: 'The three sentences',
  );
  static const Both others = (
    de: 'Andere Worte sind auch gut.',
    en: 'Other words are fine, too.',
  );
  static const Both part = (de: 'Die Rolle', en: 'Your part');
  static const Both allMadeUp = (
    de: 'Alles erfunden. Echte Daten braucht hier niemand.',
    en: "All made up. You don't need your real details here.",
  );
  static String role(String name) => 'Rolle: $name';
  static const Both name = (de: 'Name', en: 'Name');
  static const Both born = (de: 'Geburtsdatum', en: 'date of birth');
  static const Both address = (de: 'Adresse', en: 'address');
  static const Both phone = (de: 'Telefon', en: 'phone');
  static const Both file = (de: 'Aktenzeichen', en: 'file number');
  static const Both child = (de: 'Kind', en: 'child');
  static String childOf(String name, int age) => '$name, $age Jahre';
  static const Both notThere = (
    de:
        'Der Termin konnte nicht geladen werden. Es wurde keine Minute '
        'verbraucht.',
    en: "The appointment couldn't be loaded. No minutes were used.",
  );

  // ---- Afterwards
  static const Both howWasIt = (
    de: 'Wie war der Termin?',
    en: 'How was the appointment?',
  );
  static const Both howWasTheCall = (
    de: 'Wie war der Anruf?',
    en: 'How was the phone call?',
  );
  static Both tellHim(String tutor) => (
    de: '$tutor ist gespannt und fragt im nächsten Gespräch danach.',
    en: '$tutor would love to know and will ask in your next conversation.',
  );
  static const tell = 'Davon erzählen';
  static const Both another = (de: 'Neuer Termin', en: 'New appointment');

  // ---- What didn't work
  static const Both failed = (
    de: 'Das hat gerade nicht geklappt.',
    en: "That didn't work just now.",
  );
  static const Both badDate = (
    de: 'Dieser Tag geht nicht. Bitte wähle einen anderen.',
    en: "That day doesn't work. Please choose another one.",
  );
  static const Both noPlaces = (
    de: 'Dafür braucht es einmal Internet.',
    en: 'This needs the internet once.',
  );
  static const again = 'Nochmal versuchen';
  static const close = 'Schließen';

  /// The call, under the tutor until it starts.
  static Both call(Both place, {bool letter = false}) => letter
      ? (de: 'Anruf üben: ${place.de}', en: 'Practising the call: ${place.en}')
      : (de: 'Termin üben: ${place.de}', en: 'Practising: ${place.en}');

  /// The title of a call about a letter, on its page.
  static Both about(Both letter) =>
      (de: 'Anruf: ${letter.de}', en: 'Phone call: ${letter.en}');

  // ---- The notification: it shows on a locked screen, so it names no place
  // and no matter.
  static String notice({required bool help, bool letter = false}) {
    final asks = letter ? howWasTheCall : howWasIt;
    return help ? '${asks.de}\n${asks.en}' : asks.de;
  }

  static const channel = 'Nach einem Termin';
  static const channelLine = 'Wenn dein Tutor fragt, wie dein Termin war.';

  /// The reminder on the evening before, and its row on the page.
  static String evening({required bool help, bool letter = false}) {
    final Both says = letter
        ? (
            de: 'Morgen ist dein Anruf. Noch einmal üben?',
            en: 'Your phone call is tomorrow. Practise once more?',
          )
        : (
            de: 'Morgen hast du einen Termin. Noch einmal üben?',
            en: 'You have an appointment tomorrow. Practise once more?',
          );
    return help ? '${says.de}\n${says.en}' : says.de;
  }

  static const channelBefore = 'Vor einem Termin';
  static const channelBeforeLine =
      'Am Abend vorher, wenn du einen Termin oder einen Anruf hast.';
  static const Both reminder = (
    de: 'Erinnerung am Abend vorher um 18\u00a0Uhr',
    en: 'Reminder the evening before at 6 pm',
  );
  static const Both remindersOff = (
    de: '${MinutesWords.remindOff}. ${MinutesWords.remindOffHow}',
    en: 'Notifications are off. ${MinutesWords.remindOffHowEn}',
  );

  // ---- Days
  static const _days = [
    ('Montag', 'Monday'),
    ('Dienstag', 'Tuesday'),
    ('Mittwoch', 'Wednesday'),
    ('Donnerstag', 'Thursday'),
    ('Freitag', 'Friday'),
    ('Samstag', 'Saturday'),
    ('Sonntag', 'Sunday'),
  ];

  /// "Mo., 5.1." as a chip says a chosen day.
  static Both day(DateTime day) => (
    de: '${_days[day.weekday - 1].$1}, ${day.day}.${day.month}.',
    en: '${_days[day.weekday - 1].$2}, ${day.day}/${day.month}',
  );

  /// "9:30 Uhr".
  static Both clock(int hour, int minute) {
    final m = '$minute'.padLeft(2, '0');
    return (de: '$hour:$m Uhr', en: '$hour:$m');
  }

  /// "Morgen, 9:30 Uhr"; "Montag, 5.1.".
  static Both at(DateTime at, DateTime now, {required bool dayOnly}) {
    final local = at.toLocal(), here = now.toLocal();
    DateTime date(DateTime t) => DateTime.utc(t.year, t.month, t.day);
    final Both on = switch (date(local).difference(date(here)).inDays) {
      0 => dayToday,
      1 => dayTomorrow,
      _ => day(local),
    };
    if (dayOnly) return on;
    final time = clock(local.hour, local.minute);
    return (de: '${on.de}, ${time.de}', en: '${on.en}, ${time.en}');
  }
}
