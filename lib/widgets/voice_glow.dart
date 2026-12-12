import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../screens/audio_lip_sync.dart';
import 'tutor_lip_sync.dart';

/// Nico's light following his voice on a page that plays his recorded lines
/// (2026-12-12), as it does on the tutor page with his live voice: [into]
/// (`TutorPresence.voiceGlow`, for `AmbientGlow.level`) eased toward how
/// loud he is ([TutorLipSync.level]), quick to swell and slow to fade, with
/// the tutor page's own easing (`AudioLipSyncPlayer.smooth`, 120 / 450 ms).
///
/// The level is shared, so it carries on unchanged as one page hands him to
/// the next; each page makes its own follower ([vsync]: the page) and
/// disposes it. It ticks only while there's a level to follow or to let
/// fade, so a quiet page draws no frames for it.
class VoiceGlowFollower {
  VoiceGlowFollower({
    required TickerProvider vsync,
    required this.lipSync,
    required this.into,
  }) {
    _ticker = vsync.createTicker(_tick);
    lipSync.addListener(_wake);
    // What the page before left fading, fades on here.
    _wake();
  }

  final TutorLipSync lipSync;
  final ValueNotifier<double> into;
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Below this the light is at rest.
  static const rest = 0.002;

  void _wake() {
    if (_ticker.isActive) return;
    if (lipSync.level <= 0 && into.value <= rest) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = elapsed - _last;
    _last = elapsed;
    final target = lipSync.level;
    var next = AudioLipSyncPlayer.smooth(
      into.value,
      target,
      dt,
      AudioLipSyncPlayer.glowAttack,
      AudioLipSyncPlayer.glowRelease,
    );
    if (target <= 0 && next <= rest) next = 0;
    into.value = next;
    if (next == 0 && target <= 0) _ticker.stop();
  }

  void dispose() {
    lipSync.removeListener(_wake);
    _ticker.dispose();
  }
}
