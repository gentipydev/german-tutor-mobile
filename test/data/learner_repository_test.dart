import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../course/speaking_data_test.dart' show allowanceJson;
import 'fake_backend.dart';

/// The learner's profile on the phone, through `LearnerApi` with the app's
/// data (LearnerRepository): read once, kept across starts, saved offline
/// and sent later through the outbox, the backend's answer winning.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  String? session = 'mia';

  setUp(() {
    backend = FakeBackend();
    backend.profile('mia').addAll({
      'native_language': 'sq',
      'topics': ['music'],
      'daily_goal_minutes': 15,
      'preferences': {'address': 'sie'},
    });
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    session = 'mia';
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => db.close());

  /// The app on this phone, started (again) on the same database.
  LearnerApi start({String? zone, Set<String> can = const {}}) {
    final data = memoryAppData(
      can: can,
      api: backend.api(token: () => session),
      currentUser: () => session,
      database: db,
    );
    return LearnerApi(
      api: data.api,
      data: data.learners,
      userId: () => session,
      zone: () async => zone,
    );
  }

  Future<void> settled() async {
    for (var i = 0; i < 100; i++) {
      if ((await db.select(db.outboxEntries).get()).isEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('changes still waiting');
  }

  test('a change once shown never shows undone, not even while the '
      'backend\'s answer is being kept', () async {
    final learners = start();
    await learners.me();
    final shown = <Object?>[];
    var going = true;
    final saved = learners
        .saveSetting(Setting.address.patch('du'))
        .whenComplete(() => going = false);
    while (going) {
      // Between any two steps of it, not only once it rests.
      for (var i = 0; i < 100; i++) {
        await null;
        shown.add(learners.keptSettings![Setting.address]);
      }
      await Future<void>.delayed(Duration.zero);
    }
    await saved;
    expect(shown.last, 'du');
    expect(shown.skipWhile((a) => a == 'sie'), everyElement('du'));
  });

  test('reads the backend in one start-up call and keeps it', () async {
    expect((await start().readSettings())[Setting.address], 'sie');
    expect(backend.calls, ['GET /v1/bootstrap']);
    // Away from the backend: the phone's copy, on the next start too.
    backend.reachable = false;
    final offline = start();
    final status = await offline.status();
    expect(status.onboarded, isTrue);
    expect(status.level, CefrLevel.a2);
    final read = await offline.readSettings();
    expect(read[Setting.address], 'sie');
    expect(read.automatic[Setting.pace], 'normal');
  });

  group('the newer features', () {
    Uri last() => backend.requests.last.url;

    test('the backend is asked for what this app has, and says what is on; '
        'the phone knows it offline too', () async {
      backend.features = {'chat', 'week'};
      final learners = start(can: {'exam', 'chat'});
      expect(learners.features, isEmpty);
      await learners.me();
      expect(last().queryParameters, {'can': 'chat,exam'});
      expect(learners.features, {'chat'});
      backend.reachable = false;
      final offline = start(can: {'exam', 'chat'});
      await offline.status();
      expect(offline.features, {'chat'});
      // One the phone was told of by another version of the app.
      final other = start(can: {'exam'});
      await other.status();
      expect(other.features, isEmpty);
    });

    test('switched on, and off again: the next start knows, though nothing '
        'else has changed', () async {
      backend.features = {};
      final learners = start(can: {'chat'});
      await learners.me();
      expect(learners.features, isEmpty);
      backend.features = {'chat'};
      await learners.me();
      expect(learners.features, {'chat'});
      backend.features = {};
      await learners.me();
      expect(learners.features, isEmpty);
    });

    test('an app without any of them asks as it always did', () async {
      backend.features = {'chat'};
      final learners = start();
      await learners.me();
      expect(last().hasQuery, isFalse);
      expect(learners.features, isEmpty);
    });

    test('a backend from before them says nothing: none is on', () async {
      final learners = start(can: {'chat'});
      await learners.me();
      expect(learners.features, isEmpty);
    });
  });

  test(
    'a learner known to be onboarded is answered at once at launch',
    () async {
      await start().readSettings();
      backend.hold = Completer<void>(); // a slow (or sleeping) backend
      final status = await start().status();
      expect(
        status.onboarded,
        isTrue,
        reason: 'without waiting for the backend',
      );
      backend.hold!.complete();
    },
  );

  test(
    'offline, saves are kept and shown, and go when the backend is back',
    () async {
      final learners = start();
      await learners.readSettings();
      backend.reachable = false;
      final saved = await learners.saveSetting(Setting.pace.patch('slow'));
      expect(saved[Setting.pace], 'slow');
      await learners.saveTutor(Tutors.byId('emma')!);
      await learners.saveOnboarding(
        LearnerProfile(
          cefrLevel: CefrLevel.b2,
          goals: const [],
          learningStyles: const [],
        ),
      );
      final kept = await learners.readSettings();
      expect(kept[Setting.pace], 'slow');
      expect(kept.level, CefrLevel.b2);
      expect(kept.automatic[Setting.explanationAmount], 'when_stuck');
      expect(
        backend.me['mia']!['level'],
        'A2',
        reason: 'nothing reached the backend',
      );

      // A restart, still offline: all of it is still there.
      final later = start();
      expect((await later.readSettings())[Setting.pace], 'slow');

      backend.reachable = true;
      await later.sync();
      await settled();
      expect(backend.writes, ['PATCH /v1/me', 'PATCH /v1/me', 'PATCH /v1/me']);
      expect(backend.me['mia']!['level'], 'B2');
      expect(
        (backend.me['mia']!['preferences'] as Map)['speaking_pace'],
        'slow',
      );
      expect((backend.me['mia']!['preferences'] as Map)['tutor'], 'emma');
      // Each sent once, each with its own key.
      final keys = backend.requests
          .where((r) => r.method == 'PATCH')
          .map((r) => r.headers['Idempotency-Key'])
          .toSet();
      expect(keys, hasLength(3));
    },
  );

  test('a 5xx is a backend away too', () async {
    final learners = start();
    await learners.readSettings();
    backend.status = 503;
    final saved = await learners.saveSetting(Setting.dailyGoal.patch(30));
    expect(saved.dailyGoal, 30);
    expect((await learners.readSettings()).dailyGoal, 30);
  });

  test('a refusal throws, and only that change is dropped', () async {
    final learners = start();
    await learners.readSettings();
    await expectLater(
      learners.saveSetting(Setting.topics.patch(['refuse-me'])),
      throwsA(isA<ApiException>().having((e) => e.refused, 'refused', isTrue)),
    );
    expect(await db.select(db.outboxEntries).get(), isEmpty);
    expect(
      (await learners.readSettings())[Setting.topics],
      isNot(contains('refuse-me')),
    );
  });

  test('with nothing kept and no backend, a read fails as before', () async {
    backend.reachable = false;
    await expectLater(
      start().readSettings(),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.offline),
      ),
    );
  });

  test(
    'the latest edit wins: an older change from this phone keeps the newer',
    () async {
      final learners = start();
      await learners.readSettings();
      backend.reachable = false;
      // Made offline on this phone...
      await learners.saveSetting(Setting.corrections.patch('light'));
      // ...while another phone set it later (its Edited-At is newer).
      backend.editedAt['mia'] = {
        'preferences.corrections': DateTime.now().add(const Duration(hours: 1)),
      };
      (backend.me['mia']!['preferences'] as Map)['corrections'] = 'thorough';
      backend.reachable = true;
      await learners.sync();
      await settled();
      expect(
        (backend.me['mia']!['preferences'] as Map)['corrections'],
        'thorough',
      );
      // The phone shows what the backend kept.
      expect(learners.keptSettings![Setting.corrections], 'thorough');
    },
  );

  test('signed out, or without the phone\'s copy, only the backend', () async {
    session = null;
    final learners = start();
    backend.reachable = false;
    await expectLater(
      learners.saveSetting(Setting.pace.patch('slow')),
      throwsA(isA<ApiException>()),
    );
    expect(learners.keptSettings, isNull);
  });

  test('the settings page shows the phone\'s copy at once', () async {
    await start().readSettings();
    final learners = start();
    await learners.status();
    backend.hold = Completer<void>();
    final settings = SettingsStore(learners, ownerId: 'mia');
    final showing = settings.show();
    expect(settings.loading, isFalse);
    expect(settings.settings![Setting.address], 'sie');
    backend.hold!.complete();
    await showing;
    expect(settings.readFailed, isFalse);
    expect(settings.settings![Setting.address], 'sie');
    settings.dispose();
  });

  test(
    'an unchanged profile is a 304: nothing comes, nothing is written',
    () async {
      final learners = start();
      await learners.readSettings();
      backend.requests.clear();
      await learners.readSettings();
      expect(backend.requests.single.headers['If-None-Match'], isNotNull);
    },
  );

  group('the timezone (the week begins on the learner\'s Monday)', () {
    /// The launch, and what it set off behind it.
    Future<LearnerApi> launch(String? zone) async {
      final learners = start(zone: zone);
      await learners.status();
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      return learners;
    }

    setUp(() {
      backend.profile('mia')['timezone'] = null;
      backend.allowance = allowanceJson(left: 300);
    });

    test('told once, then what is left is asked again', () async {
      final learners = await launch('Europe/Berlin');
      expect(backend.me['mia']!['timezone'], 'Europe/Berlin');
      expect(backend.calls, [
        'GET /v1/bootstrap',
        'PATCH /v1/me',
        'GET /v1/me/allowance',
      ]);
      expect(learners.allowance!.leftSeconds, 300);
      backend.requests.clear();
      await launch('Europe/Berlin');
      expect(backend.calls, ['GET /v1/bootstrap']);
    });

    test('a learner new to this phone, and one who travelled', () async {
      backend.profile('mia')['onboarded'] = false;
      await launch('Europe/Berlin');
      expect(backend.me['mia']!['timezone'], 'Europe/Berlin');
      backend.profile('mia')['onboarded'] = true;
      await launch('Europe/Berlin');
      await launch('America/New_York');
      expect(backend.me['mia']!['timezone'], 'America/New_York');
    });

    test('nothing without the phone\'s, or from an older backend', () async {
      await launch(null);
      backend.profile('mia').remove('timezone');
      await launch('Europe/Berlin');
      expect(backend.calls, everyElement('GET /v1/bootstrap'));
    });

    test('one the backend doesn\'t know changes nothing', () async {
      final learners = await launch('Nowhere/Else');
      expect(backend.me['mia']!['timezone'], isNull);
      expect(learners.keptMe!['timezone'], isNull);
      expect((await learners.status()).onboarded, isTrue);
    });

    test('offline it waits, once, and goes when the backend is back', () async {
      await start().readSettings();
      backend.reachable = false;
      await launch('Europe/Berlin');
      expect(backend.me['mia']!['timezone'], isNull);
      backend.reachable = true;
      await launch('Europe/Berlin');
      await settled();
      expect(backend.me['mia']!['timezone'], 'Europe/Berlin');
    });
  });
}
