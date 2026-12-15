import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_service.dart';
import '../config/env.dart';
import '../placement/placement_record.dart';
import '../settings/learner_settings.dart';
import '../settings/settings_store.dart';
import '../tutors/tutor.dart';
import 'learner_profile.dart';

/// A call to the backend's learner profile that didn't work: no sign-in, no
/// answer in time, or an error status.
class LearnerApiException implements Exception {
  const LearnerApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'LearnerApiException: $message';
}

/// The signed-in learner's profile on the backend (`/v1/me`): whether they
/// have answered the onboarding questions, saving the answers, and the
/// settings page's settings ([SettingsSource]).
///
/// Signs each call with the learner's Supabase access token, as the live
/// session does. The backend builds the tutor's prompt from this profile
/// when a session starts, so answers saved here set up the next session.
class LearnerApi implements SettingsSource {
  LearnerApi({
    http.Client? client,
    this._baseUrl,
    Future<String?> Function()? accessToken,
    this.timeout = const Duration(seconds: 5),
  }) : _client = client ?? http.Client(),
       _accessToken = accessToken ?? AuthService.instance.accessToken;

  final http.Client _client;

  /// The backend's HTTP base URL; null uses [Env.backendHttpUrl].
  final String? _baseUrl;
  final Future<String?> Function() _accessToken;

  /// How long each call may take.
  final Duration timeout;

  Uri get _me {
    final base = (_baseUrl ?? Env.backendHttpUrl.toString()).replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    return Uri.parse('$base/v1/me');
  }

  /// Whether the learner has answered the onboarding questions. The first
  /// call for a new learner also creates their profile.
  Future<bool> onboarded() async => (await status()).onboarded;

  /// What the backend keeps about the learner that the app needs before a
  /// conversation: whether they've answered the onboarding questions, their
  /// level (null if none or unknown), whether Nico has offered them the
  /// placement check yet (they took it, declined it or stopped it), and who
  /// they chose to teach them (a tutor's id; null before they chose). The
  /// first call for a new learner also creates their profile.
  Future<
    ({bool onboarded, CefrLevel? level, bool placementOffered, String? tutor})
  >
  status() async {
    final me = await _send('GET');
    final preferences = me['preferences'];
    return (
      onboarded: me['onboarded'] == true,
      level: CefrLevel.fromWire(me['level']),
      placementOffered: preferences is Map && preferences['placement'] is Map,
      tutor: preferences is Map && preferences['tutor'] is String
          ? preferences['tutor'] as String
          : null,
    );
  }

  /// Saves who teaches the learner: the backend's voice and persona for them
  /// from now on, on every device.
  Future<void> saveTutor(Tutor tutor) => _send(
    'PATCH',
    body: {
      'preferences': {'tutor': tutor.id},
    },
  );

  /// Saves the onboarding answers and marks onboarding done.
  Future<void> saveOnboarding(LearnerProfile profile) =>
      _send('PATCH', body: profile.toPatch());

  /// Saves how the placement check went (never the level: it doesn't
  /// change it).
  Future<void> savePlacement(PlacementRecord record) =>
      _send('PATCH', body: record.toPatch());

  /// The settings page's settings, and what each preference means on
  /// automatic for the learner now.
  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson(await _send('GET'));

  /// Saves one setting ([patch] is `Setting.patch`'s body); the learner as
  /// saved.
  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async =>
      LearnerSettings.fromJson(await _send('PATCH', body: patch));

  Future<Map<String, dynamic>> _send(String method, {Object? body}) async {
    final token = await _accessToken();
    if (token == null) throw const LearnerApiException('Not signed in.');
    final request = http.Request(method, _me)
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw LearnerApiException(
        '$method $_me took over ${timeout.inSeconds} s.',
      );
    }
    if (response.statusCode != 200) {
      throw LearnerApiException(
        '$method $_me: ${response.statusCode} ${response.body}',
        statusCode: response.statusCode,
      );
    }
    // UTF-8 whatever the headers say: names have umlauts.
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  void close() => _client.close();
}
