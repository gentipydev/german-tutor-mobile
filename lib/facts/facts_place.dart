import 'package:flutter/widgets.dart';

import '../places/place.dart';
import 'facts_section.dart';

/// What the tutor remembers of the learner's life. It has no card and no page
/// of its own: the settings show it ([settings]).
class FactsPlace extends Place {
  const FactsPlace();

  @override
  String get id => 'facts';

  @override
  Widget? settings(PlaceHost host, SettingsRows rows) =>
      FactsSection(host: host, rows: rows);

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      const SizedBox.shrink();
}
