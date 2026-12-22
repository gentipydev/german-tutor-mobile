import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

/// The phone's timezone by its IANA name ("Europe/Berlin"), as the backend
/// keeps it with the profile; null when the phone can't say.
Future<String?> phoneZone() async {
  try {
    final name = (await FlutterTimezone.getLocalTimezone()).identifier;
    return name.isEmpty ? null : name;
  } catch (e) {
    debugPrint('phoneZone: not known: $e');
    return null;
  }
}
