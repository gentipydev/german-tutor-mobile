import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

/// What the app knows about the learner's microphone permission.
enum MicPermission {
  /// Allowed: the mic can open.
  granted,

  /// Turned down (or restricted on iOS): only Settings can change it.
  denied,

  /// Never asked (iOS): asking shows the system dialog.
  undetermined,

  /// Not allowed, but whether asking would show a dialog is unknown
  /// (Android, which can't tell "never asked" from "don't ask again").
  unknown,
}

/// The learner's microphone permission: reading it without asking,
/// asking for it, and the app's Settings page for a learner who turned it
/// down.
///
/// The mic page ([MicScreen]) asks here, after Nico has said why, so the
/// system's one-time dialog never comes cold. The live session keeps its
/// own check ([LiveTutorSession.start]) as a fallback.
abstract class MicAccess {
  /// The app's: the platform channel `deutsch_mit_nico/mic` (AppDelegate,
  /// MainActivity) and the recorder's own permission request.
  static final MicAccess platform = PlatformMicAccess();

  /// The permission as it stands. Never shows a dialog.
  Future<MicPermission> status();

  /// Asks for the permission: the system dialog if it was never asked,
  /// else the answer at once. True if allowed.
  Future<bool> request();

  /// Opens the app's own page in the system Settings. False if it couldn't.
  Future<bool> openSettings();

  /// The learner turned the mic down in this app run ([request] said no).
  /// Android can't tell that from "never asked" otherwise.
  bool get deniedThisRun;
}

/// [MicAccess] on the device.
class PlatformMicAccess implements MicAccess {
  PlatformMicAccess({
    this._channel = const MethodChannel('deutsch_mit_nico/mic'),
    AudioRecorder Function()? recorder,
  }) : _recorder = recorder ?? AudioRecorder.new;

  final MethodChannel _channel;
  final AudioRecorder Function() _recorder;
  bool _denied = false;

  @override
  bool get deniedThisRun => _denied;

  @override
  Future<MicPermission> status() async {
    try {
      final status = await _channel.invokeMethod<String>('status');
      final known = switch (status) {
        'granted' => MicPermission.granted,
        'denied' => MicPermission.denied,
        'undetermined' => MicPermission.undetermined,
        _ => MicPermission.unknown,
      };
      if (known == MicPermission.granted) _denied = false;
      return known;
    } on MissingPluginException {
      return MicPermission.unknown;
    } on PlatformException catch (e) {
      debugPrint('MicAccess: reading the permission failed: $e');
      return MicPermission.unknown;
    }
  }

  @override
  Future<bool> request() async {
    final recorder = _recorder();
    try {
      final allowed = await recorder.hasPermission();
      _denied = !allowed;
      return allowed;
    } catch (e) {
      debugPrint('MicAccess: asking for the mic failed: $e');
      _denied = true;
      return false;
    } finally {
      try {
        await recorder.dispose();
      } catch (_) {}
    }
  }

  @override
  Future<bool> openSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('MicAccess: opening Settings failed: $e');
      return false;
    }
  }
}
