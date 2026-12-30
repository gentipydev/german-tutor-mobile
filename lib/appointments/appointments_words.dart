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
  static const Both today = (
    de: 'Heute ist der Termin. Noch einmal üben?',
    en: 'The appointment is today. Practise once more?',
  );
  static const Both tomorrow = (
    de: 'Morgen ist der Termin. Noch einmal üben?',
    en: 'The appointment is tomorrow. Practise once more?',
  );

  static const Both callToday = (
    de: 'Heute rufst du beim Amt an. Vorher einmal üben?',
    en: 'You phone the office today. Practise first?',
  );
  static const Both callTomorrow = (
    de: 'Morgen rufst du beim Amt an. Vorher einmal üben?',
    en: 'You phone the office tomorrow. Practise first?',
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
        'Üben sprecht, steht danach im Notizbuch.',
    en:
        '$tutor remembers the day and the place, not the reason. What you say '
        'while practising is in the notebook afterwards.',
  );
  static Both noLetter(String tutor) => (
    de:
        '$tutor merkt sich nur den Tag, nicht, was im Brief steht. Was ihr '
        'beim Üben sprecht, steht danach im Notizbuch.',
    en:
        '$tutor remembers only the day, not what the letter says. What you say '
        'while practising is in the notebook afterwards.',
  );
  static const practise = 'Jetzt üben';
  static const Both goodToKnow = (de: 'Gut zu wissen', en: 'Good to know');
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

  /// "Geprüft am 24.12.2026 · § 17 BMG".
  static Both checked(DateTime day, String source) => (
    de: 'Geprüft am ${day.day}.${day.month}.${day.year} · $source',
    en: 'Checked on ${day.day}/${day.month}/${day.year}',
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
