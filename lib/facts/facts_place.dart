import 'package:flutter/widgets.dart';

import '../course/minutes_reminder.dart';
import '../places/place.dart';
import 'facts_section.dart';

/// What the tutor remembers of the learner's life. It has no card and no page
/// of its own: the settings show it ([settings]).
class FactsPlace extends Place {
  const FactsPlace({this.alerts});

  /// The notification after an appointment (tests: a stand-in); null: the
  /// phone's.
  final AppointmentAlerts Function()? alerts;

  @override
  String get id => 'facts';

  @override
  Widget? settings(PlaceHost host, SettingsRows rows) =>
      FactsSection(host: host, rows: rows, alerts: alerts);

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      const SizedBox.shrink();
}
