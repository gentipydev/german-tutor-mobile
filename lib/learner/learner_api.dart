import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../auth/auth_service.dart';
import '../course/allowance.dart';
import '../course/minutes_marks.dart';
import '../course/tutor_calls.dart';
import '../course/course_switches.dart';
import '../data/api_client.dart';
import '../data/learner_repository.dart';
import '../level/level_offer.dart';
import '../placement/placement_record.dart';
import '../settings/learner_settings.dart';
import '../settings/settings_store.dart';
import '../tutors/tutor.dart';
import 'learner_profile.dart';
import 'phone_zone.dart';
import 'voice_consent.dart';

export '../data/api_client.dart' show ApiException, ApiFailure;

/// The signed-in learner's profile on the backend (`/v1/me`): whether they
/// have answered the onboarding questions, saving the answers, and the
/// settings page's settings ([SettingsSource]).
///
/// The backend builds the tutor's prompt from this profile when a session
/// starts, so answers saved here set up the next session.
///
/// With [data] (the app's), the phone keeps the profile
/// ([LearnerRepository]), so nothing waits on the backend: a save is kept on
/// the phone first and goes through the outbox (with its key; when the
/// backend can't be reached it waits there and goes later, [sync] before a
/// conversation); a read gives the phone's copy when the backend can't be
/// reached; and a learner who has done onboarding is known at once at
/// launch. Only a refusal (a 4xx) is an error then: that change is dropped.
/// Without [data], every call is the backend's alone. Failures are
/// [ApiException]s.
class LearnerApi implements SettingsSource, KeptSettings {
  LearnerApi({
    http.Client? client,
    String? baseUrl,
    Future<String?> Function()? accessToken,
    this.timeout = const Duration(seconds: 5),
    ApiClient? api,
    this.data,
    String? Function()? userId,
    this.zone = phoneZone,
  }) : api =
           api ??
           ApiClient(
             client: client,
             baseUrl: baseUrl,
             accessToken: accessToken,
             readTimeout: timeout,
             writeTimeout: timeout,
           ),
       _owned = api == null,
       _userId = userId ?? (() => AuthService.instance.session?.user.id);

  /// The client every call goes through.
  final ApiClient api;
  final bool _owned;

  /// The profile on the phone; null: the backend's alone.
  final LearnerRepository? data;

  /// The signed-in learner's id, whose profile this is.
  final String? Function() _userId;

  /// The phone's timezone ("Europe/Berlin"), null when it can't say.
  final Future<String?> Function() zone;

  /// How long each call may take.
  final Duration timeout;

  String? get _user => data == null ? null : _userId();

  /// Whether the learner has answered the onboarding questions. The first
  /// call for a new learner also creates their profile.
  Future<bool> onboarded() async => (await status()).onboarded;

  /// What the backend keeps about the learner that the app needs before a
  /// conversation: whether they've answered the onboarding questions, their
  /// level (null if none or unknown), whether Nico has offered them the
  /// placement check yet (they took it, declined it or stopped it), and who
  /// they chose to teach them (a tutor's id; null before they chose). The
  /// first call for a new learner also creates their profile.
  ///
  /// With the profile on the phone: a learner it knows has done onboarding
  /// is answered at once (the backend is asked behind it); otherwise the
  /// backend is asked, as without it.
  Future<
    ({bool onboarded, CefrLevel? level, bool placementOffered, String? tutor})
  >
  status() async {
    final user = _user;
    if (user != null) {
      final kept = await _kept(user);
      if (kept != null && kept['onboarded'] == true) {
        unawaited(
          data!
              .refresh(user)
              .then(
                (me) => _tellZone(user, me),
                onError: (Object e) {
                  debugPrint('LearnerApi: refreshing the profile failed: $e');
                },
              ),
        );
        return _status(kept);
      }
    }
    final me = await _read();
    if (user != null) unawaited(_tellZone(user, me));
    return _status(me);
  }

