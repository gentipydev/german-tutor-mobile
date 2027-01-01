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

  static List<Appointment> _all(PlaceHost host) =>
      Appointment.listFrom(host.docs?.peek(AppointmentDesk.mineKey)?.json);

  static Appointment? _next(PlaceHost host) =>
      _all(host).where((a) => !a.overBy(host.now)).firstOrNull;

  static Both _when(Appointment a, PlaceHost host) =>
      AppointmentWords.at(a.at, host.now, dayOnly: a.dayOnly);

  /// While one is to come, its card says when. (From B1 on there is no Heute.)
  @override
  PlaceCard? menu(PlaceHost host) {
    if (host.level == null) return null;
    final line = switch (_next(host)) {
      final next? => AppointmentWords.toCome(
        _when(next, host),
        letter: next.letter,
      ),
      null => AppointmentWords.line,
    };
    return PlaceCard(
      title: AppointmentWords.title.de,
      titleEn: AppointmentWords.title.en,
      line: line.de,
      lineEn: line.en,
      drawing: HubDrawing.calendar,
    );
  }

  /// The one of tomorrow, to practise once more, or the card for today's; else
  /// the question how the last one was.
  @override
  TodayOffer? today(PlaceHost host) {
    final now = host.now;
    if (_next(host) case final next?) {
      switch (_daysTo(next.at, now)) {
        case <= 0:
          return TodayOffer(
            line: AppointmentWords.onTheDay(
              _when(next, host),
              letter: next.letter,
            ),
            turn: TodayTurn.first,
            item: AppointmentsPage.cardOf(next.id),
          );
        case 1:
          return TodayOffer(
            line: next.letter
                ? AppointmentWords.callTomorrow
                : AppointmentWords.tomorrow,
            turn: TodayTurn.first,
            item: next.id,
          );
      }
    }
    if (_all(host).where((a) => a.overBy(now) && !a.asked).lastOrNull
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
