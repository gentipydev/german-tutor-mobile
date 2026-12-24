import 'package:flutter/widgets.dart';

import '../course/minutes_reminder.dart';
import '../places/place.dart';
import '../widgets/hub/hub_drawings.dart';
import 'appointment.dart';
import 'appointment_desk.dart';
import 'appointments_page.dart';
import 'appointments_words.dart';

/// The learner's own appointment in the app: its card in the menu, its line
/// in Heute the day before and on the day, and its page.
class AppointmentsPlace extends Place {
  const AppointmentsPlace({this.alerts});

  /// The notification that asks how it was (tests: a stand-in); null: the
  /// phone's.
  final AppointmentAlerts Function()? alerts;

  @override
  String get id => 'appointments';

  @override
  PlaceCard? menu(PlaceHost host) => host.level == null
      ? null
      : PlaceCard(
          title: AppointmentWords.title.de,
          titleEn: AppointmentWords.title.en,
          line: AppointmentWords.line.de,
          lineEn: AppointmentWords.line.en,
          drawing: HubDrawing.calendar,
        );

  @override
  TodayOffer? today(PlaceHost host) {
    final kept = host.docs?.peek(AppointmentDesk.mineKey)?.json;
    final now = host.now;
    for (final a in Appointment.listFrom(kept)) {
      if (a.overBy(now)) {
        if (a.asked) continue;
        return TodayOffer(
          line: a.letter
              ? AppointmentWords.howWasTheCall
              : AppointmentWords.howWasIt,
          turn: TodayTurn.turn,
          item: a.id,
        );
      }
      final at = a.at.toLocal(), here = now.toLocal();
      final days = DateTime.utc(
        at.year,
        at.month,
        at.day,
      ).difference(DateTime.utc(here.year, here.month, here.day)).inDays;
      if (days > 1) return null;
      return TodayOffer(
        line: switch ((a.letter, days)) {
          (false, 1) => AppointmentWords.tomorrow,
          (false, _) => AppointmentWords.today,
          (true, 1) => AppointmentWords.callTomorrow,
          (true, _) => AppointmentWords.callToday,
        },
        turn: TodayTurn.first,
        item: a.id,
      );
    }
    return null;
  }

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      AppointmentsPage(
        host: host,
        item: item,
        close: close,
        alerts: alerts?.call() ?? PhoneAppointmentAlerts(),
      );
}
