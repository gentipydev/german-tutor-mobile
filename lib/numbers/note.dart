import 'package:flutter/foundation.dart';

import '../places/place.dart';

/// Our own numbers: something a learner did with a feature ("recap.opened"),
/// counted by us alone (`PlaceHost.note`). It never waits and never fails, and
/// takes no words of the learner's. Only in the debug log until they are kept.
void noteEvent(PlaceHost host, String event, Map<String, Object> more) {
  if (kDebugMode) debugPrint('noted $event ${more.isEmpty ? '' : more}');
}
