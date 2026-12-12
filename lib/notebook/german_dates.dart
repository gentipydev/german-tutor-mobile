/// Days as the notebook says them, in German and, for the English help line,
/// in English (NOTEBOOK_HANDOFF.md §1.9). In the phone's local time; days
/// are counted on the calendar, so a daylight-saving change never turns
/// "gestern" into "heute". Hand-rolled: no `intl`.
library;

const _monthsDe = [
  'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', //
  'September', 'Oktober', 'November', 'Dezember',
];

const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', //
  'September', 'October', 'November', 'December',
];

/// Calendar days from [when] to [now], both local: 0 today, 1 yesterday.
/// Never negative (a clock a little ahead reads as today).
int daysAgo(DateTime when, DateTime now) {
  final a = when.toLocal(), b = now.toLocal();
  final days = DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  return days < 0 ? 0 : days;
}

/// "heute", "gestern", "vorgestern", "vor 4 Tagen" (up to 6), then
/// "am 8. Dezember", or "am 8. Dezember 2025" in another year.
String germanDay(DateTime when, {DateTime? now}) {
  now ??= DateTime.now();
  final local = when.toLocal();
  return switch (daysAgo(when, now)) {
    0 => 'heute',
    1 => 'gestern',
    2 => 'vorgestern',
    final n when n <= 6 => 'vor $n Tagen',
    _ =>
      'am ${local.day}. ${_monthsDe[local.month - 1]}'
          '${local.year == now.toLocal().year ? '' : ' ${local.year}'}',
  };
}

/// The same in English: "today", "yesterday", "2 days ago" (up to 6), then
/// "on 8 December", or "on 8 December 2025" in another year.
String englishDay(DateTime when, {DateTime? now}) {
  now ??= DateTime.now();
  final local = when.toLocal();
  return switch (daysAgo(when, now)) {
    0 => 'today',
    1 => 'yesterday',
    final n when n <= 6 => '$n days ago',
    _ =>
      'on ${local.day} ${_monthsEn[local.month - 1]}'
          '${local.year == now.toLocal().year ? '' : ' ${local.year}'}',
  };
}

/// A day at the start of a line: "Gestern", "Am 8. Dezember".
String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
