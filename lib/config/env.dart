import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// App settings from `.env`, read once at startup with flutter_dotenv.
///
/// `.env` is bundled as an asset (see pubspec.yaml), so a plain
/// `flutter run` picks it up. Anyone who has the app can read it, so it
/// holds public values only, never server secrets. Copy `.env.example` to
/// start one.
abstract final class Env {
  /// Keys the app can't run without.
  static const required = [
    'BACKEND_URL',
    'SUPABASE_URL',
    'SUPABASE_PUBLISHABLE_KEY',
    'GOOGLE_WEB_CLIENT_ID',
    'GOOGLE_IOS_CLIENT_ID',
  ];

  /// Reads `.env`. Call once in `main`, before anything reads a value.
  /// Throws if a required key is missing or empty, so a bad `.env` stops
  /// the app at launch instead of failing later at sign-in.
  static Future<void> load() async {
    await dotenv.load();
    final missing = missingKeys(dotenv.env);
    if (missing.isNotEmpty) {
      throw StateError(
        '.env is missing ${missing.join(', ')}. See .env.example.',
      );
    }
  }

  /// The [required] keys that [env] lacks or leaves empty.
  static List<String> missingKeys(Map<String, String> env) => [
    for (final key in required)
      if (env[key]?.trim().isEmpty ?? true) key,
  ];

  /// The backend's WebSocket base URL. On a real phone use your Mac's LAN
  /// address, not localhost.
  static String get backendUrl => dotenv.get('BACKEND_URL');

  /// The same backend for plain HTTP calls (the learner's profile): the
  /// WebSocket URL with `ws` → `http` and `wss` → `https`.
  static Uri get backendHttpUrl => httpUrlFor(backendUrl);

  /// [url] (a backend WebSocket base URL) for HTTP.
  static Uri httpUrlFor(String url) {
    final uri = Uri.parse(url);
    return switch (uri.scheme) {
      'ws' => uri.replace(scheme: 'http'),
      'wss' => uri.replace(scheme: 'https'),
      _ => uri,
    };
  }

  /// Show the onboarding questions every time (after each sign-in, and when
  /// the app opens with a saved session), even to a learner who has
  /// answered them, e.g. to see them again while working on them.
  static bool get alwaysOnboard =>
      dotenv.getBool('ONBOARDING_ALWAYS', fallback: false);

  /// Offer the placement check after onboarding every time a learner who
  /// said A0–B1 finishes it, even if they have taken, declined or stopped
  /// it before (normally it's offered once). Only matters when onboarding
  /// shows (see [alwaysOnboard]).
  static bool get alwaysPlacement =>
      dotenv.getBool('PLACEMENT_ALWAYS', fallback: false);

  /// Start every launch signed out: no session is kept from one launch to
  /// the next, so the learner chooses a tutor and signs in again each time
  /// (a sign-in lasts until the app is closed). With [alwaysOnboard] and
  /// [alwaysPlacement], every start runs the whole first-time flow.
  static bool get alwaysSignIn =>
      dotenv.getBool('SIGN_IN_ALWAYS', fallback: false);

  /// Suggest another level on the tutor page at every start, to look at that
  /// card and try it out without the conversations that lead to it
  /// (`LEVEL_OFFER`): `up`, `down` or `back`, the next level that way, or one
  /// of your choice behind it (`up B1`). A yes sets the level, as the settings
  /// do. Empty: only what the backend suggests, and always so in a release.
  static String get levelOffer =>
      levelOfferOf(dotenv.get('LEVEL_OFFER', fallback: ''));

  @visibleForTesting
  static String levelOfferOf(String wish, {bool debug = kDebugMode}) =>
      debug ? wish : '';

  /// Fixtures in place of the backend's notebook, for working on the
  /// notebook screen without one (`NOTEBOOK_DEMO`): `true` or `b1` (a B1
  /// learner), `a1` (with the English help lines), `a0`, or `empty` (before
  /// the first conversation). Null (unset, `false`): the backend's.
  static String? get notebookDemo =>
      demoFor(dotenv.get('NOTEBOOK_DEMO', fallback: ''));

  /// [value] of `NOTEBOOK_DEMO` as a demo level, or null for none.
  static String? demoFor(String value) => switch (value.trim().toLowerCase()) {
    '' || 'false' || '0' || 'no' => null,
    'true' || '1' || 'yes' => 'B1',
    final level => level.toUpperCase(),
  };

  static String get supabaseUrl => dotenv.get('SUPABASE_URL');
  static String get supabasePublishableKey =>
      dotenv.get('SUPABASE_PUBLISHABLE_KEY');

  /// The Google "Web application" client: Supabase checks the ID token
  /// was issued to it, so both platforms ask for it as the server client.
  static String get googleWebClientId => dotenv.get('GOOGLE_WEB_CLIENT_ID');

  /// The Google "iOS" client. Android finds its client from the package
  /// name and signing key instead.
  static String get googleIosClientId => dotenv.get('GOOGLE_IOS_CLIENT_ID');

  /// While the tutor is audible, send silence instead of the mic so speaker
  /// echo isn't heard as the learner (`MicGate`: loud speech still barges in,
  /// and headphones need none of it). Set false to try [echoCancel] alone.
  static bool get echoGuard => dotenv.getBool('ECHO_GUARD', fallback: true);

  /// OS voice processing on the mic; cancels echo but on iOS also ducks
  /// playback, so off by default.
  static bool get echoCancel => dotenv.getBool('ECHO_CANCEL', fallback: false);

  /// Debug log of live lessons (`LiveTiming …` lines): when each piece of
  /// the tutor's transcript arrives and when each answer starts playing,
  /// against the audio stream.
  static bool get liveTimingLog =>
      dotenv.getBool('LIVE_TIMING_LOG', fallback: false);

  // Expression tour only (lib/main_expression_tour.dart).

  /// Freeze every step on its signature pose, as with the OS setting.
  static bool get reduceMotion =>
      dotenv.getBool('REDUCE_MOTION', fallback: false);

  /// Seconds per step; raise it (e.g. 10) to see a mood's whole loop.
  static int get tourSeconds => dotenv.getInt('TOUR_SECONDS', fallback: 3);

  /// Step to start on, by enum name (e.g. `proud`). Empty starts at the
  /// first step.
  static String get tourStart => dotenv.get('TOUR_START', fallback: '');
}
