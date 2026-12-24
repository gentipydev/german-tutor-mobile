/// The words of "Was Nico weiß" (the settings).
abstract final class FactsWords {
  static String title(String tutor) => 'Was $tutor weiß';
  static String titleEn(String tutor) => 'What $tutor knows';

  static String count(int n) => switch (n) {
    0 => 'Noch nichts',
    1 => 'Eine Sache',
    _ => '$n Dinge',
  };
  static String countEn(int n) => switch (n) {
    0 => 'Nothing yet',
    1 => 'One thing',
    _ => '$n things',
  };

  static const ask = 'Ansehen und löschen';
  static const askEn = 'See it and delete it';

  static const none =
      'Hier steht, was du von dir erzählst und was im '
      'nächsten Gespräch hilft.';
  static const noneEn =
      'What you tell about yourself and what helps in the next conversation '
      'is listed here.';
  static const never =
      'Nie gespeichert: Gesundheit, Religion, Politik, '
      'Aufenthalt, Geldsorgen und Privates von anderen.';
  static const neverEn =
      'Never stored: health, religion, politics, residence, money worries and '
      "other people's private matters.";

  static const appointments =
      'Einen Termin vergisst die App zwei Wochen danach von selbst.';
  static const appointmentsEn =
      'The app forgets an appointment by itself two weeks after it.';

  static const loading = 'Einen Moment …';
  static const loadingEn = 'One moment …';
  static const failed = 'Das lässt sich gerade nicht laden.';
  static const failedEn = "This can't be loaded right now.";
  static const notDeleted = 'Das ließ sich gerade nicht löschen.';
  static const notDeletedEn = "That couldn't be deleted just now.";
  static const again = 'Nochmal versuchen';

  static String delete(String fact) => 'Löschen: $fact';

  /// "Termin bei der Bank · 5.1."
  static String withDay(String fact, DateTime? at) {
    if (at == null) return fact;
    final day = at.toLocal();
    return '$fact · ${day.day}.${day.month}.';
  }
}
