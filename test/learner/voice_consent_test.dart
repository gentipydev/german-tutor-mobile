import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/voice_consent.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../data/fake_backend.dart';

/// Whether the learner's voice may go to OpenAI: what they said, kept with
/// their profile (the audit of 2026-12-22, item 10).
void main() {
  Map<String, Object?> me(Object? consent) => {
    'preferences': {'voice_consent': consent},
  };

  test('only a yes to the wording of now lets a conversation start', () {
    bool? allows(Object? consent) => VoiceConsent.of(me(consent))?.allows;
    const now = VoiceConsent.current;
    expect(allows({'given': true, 'version': now}), isTrue);
    expect(allows({'given': true, 'version': now + 1}), isTrue);
    expect(allows({'given': true, 'version': now - 1}), isFalse);
    expect(allows({'given': false, 'version': now}), isFalse);
    // Not asked yet, or nothing one can read a yes from.
    for (final odd in [
      null,
      true,
      'yes',
      <String, Object?>{},
      {'given': true},
    ]) {
      expect(allows(odd), isNull, reason: '$odd');
    }
    expect(VoiceConsent.of(null), isNull);
    expect(VoiceConsent.of({'preferences': null}), isNull);
    expect(VoiceConsent.of(const {}), isNull);
  });

  test('in the settings: a yes, a no, or not asked; never automatic', () {
    LearnerSettings read(Object? consent) =>
        LearnerSettings.fromJson({'level': 'A1', ...me(consent)});
    expect(read({'given': true, 'version': 2})[Setting.voice], isTrue);
    expect(read({'given': false, 'version': 2})[Setting.voice], isFalse);
    expect(read(null)[Setting.voice], isNull);
    expect(Setting.voice.automatic, isFalse);
    expect(Setting.voice.patch(false), me({'given': false, 'version': 2}));
    expect(Setting.voice.patch(true), me({'given': true, 'version': 2}));
  });

  group('with the phone\'s data', () {
    late FakeBackend backend;
    late AppDatabase db;
    var user = 'mia';
    late AppData data;

    LearnerApi open() {
      data = memoryAppData(
        api: backend.api(token: () => user),
        currentUser: () => user,
        database: db,
      );
      return LearnerApi(api: data.api, data: data.learners, userId: () => user);
    }

    setUp(() {
      user = 'mia';
      backend = FakeBackend();
      for (final who in ['mia', 'jan']) {
        backend.profile(who)['preferences'] = <String, dynamic>{};
      }
      db = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
    });
    tearDown(() => db.close());

    Object? kept(String who) =>
        (backend.me[who]!['preferences'] as Map)['voice_consent'];

    test(
      'a yes counts at once, reaches the backend, and is theirs alone',
      () async {
        final learners = open();
        await learners.me();
        expect(learners.voiceConsent, isNull);
        await learners.allowVoice();
        expect(learners.voiceConsent!.allows, isTrue);
        await data.flush();
        expect(kept('mia'), {'given': true, 'version': 2});
        // The next learner on this phone is asked themselves.
        user = 'jan';
        await learners.me();
        expect(learners.voiceConsent, isNull);
        expect(kept('jan'), isNull);
      },
    );

    test('a yes said offline survives a restart, and goes later', () async {
      final learners = open();
      await learners.me();
      backend.reachable = false;
      await learners.allowVoice();
      expect(learners.voiceConsent!.allows, isTrue);
      final again = open(); // the app starts again, still offline
      await again.me();
      expect(again.voiceConsent!.allows, isTrue);
      expect(kept('mia'), isNull);
      backend.reachable = true;
      await data.flush();
      expect(kept('mia'), {'given': true, 'version': 2});
    });

    test(
      'taken back in the settings, no conversation starts any more',
      () async {
        final learners = open();
        await learners.me();
        await learners.allowVoice();
        await learners.saveSetting(Setting.voice.patch(false));
        expect(learners.voiceConsent!.allows, isFalse);
        await data.flush();
        await learners.me();
        expect(learners.voiceConsent!.allows, isFalse);
        expect(kept('mia'), {'given': false, 'version': 2});
      },
    );

    test('taken back, the yes never counts again, not even while the '
        'backend\'s answer is being kept', () async {
      final learners = open();
      await learners.me();
      await learners.allowVoice();
      final allowed = <bool>[];
      var going = true;
      final saved = learners
          .saveSetting(Setting.voice.patch(false))
          .whenComplete(() => going = false);
      while (going) {
        // Between any two steps of it, not only once it rests.
        for (var i = 0; i < 100; i++) {
          await null;
          allowed.add(learners.voiceConsent!.allows);
        }
        await Future<void>.delayed(Duration.zero);
      }
      await saved;
      allowed.add(learners.voiceConsent!.allows);
      expect(allowed.last, isFalse);
      expect(allowed.skipWhile((a) => a), everyElement(isFalse));
    });

    test('taken back while the change before it is still on its way: no '
        'conversation starts, not after a restart either', () async {
      final learners = open();
      await learners.me();
      await learners.allowVoice();
      final store = SettingsStore(learners, ownerId: 'mia');
      await store.show();
      // The backend takes its time (it has to wake up).
      final answers = backend.hold = Completer<void>();
      store
        ..change(Setting.pace, 'slow')
        ..change(Setting.voice, false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(store.saving, isTrue);
      expect(learners.voiceConsent!.allows, isFalse);

      // The app is closed before the backend has answered, and starts again.
      store.dispose();
      backend
        ..hold = null
        ..reachable = false;
      answers.complete();
      final again = open();
      await again.me();
      expect(again.voiceConsent!.allows, isFalse);
      backend.reachable = true;
      await data.flush();
      expect(kept('mia'), {'given': false, 'version': 2});
      expect(
        (backend.me['mia']!['preferences'] as Map)['speaking_pace'],
        'slow',
      );
    });

    test('changed back and forth, the last word counts', () async {
      final learners = open();
      await learners.me();
      final store = SettingsStore(learners, ownerId: 'mia');
      await store.show();
      final answers = backend.hold = Completer<void>();
      store
        ..change(Setting.voice, true)
        ..change(Setting.voice, false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(learners.voiceConsent!.allows, isFalse);
      backend.hold = null;
      answers.complete();
      await store.settled;
      expect(store.settings![Setting.voice], isFalse);
      expect(store.unsaved, isFalse);
      expect(kept('mia'), {'given': false, 'version': 2});
      store.dispose();
    });

    test(
      'a yes the backend refuses (an older one) counts for this run',
      () async {
        final learners = open();
        await learners.me();
        backend.status = 422;
        await expectLater(learners.allowVoice(), throwsA(isA<ApiException>()));
        expect(learners.voiceConsent!.allows, isTrue);
      },
    );
  });

  test('without the phone\'s data: what the backend last said', () async {
    var consent = <String, Object?>{'given': true, 'version': 2};
    final learners = LearnerApi(
      client: MockClient((request) async {
        if (request.method == 'PATCH') {
          final patch = jsonDecode(request.body) as Map<String, dynamic>;
          consent = {...(patch['preferences'] as Map)['voice_consent'] as Map};
        }
        return http.Response(
          jsonEncode({'onboarded': true, ...me(consent)}),
          200,
        );
      }),
      baseUrl: 'http://localhost:8000',
      accessToken: () async => 'token',
    );
    expect(learners.voiceConsent, isNull);
    await learners.status();
    expect(learners.voiceConsent!.allows, isTrue);
    await learners.saveSetting(Setting.voice.patch(false));
    expect(learners.voiceConsent!.allows, isFalse);
    await learners.allowVoice();
    expect(learners.voiceConsent!.allows, isTrue);
  });
}
