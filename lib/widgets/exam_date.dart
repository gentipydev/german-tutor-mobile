import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// The day of the learner's exam, as onboarding and the settings ask for it
/// and say it. The backend keeps it as `target_date`.
abstract final class ExamDate {
  /// How far ahead one can be picked.
  static const _yearsAhead = 3;

  static const _months = [
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ];

  /// "15. Februar 2027".
  static String label(DateTime day) =>
      '${day.day}. ${_months[day.month - 1]} ${day.year}';

  /// Asks for the day in a calendar, in German, from today on; null if the
  /// learner closed it. It opens at [current] while that is still ahead.
  static Future<DateTime?> pick(BuildContext context, {DateTime? current}) {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = DateTime(today.year + _yearsAhead, today.month, today.day);
    final open =
        current != null && !current.isBefore(today) && !current.isAfter(last);
    return showDatePicker(
      context: context,
      initialDate: open ? current : null,
      firstDate: today,
      lastDate: last,
      helpText: 'Prüfungstermin',
      // The app has no other localised widgets of Flutter's, so only the
      // calendar gets their German.
      builder: (context, child) => Localizations.override(
        context: context,
        locale: const Locale('de'),
        delegates: GlobalMaterialLocalizations.delegates,
        child: child,
      ),
    );
  }
}
