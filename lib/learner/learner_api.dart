import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../auth/auth_service.dart';
import '../config/env.dart';
import '../placement/placement_record.dart';
import '../settings/learner_settings.dart';
import '../settings/settings_store.dart';
import '../tutors/tutor.dart';
import 'learner_copy.dart';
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
///
/// With a [copy], the device keeps the profile too, so nothing waits on the
/// backend: a save is kept on the device first, and when the backend can't
/// be reached (no answer, or a 5xx) it waits there and goes with the next
/// call that reaches it ([sync] before a conversation); a read gives the
/// device's copy. Only a refusal (a 4xx) is an error then, as without one:
/// the changes waiting are dropped. Without a copy, every call is the
/// backend's alone.
class LearnerApi implements SettingsSource, KeptSettings {
  LearnerApi({
    http.Client? client,
    this._baseUrl,
    Future<String?> Function()? accessToken,
    this.timeout = const Duration(seconds: 5),
    this.copy,
    String? Function()? userId,
  }) : _client = client ?? http.Client(),
       _accessToken = accessToken ?? AuthService.instance.accessToken,
       _userId = userId ?? (() => AuthService.instance.session?.user.id);

  final http.Client _client;

  /// The backend's HTTP base URL; null uses [Env.backendHttpUrl].
  final String? _baseUrl;
  final Future<String?> Function() _accessToken;

  /// The device's copy of the profile; null: the backend's alone.
  final LearnerCopy? copy;

  /// The signed-in learner's id, which [copy] keeps them by.
  final String? Function() _userId;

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
    final me = await _read();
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
  Future<void> saveTutor(Tutor tutor) => _change({
    'preferences': {'tutor': tutor.id},
  });

  /// Saves the onboarding answers and marks onboarding done.
  Future<void> saveOnboarding(LearnerProfile profile) =>
      _change(profile.toPatch());

  /// Saves how the placement check went (never the level: it doesn't
  /// change it).
  Future<void> savePlacement(PlacementRecord record) =>
      _change(record.toPatch());

  /// The settings page's settings, and what each preference means on
  /// automatic for the learner now.
  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson(await _read());

  /// The settings as the device's [copy] has them, at once; null without a
  /// copy, or before it has been read.
  @override
  LearnerSettings? get keptSettings {
    final user = copy == null ? null : _userId();
    final me = user == null ? null : copy!.peek(user);
    return me == null ? null : LearnerSettings.fromJson(me);
  }

  /// Saves one setting ([patch] is `Setting.patch`'s body); the learner as
  /// saved.
  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async =>
      LearnerSettings.fromJson(await _change(patch));

  /// Sends the changes the device kept while the backend couldn't be
  /// reached, before a conversation: the backend builds the tutor's prompt
  /// from them. Never throws.
  Future<void> sync() async {
    final user = copy == null ? null : _userId();
    if (user == null) return;
    try {
      await _flush(copy!, user);
    } catch (e) {
      debugPrint('LearnerApi: sending the kept changes failed: $e');
    }
  }

  /// The learner: the backend's, after the changes the device kept; the
  /// device's copy if the backend can't be reached.
  Future<Map<String, dynamic>> _read() async {
    final copy = this.copy;
    final user = copy == null ? null : _userId();
    if (copy == null || user == null) return _send('GET');
    try {
      await _flush(copy, user);
      return await copy.answered(user, await _send('GET'));
    } catch (e) {
      if (_refused(e)) rethrow;
      final kept = await copy.read(user);
      if (kept == null) rethrow;
      debugPrint('LearnerApi: no backend ($e), the device\'s copy');
      return kept;
    }
  }

  /// Saves [patch]: on the device first, then on the backend if it can be
  /// reached; the learner as saved.
  Future<Map<String, dynamic>> _change(Map<String, Object?> patch) async {
    final copy = this.copy;
    final user = copy == null ? null : _userId();
    if (copy == null || user == null) return _send('PATCH', body: patch);
    final kept = await copy.change(user, patch);
    try {
      return await _flush(copy, user) ?? kept;
    } catch (e) {
      if (_refused(e)) {
        await copy.drop(user);
        rethrow;
      }
      debugPrint('LearnerApi: no backend ($e), kept on the device');
      return await copy.read(user) ?? kept;
    }
  }

  /// Sends the changes waiting on the device as one `PATCH`; the learner as
  /// the backend answers, or null if nothing was waiting.
  Future<Map<String, dynamic>?> _flush(LearnerCopy copy, String user) async {
    final pending = await copy.pending(user);
    if (pending == null) return null;
    final answer = await _send('PATCH', body: pending.patch);
    return copy.answered(user, answer, sent: pending.version);
  }

  /// The backend said no (4xx): sending it again wouldn't help.
  static bool _refused(Object e) =>
      e is LearnerApiException &&
      switch (e.statusCode) {
        final code? => code >= 400 && code < 500,
        null => false,
      };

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
