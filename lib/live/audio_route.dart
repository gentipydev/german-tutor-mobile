import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the phone plays its sound.
abstract final class AudioRoute {
  static const _channel = MethodChannel('deutsch_mit_nico/mic');

  /// The sound goes to the learner's ears and not into the room: wired, USB
  /// or Bluetooth headphones. The phone can't tell a Bluetooth speaker from
  /// headphones, so that one counts too (`MicGate` notices). False when the
  /// phone doesn't say.
  static Future<bool> headphones() async {
    try {
      return await _channel.invokeMethod<bool>('headphones') ?? false;
    } on MissingPluginException {
      return false; // tests, other platforms
    } on PlatformException catch (e) {
      debugPrint('AudioRoute: $e');
      return false;
    }
  }
}
