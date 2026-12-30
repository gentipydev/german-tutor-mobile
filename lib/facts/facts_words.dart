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

  static String none(String tutor) =>
      'Wenn du im Gespräch von dir erzählst, merkt sich $tutor bis zu drei '
      'Dinge und fragt beim nächsten Mal nach einem davon. Sie stehen dann '
      'hier.';
  static String noneEn(String tutor) =>
      'When you talk about yourself, $tutor remembers up to three things and '
      'asks about one of them next time. You find them here then.';
  // (Of this list alone: a conversation's own text is kept for a while, and the
  // notes of its review stay.)
  static const never =
      'In diese Liste kommt nichts über Gesundheit, Religion, Politik, '
      'Aufenthalt, Geldsorgen oder Privates von anderen.';
  static const neverEn =
      'Nothing about health, religion, politics, residence, money worries or '
      "other people's private matters goes on this list.";

  /// (Of him alone: the notebook is the learner's, and keeps everything.)
  static String gone(String tutor) =>
      'Was du löschst, weiß $tutor nicht mehr. Eure Gespräche stehen weiter im '
      'Notizbuch.';
  static String goneEn(String tutor) =>
      "$tutor no longer knows what you delete. Your conversations stay in the "
      'notebook.';

  static const forgets =
      'Termine und Pläne vergisst die App zwei Wochen danach von selbst, '
      'alles andere nach einem halben Jahr.';
  static const forgetsEn =
      'The app forgets appointments and plans by itself after two weeks, '
      'anything else after half a year.';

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
