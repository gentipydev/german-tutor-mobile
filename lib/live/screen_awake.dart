import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps the phone's screen on during a call. Nobody touches it while they
/// talk, so the phone would turn it off after its own time, and the call would
/// be gone: Android cuts the app off the network five seconds later (seen on
/// Android 16), iOS suspends it.
///
/// The screen stays on while anyone holds it, so a call that is still closing
/// never turns it off under the next one. The platform side is the channel
/// `deutsch_mit_nico/screen` (AppDelegate, MainActivity): it needs no
/// permission, and it counts only while the app is in front.
abstract final class ScreenAwake {
  static const _channel = MethodChannel('deutsch_mit_nico/screen');
  static final _holders = <Object>{};

  /// Keeps the screen on until [holder] lets go of it ([release]).
  static void hold(Object holder) {
    if (_holders.add(holder) && _holders.length == 1) unawaited(_keepOn(true));
  }

  /// [holder] doesn't need the screen any more; nothing if it never did.
  static void release(Object holder) {
    if (_holders.remove(holder) && _holders.isEmpty) unawaited(_keepOn(false));
  }

  static Future<void> _keepOn(bool on) async {
    try {
      await _channel.invokeMethod<void>('keepOn', on);
    } on MissingPluginException {
      // Tests, other platforms: the screen does what it always did.
    } catch (e) {
      debugPrint('ScreenAwake: keepOn($on) failed: $e');
    }
  }
}
