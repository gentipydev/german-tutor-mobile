import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_copy.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The device's store, in memory.
class _Store implements ChoiceStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// A `/v1/me` as the backend answers it (`app/api/routes/me.py`).
Map<String, dynamic> _me({
  String level = 'A2',
  Map<String, Object?> preferences = const {'address': 'sie'},
  bool onboarded = true,
}) => {
  'id': 'mia',
  'level': level,
  'native_language': 'sq',
  'topics': ['music'],
  'daily_goal_minutes': 15,
  'onboarded': onboarded,
  'preferences': preferences,
  'automatic': LearnerCopy.automaticFor({
    'level': level,
    'native_language': 'sq',
    'preferences': preferences,
  }),
};

void main() {
  group('LearnerCopy', () {
    test('"Automatisch" as the backend works it out', () {
      // Every level, native language and style was checked against the
      // backend's `Learner.automatic_preferences` (200 cases); these are
      // its branches.
      expect(LearnerCopy.automaticFor({}), {
        'speaking_pace': 'slow',
        'explanations_in': 'en',
        'explanation_amount': 'often',
        'corrections': 'light',
        'address': 'du',
      });
      expect(
        LearnerCopy.automaticFor({'level': 'B1', 'native_language': 'de'}),
        {
          'speaking_pace': 'normal',
          'explanations_in': 'en',
          'explanation_amount': 'when_stuck',
          'corrections': 'normal',
          'address': 'du',
        },
      );
      expect(
        LearnerCopy.automaticFor({'level': 'C2', 'native_language': 'sq'}),
        {
          'speaking_pace': 'natural',
          'explanations_in': 'sq',
          'explanation_amount': 'german_only',
          'corrections': 'thorough',
          'address': 'du',
        },
      );
      expect(
        LearnerCopy.automaticFor({
          'level': 'B2',
          'preferences': {
            'learning_styles': ['gentle_corrections'],
          },
        })['corrections'],
        'normal',
      );
    });

    test('a patch applies as the backend applies it', () {
      final me = LearnerCopy.applyPatch(_me(), {
        'level': 'B1',
        'preferences': {'address': null, 'speaking_pace': 'natural'},
        'onboarded': true,
      });
      expect(me['level'], 'B1');
      expect(me['preferences'], {'speaking_pace': 'natural'});
      expect(me['topics'], ['music']);
    });

    test('patches merge into one, the later deciding, nulls kept', () {
      expect(
        LearnerCopy.mergePatch(
          {
            'topics': ['a'],
            'preferences': {'address': 'du', 'corrections': 'light'},
          },
          {
            'preferences': {'address': null},
            'daily_goal_minutes': 5,
          },
        ),
        {
          'topics': ['a'],
          'preferences': {'address': null, 'corrections': 'light'},
          'daily_goal_minutes': 5,
        },
      );
    });

    test(
      'keeps the backend\'s answer and the changes, across starts',
      () async {
        final store = _Store();
        final copy = LearnerCopy(store: store);
        expect(await copy.read('mia'), isNull);
        await copy.answered('mia', _me());
        final changed = await copy.change('mia', {
          'level': 'B2',
          'preferences': {'address': null},
        });
        expect(changed['level'], 'B2');
        expect(changed['preferences'], isEmpty);
        // Worked out again: the level changed.
        expect((changed['automatic'] as Map)['speaking_pace'], 'natural');
        await copy.written;

        final later = LearnerCopy(store: store);
        expect(
          later.peek('mia'),
          isNull,
          reason: 'not read from the store yet',
        );
        expect(await later.read('mia'), changed);
        expect(later.peek('mia'), changed);
        expect((await later.pending('mia'))!.patch, {
          'level': 'B2',
          'preferences': {'address': null},
        });
        // Someone else's copy is their own.
        expect(await later.read('leo'), isNull);
      },
    );

    test('an answer clears only the changes it answers', () async {
      final copy = LearnerCopy(store: _Store());
      await copy.answered('mia', _me());
      await copy.change('mia', {'daily_goal_minutes': 5});
      final sent = (await copy.pending('mia'))!;
      // Changed again while the first was on its way.
      await copy.change('mia', {'daily_goal_minutes': 10});
      await copy.answered('mia', {
        ..._me(),
        'daily_goal_minutes': 5,
      }, sent: sent.version);
      expect((await copy.read('mia'))!['daily_goal_minutes'], 10);
      final next = (await copy.pending('mia'))!;
      await copy.answered('mia', {
        ..._me(),
        'daily_goal_minutes': 10,
      }, sent: next.version);
      expect(await copy.pending('mia'), isNull);
    });
  });

  group('LearnerApi with the device\'s copy', () {
    final requests = <http.Request>[];
    late Map<String, dynamic> server;
    late bool reachable;
    late int status;

    setUp(() {
      requests.clear();
      server = _me();
      reachable = true;
      status = 200;
    });

    LearnerApi api(LearnerCopy copy, {String? user = 'mia'}) => LearnerApi(
      client: MockClient((request) async {
        requests.add(request);
        if (!reachable) throw http.ClientException('No route to host');
        if (status != 200) return http.Response('{"detail": "x"}', status);
        if (request.method == 'PATCH') {
          final patch = jsonDecode(request.body) as Map<String, Object?>;
          server = LearnerCopy.applyPatch(server, patch)
            ..['automatic'] = LearnerCopy.automaticFor(server);
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(server)),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      baseUrl: 'http://localhost:8000',
      accessToken: () async => 'tok',
      copy: copy,
      userId: () => user,
    );

    test('reads the backend and keeps it', () async {
      final store = _Store();
      final first = LearnerCopy(store: store);
      expect((await api(first).readSettings())[Setting.address], 'sie');
      await first.written;
      // Away from the backend: the device's copy, on the next start too.
      reachable = false;
      final offline = api(LearnerCopy(store: store));
      final status = await offline.status();
      expect(status.onboarded, isTrue);
      expect(status.level, CefrLevel.a2);
      final read = await offline.readSettings();
      expect(read[Setting.address], 'sie');
      expect(read.automatic[Setting.pace], 'normal');
    });

    test('away from the backend, a save is kept and goes with the next '
        'call that reaches it', () async {
      final learners = api(LearnerCopy(store: _Store()));
      await learners.readSettings();
      reachable = false;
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
      expect(server['level'], 'A2', reason: 'nothing reached the backend');

      reachable = true;
      requests.clear();
      final read = await learners.readSettings();
      expect(requests.map((r) => r.method), ['PATCH', 'GET']);
      expect(jsonDecode(requests.first.body), {
        'preferences': {'speaking_pace': 'slow', 'tutor': 'emma'},
        'level': 'B2',
        'onboarded': true,
      });
      expect(read[Setting.pace], 'slow');
      expect(server['level'], 'B2');
      // Sent once.
      requests.clear();
      await learners.readSettings();
      expect(requests.map((r) => r.method), ['GET']);
    });

    test('a 5xx is a backend away too', () async {
      final learners = api(LearnerCopy(store: _Store()));
      await learners.readSettings();
      status = 503;
      final saved = await learners.saveSetting(Setting.dailyGoal.patch(30));
      expect(saved.dailyGoal, 30);
      expect((await learners.readSettings()).dailyGoal, 30);
    });

    test('a refusal still throws, and drops what waited', () async {
      final copy = LearnerCopy(store: _Store());
      final learners = api(copy);
      await learners.readSettings();
      status = 422;
      await expectLater(
        learners.saveSetting(Setting.topics.patch(['x'])),
        throwsA(isA<LearnerApiException>()),
      );
      expect(await copy.pending('mia'), isNull);
      expect((await copy.read('mia'))!['topics'], ['music']);
    });

    test('with nothing kept and no backend, a read fails as before', () async {
      reachable = false;
      await expectLater(
        api(LearnerCopy(store: _Store())).readSettings(),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('sync sends what waited, and never throws', () async {
      final learners = api(LearnerCopy(store: _Store()));
      await learners.readSettings();
      reachable = false;
      await learners.saveSetting(Setting.corrections.patch('light'));
      await learners.sync();
      reachable = true;
      requests.clear();
      await learners.sync();
      expect(requests.single.method, 'PATCH');
      expect((server['preferences'] as Map)['corrections'], 'light');
    });

    test('signed out, or without a copy, only the backend', () async {
      final learners = api(LearnerCopy(store: _Store()), user: null);
      reachable = false;
      await expectLater(
        learners.saveSetting(Setting.pace.patch('slow')),
        throwsA(isA<http.ClientException>()),
      );
      expect(learners.keptSettings, isNull);
    });

    test('the settings page shows the device\'s copy at once', () async {
      final store = _Store();
      final first = LearnerCopy(store: store);
      await api(first).readSettings();
      await first.written;
      final learners = api(LearnerCopy(store: store));
      await learners.status();
      final hold = Completer<void>();
      final slow = LearnerApi(
        client: MockClient((request) async {
          await hold.future;
          throw http.ClientException('timed out');
        }),
        baseUrl: 'http://localhost:8000',
        accessToken: () async => 'tok',
        copy: learners.copy,
        userId: () => 'mia',
      );
      final settings = SettingsStore(slow, ownerId: 'mia');
      final showing = settings.show();
      expect(settings.loading, isFalse);
      expect(settings.settings![Setting.address], 'sie');
      hold.complete();
      await showing;
      expect(settings.readFailed, isFalse);
      expect(settings.settings![Setting.address], 'sie');
      settings.dispose();
    });
  });
}
