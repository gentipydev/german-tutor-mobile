/// One thing on the screen, in German, with its English for A0–A1.
typedef Both = ({String de, String en});

/// Every word of the page for writing that isn't the tutor's or the
/// learner's: the page, its card in the menu, Heute's line, the settings.
abstract final class ChatWords {
  // ---- The menu and Heute
  static const Both title = (de: 'Schreiben', en: 'Write');
  static Both line(String tutor) => (
    de: 'Nachrichten mit $tutor, wann es passt.',
    en: 'Messages with $tutor, whenever it suits.',
  );
  static const Both goesOn = (
    de: 'Schreiben geht weiter.',
    en: 'Writing goes on.',
  );

  // ---- The page
  static const close = 'Schließen';

  /// Under the tutor's name.
  static const Both writes = (de: 'schreibt …', en: 'is writing …');
  static const Both here = (de: 'Schreiben', en: 'Writing');
  static const Both older = (
    de: 'Ältere Nachrichten stehen im Notizbuch.',
    en: 'Older messages are in the notebook.',
  );
  static String field(String tutor) => 'Nachricht an $tutor';
  static const send = 'Senden';
  static const me = 'Ich';

  // ---- Corrections
  /// Under a message, for screen readers: "Besser: den Bus".
  static String better(String correct) => 'Besser: $correct';

  // ---- What didn't work
  static const Both failed = (de: 'Nicht gesendet.', en: 'Not sent.');
  static const Both waits = (
    de: 'Noch nicht gesendet. Sprechi versucht es weiter.',
    en: 'Not sent yet. Sprechi keeps trying.',
  );
  static const Both noAnswer = (
    de: 'Es kam keine Antwort.',
    en: 'No answer came.',
  );
  static const Both again = (de: 'Nochmal senden', en: 'Send again');
  static const Both change = (de: 'Ändern', en: 'Change');
  static const Both notLoaded = (
    de: 'Die Nachrichten lassen sich gerade nicht laden.',
    en: "The messages can't be loaded right now.",
  );
  static const Both retry = (de: 'Nochmal versuchen', en: 'Try again');

  // ---- How many
  static Both left(int n) => n == 1
      ? (de: 'Noch eine Nachricht heute', en: 'One more message today')
      : (de: 'Noch $n Nachrichten heute', en: '$n more messages today');
  static const Both dayOver = (
    de: 'Für heute ist alles geschrieben. Morgen geht es weiter.',
    en: "That's all for today. Tomorrow it goes on.",
  );
  static const Both tooLong = (
    de: 'Das ist zu lang für eine Nachricht.',
    en: 'That is too long for one message.',
  );

  // ---- "Antwort melden"
  static const report = 'Antwort melden';
  static const Both why = (
    de: 'Was stimmt mit dieser Antwort nicht?',
    en: 'What is wrong with this answer?',
  );
  static const Both wrong = (de: 'Sie ist falsch', en: "It's wrong");
  static const Both offensive = (
    de: 'Sie ist unangemessen',
    en: "It's inappropriate",
  );
  static const Both other = (de: 'Etwas anderes', en: 'Something else');
  static const Both reported = (
    de: 'Danke, die Antwort ist gemeldet.',
    en: 'Thank you, the answer is reported.',
  );
  static const Both notReported = (
    de: 'Das Melden hat gerade nicht geklappt.',
    en: "Reporting didn't work just now.",
  );

  // ---- The question before the first message, and before the first exam
  // letter (lib/letters/): one yes for all that is written. The learner agrees
  // to exactly this: when it changes, `WritingConsent.current` goes up.
  static Both isAnAi(String tutor) =>
      (de: '$tutor antwortet mit KI', en: '$tutor answers with AI');
  static List<Both> goes(String tutor) => [
    (
      de:
          'Beim Schreiben gehen die Nachrichten und Briefe, das Lernprofil und '
          '${tutor}s Notizen an OpenAI (USA).',
      en:
          'When you write, your messages and letters, your learning profile '
          "and $tutor's notes go to OpenAI (USA).",
    ),
    (
      de: 'Sprechi speichert den Text, wie nach einem Gespräch.',
      en: 'Sprechi keeps the text, as after a conversation.',
    ),
    (
      de: 'In den Einstellungen änderbar.',
      en: 'You can change this in the settings.',
    ),
    (
      de: '„Einverstanden“ heißt auch: 16 oder älter.',
      en: '“I agree” also means: 16 or older.',
    ),
  ];
  static const Both agree = (de: 'Einverstanden', en: 'I agree');
  static const Both later = (de: 'Nicht jetzt', en: 'Not now');

  // ---- The settings (which say du)
  static const Both setting = (
    de: 'Geschriebenes an OpenAI',
    en: 'What you write to OpenAI',
  );
  static const Both allowed = (de: 'Erlaubt', en: 'Allowed');
  static Both allowedMeans(String tutor) => (
    de:
        'Ab 16 Jahren. Beim Schreiben gehen deine Nachrichten und Briefe, dein '
        'Lernprofil und ${tutor}s Notizen an OpenAI (USA).',
    en: 'From age 16. ${goes(tutor).first.en}',
  );
  static const Both denied = (de: 'Nicht erlaubt', en: 'Not allowed');
  static const Both deniedMeans = (
    de:
        'Dann kannst du nicht mit deinem Tutor schreiben und keinen Brief '
        'bewerten lassen.',
    en: "Then you can't write with your tutor or have a letter marked.",
  );
  static const Both unasked = (de: 'Noch nicht gefragt', en: 'Not asked yet');
}