  /// Tells the backend the phone's timezone when the profile ([me]) has
  /// another or none (2026-12-22): the learner's week, and their minutes,
  /// begin on their own Monday. What is left is asked again then. Behind the
  /// launch; never throws.
  Future<void> _tellZone(String user, Map<String, dynamic>? me) async {
    // (A backend that doesn't say one isn't told one.)
    if (me == null || !me.containsKey('timezone')) return;
    try {
      final here = await zone();
      if (here == null || here == me['timezone'] || _userId() != user) return;
      await data!.change(user, {'timezone': here});
      if (_userId() == user) await data!.refreshAllowance(user);
    } catch (e) {
      debugPrint('LearnerApi: the timezone wasn\'t saved: $e');
    }
  }

  static ({
    bool onboarded,
    CefrLevel? level,
    bool placementOffered,
    String? tutor,
  })
  _status(Map<String, dynamic> me) {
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

  Future<Map<String, dynamic>?> _kept(String user) async {
    try {
      return await data!.kept(user);
    } catch (e) {
      debugPrint('LearnerApi: the phone\'s profile can\'t be read: $e');
      return null;
    }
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

  /// What the learner said to their voice going to OpenAI: as the phone has
  /// it, else as they or the backend said it in this run; null: not asked
  /// yet.
  VoiceConsent? get voiceConsent =>
      VoiceConsent.of(keptMe) ?? _voiceSaid[_user ?? ''];

  /// By learner: for when the phone has no copy, or a change was refused.
  final _voiceSaid = <String, VoiceConsent>{};

  void _hear(Map<String, Object?> me) {
    if (VoiceConsent.of(me) case final said?) _voiceSaid[_user ?? ''] = said;
  }

  /// Saves the learner's yes to their voice going to OpenAI (the settings
  /// take it back, [saveSetting]).
  Future<void> allowVoice() => _change({
    'preferences': {'voice_consent': VoiceConsent.said(given: true)},
  });

  /// The Stufen-Check's next level, taken by the learner: their level from
  /// now, saved as the course's (`level_source`), not as set by hand.
  Future<void> saveCourseLevel(CefrLevel level) =>
      _change({'level': level.wire, 'level_source': 'course'});

  /// Another level the backend suggests, as long as it stands; null: none.
  LevelOffer? get levelOffer {
    final user = _user;
    return user == null ? null : data!.levelOffer(user);
  }

  /// Asks the backend for it again (after a conversation's review); never
  /// throws.
  Future<void> refreshLevelOffer() async {
    final user = _user;
    if (user != null) await data!.refreshLevelOffer(user);
  }

  /// What the learner said to [offer]: kept on the phone and sent as every
  /// change is. Never throws: refused, all stays as it was.
  Future<void> answerLevel(LevelOffer offer, {required bool taken}) async {
    final said = offer.answer(taken: taken);
    if (said == null) return;
    try {
      await _change(said);
    } catch (e) {
      debugPrint('LearnerApi: the answer to a suggested level: $e');
    }
  }

  /// The settings page's settings, and what each preference means on
  /// automatic for the learner now.
  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson(await _read());

  /// The settings as the phone has them, at once; null without the phone's
  /// copy, or before it has been read.
  @override
  LearnerSettings? get keptSettings {
    final user = _user;
    final me = user == null ? null : data!.peek(user);
    return me == null ? null : LearnerSettings.fromJson(me);
  }

  /// Saves one setting ([patch] is `Setting.patch`'s body); the learner as
  /// saved.
  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async =>
      LearnerSettings.fromJson(await _change(patch));

  /// Who gets what of the course, as the backend last said (the phone's
  /// copy of the start-up call); nobody anything while that isn't known.
  CourseSwitches get courseSwitches {
    final user = _user;
    return user == null ? CourseSwitches.none : data!.switches(user);
  }

  /// The newer features that are on for the learner, as the backend last said
  /// (the phone's copy); none while that isn't known.
  Set<String> get features {
    final user = _user;
    return user == null ? const {} : data!.features(user);
  }

  /// The learner's live minutes as the phone has them; null while the
  /// backend hasn't said.
  LiveAllowance? get allowance {
    final user = _user;
    return user == null ? null : data!.allowance(user);
  }

  /// What the phone remembers of the learner's live minutes (the gift
  /// said, the day they lit up, the reminder); null while no one is signed
  /// in. Without the phone's store, this run's alone.
  MinutesMarks? get minutesMarks {
    final user = _user;
    if (user == null) return null;
    return data?.minutesMarks(user) ??
        (_memoryMarks[user] ??= MemoryMinutesMarks());
  }

  final _memoryMarks = <String, MinutesMarks>{};

  /// Where the phone keeps the call agreed with the tutor; null while no one
  /// is signed in.
  CallMarks? get callMarks {
    final user = _user;
    if (user == null) return null;
    return data?.callMarks(user) ?? (_memoryCalls[user] ??= MemoryCallMarks());
  }

  final _memoryCalls = <String, CallMarks>{};

  /// Asks the backend what is left (after each call); never throws.
  Future<LiveAllowance?> refreshAllowance() async {
    final user = _user;
    return user == null ? null : data!.refreshAllowance(user);
  }

  /// One of the learner's calls, for the recap card; null if not known.
  Future<CallRecord?> callRecord(String id) async {
    final user = _user;
    return user == null ? null : data!.call(user, id);
  }

  /// The call agreed on in the conversation that has just ended; null if
  /// there is none, or it isn't known.
  Future<KeptCall?> nextCall() async {
    final user = _user;
    return user == null ? null : data!.nextCall(user);
  }

  /// The profile changed on the phone (an answer came, a change went): the
  /// course's switches may have, too. Nothing without the phone's data.
  Stream<void> get changes => data?.changes ?? const Stream.empty();

  /// The learner as the phone has them (`/v1/me`'s answer), at once; null
  /// without the phone's copy, or before it has been read. The Spickzettel
  /// takes their name and the Anrede from it.
  Map<String, dynamic>? get keptMe {
    final user = _user;
    return user == null ? null : data!.peek(user);
  }

  /// The learner: the backend's answer (and kept), or the phone's copy when
  /// the backend can't be reached.
  Future<Map<String, dynamic>> me() => _read();

  /// Sends the changes the phone kept while the backend couldn't be
  /// reached, before a conversation: the backend builds the tutor's prompt
  /// from them. Never throws.
  Future<void> sync() async {
    final user = _user;
    if (user != null) await data!.sync(user);
  }

  /// The learner: the backend's (and kept), or the phone's copy when the
  /// backend can't be reached.
  Future<Map<String, dynamic>> _read() async {
    final user = _user;
    if (user != null) {
      try {
        return await data!.read(user);
      } on ApiException {
        rethrow;
      } catch (e) {
        // The phone's database isn't there: the backend alone.
        debugPrint('LearnerApi: no database ($e)');
      }
    }
    final me = await api.get(LearnerRepository.mePath, timeout: timeout);
    _hear(me.json!);
    return me.json!;
  }

  /// Saves [patch]: on the phone first and through the outbox, or straight
  /// to the backend without the phone's copy; the learner as saved.
  Future<Map<String, dynamic>> _change(Map<String, Object?> patch) async {
    final user = _user;
    _hear(patch);
    if (user != null) {
      try {
        return await data!.change(user, patch);
      } on ApiException {
        rethrow;
      } catch (e) {
        debugPrint('LearnerApi: no database ($e)');
      }
    }
    return (await api.send(
      'PATCH',
      LearnerRepository.mePath,
      body: patch,
      timeout: timeout,
    )).json!;
  }

  /// Deletes the learner's account and everything the backend keeps about
  /// them; there is no way back. Throws [ApiException] if it couldn't: then
  /// they still have it, or the answer got lost; asking again is safe.
  Future<void> deleteAccount() async {
    final user = _user;
    await api.send(
      'DELETE',
      LearnerRepository.mePath,
      guard: user == null ? null : () => _user == user,
    );
  }

  void close() {
    if (_owned) api.close();
  }
}
