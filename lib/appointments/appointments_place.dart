import 'dart:async';

import 'package:flutter/widgets.dart';

import '../course/minutes_reminder.dart';
import '../places/place.dart';
import '../places/play_guide.dart';
import '../widgets/hub/hub_drawings.dart';
import 'appointment.dart';
import 'appointment_desk.dart';
import 'appointments_page.dart';
import 'appointments_words.dart';
import 'rehearsal_guide.dart';

/// The learner's own appointment in the app: its card in the menu, its line
/// in Heute the day before and on the day, and its page.
class AppointmentsPlace extends Place {
  const AppointmentsPlace({this.alerts});

  /// The notifications about them (tests: a stand-in); null: the phone's.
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

  /// The one of today or tomorrow, else the question how the last one was.
  @override
  TodayOffer? today(PlaceHost host) {
    final now = host.now;
    final all = Appointment.listFrom(
      host.docs?.peek(AppointmentDesk.mineKey)?.json,
    );
    if (all.where((a) => !a.overBy(now)).firstOrNull case final next?) {
      final days = _daysTo(next.at, now);
      if (days <= 1) {
        return TodayOffer(
          line: switch ((next.letter, days)) {
            (false, 1) => AppointmentWords.tomorrow,
            (false, _) => AppointmentWords.today,
            (true, 1) => AppointmentWords.callTomorrow,
            (true, _) => AppointmentWords.callToday,
          },
          turn: TodayTurn.first,
          item: next.id,
        );
      }
    }
    if (all.where((a) => a.overBy(now) && !a.asked).lastOrNull
        case final last?) {
      return TodayOffer(
        line: last.letter
            ? AppointmentWords.howWasTheCall
            : AppointmentWords.howWasIt,
        turn: TodayTurn.turn,
        item: last.id,
      );
    }
    return null;
  }

  static int _daysTo(DateTime at, DateTime now) {
    DateTime day(DateTime t) =>
        DateTime.utc(t.toLocal().year, t.toLocal().month, t.toLocal().day);
    return day(at).difference(day(now)).inDays;
  }

  AppointmentAlerts _alerts() => alerts?.call() ?? PhoneAppointmentAlerts();

  @override
  void appIsBack(PlaceHost host) =>
      unawaited(AppointmentDesk.appIsBack(host, _alerts()));

  @override
  PlayGuide guide(PlaceHost host) => RehearsalGuide(host, _alerts);

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      AppointmentsPage(host: host, item: item, close: close, alerts: _alerts());
}
