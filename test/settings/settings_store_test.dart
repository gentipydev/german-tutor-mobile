import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A `/v1/me` as the backend answers it (`app/api/routes/me.py`).
const _me = {
  'id': 'mia',
  'level': 'A2',
  'native_language': 'sq',
  'topics': ['music', 'gardening'],
  'daily_goal_minutes': 15,
  'preferences': {
    'voice': null,
    'speaking_pace': 'slow',
    'explanations_in': null,
    'explanation_amount': null,
    'corrections': 'thorough',
    'address': 'sie',
    'learning_styles': ['free_speaking'],
    'placement': null,
  },
  'automatic': {
    'speaking_pace': 'normal',
    'explanations_in': 'sq',
    'explanation_amount': 'often',
    'corrections': 'normal',
    'address': 'du',
  },
};

/// Answers each read and save from a script; saves are kept.
class _Source implements SettingsSource {
  _Source([Map<String, dynamic> me = _me])
    : me = jsonDecode(jsonEncode(me)) as Map<String, dynamic>;

  Map<String, dynamic> me;
  final saves = <Map<String, Object?>>[];

  /// The next answers to saves: a completer each, in order.
  final answers = <Completer<void>>[];
  bool failing = false;
  int reads = 0;
  Completer<void>? readHold;

  @override
  Future<LearnerSettings> readSettings() async {
    reads++;
    await readHold?.future;
    return LearnerSettings.fromJson(me);
  }

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async {
    saves.add(patch);
    if (answers.isNotEmpty) await answers.removeAt(0).future;
    if (failing) throw Exception('down');
    if (patch['preferences'] case final Map<String, Object?> p) {
      (me['preferences'] as Map<String, dynamic>).addAll(p);
    }
    for (final key in ['topics', 'daily_goal_minutes']) {
      if (patch.containsKey(key)) me[key] = patch[key];
    }
    return LearnerSettings.fromJson(me);
  }
}

void main() {
  group('LearnerSettings', () {
    test('reads /v1/me: each setting, the level and what automatic means', () {
      final s = LearnerSettings.fromJson(_me);
      expect(s.level, CefrLevel.a2);
      expect(s.help, isFalse);
      expect(s[Setting.pace], 'slow');
      expect(s[Setting.address], 'sie');
      expect(s[Setting.explanationsIn], isNull);
      expect(s[Setting.explanationAmount], isNull);
      expect(s[Setting.corrections], 'thorough');
      expect(s.dailyGoal, 15);
      expect(s.topics, ['music', 'gardening']);
      expect(s.automatic, {
        Setting.pace: 'normal',
        Setting.explanationsIn: 'sq',
        Setting.explanationAmount: 'often',
        Setting.corrections: 'normal',
        Setting.address: 'du',
      });
    });

    test('is lenient: what is missing or odd is left out', () {
      final s = LearnerSettings.fromJson({
        'level': 'Z9',
        'topics': ['music', 3, ''],
        'daily_goal_minutes': '15',
        'preferences': 'none',
        'automatic': {'speaking_pace': 7},
      });
      expect(s.level, isNull);
      expect(s.help, isFalse);
      expect(s.topics, ['music']);
      expect(s.dailyGoal, isNull);
      expect(s[Setting.pace], isNull);
      expect(s.automatic, isEmpty);
    });

    test('A0 and A1 get the English help', () {
      for (final (level, help) in const [
        ('A0', true),
        ('A1', true),
        ('A2', false),
        ('B1', false),
        ('C1', false),
      ]) {
        expect(
          LearnerSettings.fromJson({'level': level}).help,
          help,
          reason: level,
        );
      }
    });

    test('each setting\'s patch is what the backend\'s LearnerPatch takes', () {
      expect(Setting.pace.patch('slow'), {
        'preferences': {'speaking_pace': 'slow'},
      });
      expect(Setting.address.patch(null), {
        'preferences': {'address': null},
      });
      expect(Setting.explanationsIn.patch('es'), {
        'preferences': {'explanations_in': 'es'},
      });
      expect(Setting.explanationAmount.patch('when_stuck'), {
        'preferences': {'explanation_amount': 'when_stuck'},
      });
      expect(Setting.corrections.patch('light'), {
        'preferences': {'corrections': 'light'},
      });
      expect(Setting.dailyGoal.patch(20), {'daily_goal_minutes': 20});
      expect(Setting.dailyGoal.patch(null), {'daily_goal_minutes': null});
      expect(Setting.topics.patch(['music']), {
        'topics': ['music'],
      });
      expect(Setting.values.where((s) => s.automatic), [
        Setting.pace,
        Setting.address,
        Setting.explanationsIn,
        Setting.explanationAmount,
        Setting.corrections,
      ]);
    });

    test('every choice is a value the backend knows', () {
      // app/learners/schemas.py: Pace, Address, ExplanationAmount, Corrections.
      expect(SpeakingPace.values.map((c) => c.wire), [
        'slow',
        'normal',
        'natural',
      ]);
      expect(Address.values.map((c) => c.wire), ['du', 'sie']);
      expect(ExplanationAmount.values.map((c) => c.wire), [
        'often',
        'when_stuck',
        'german_only',
      ]);
      expect(Corrections.values.map((c) => c.wire), [
        'light',
        'normal',
        'thorough',
      ]);
      // LanguageCode: ^[a-z]{2,3}$, and never German (that's "Nur Deutsch").
      for (final language in ExplanationLanguage.offered) {
        expect(RegExp(r'^[a-z]{2,3}$').hasMatch(language.code), isTrue);
        expect(language.code, isNot('de'));
      }
      // Topic: lower case, 1–40 characters; at most 15 kept.
      for (final interest in Interest.values) {
        expect(interest.wire, interest.wire.toLowerCase());
        expect(interest.wire.length, inInclusiveRange(1, 40));
      }
      expect(Interest.values.length, lessThanOrEqualTo(Interest.most));
      // daily_goal_minutes: 1–240.
      for (final minutes in dailyGoalSteps) {
        expect(minutes, inInclusiveRange(1, 240));
      }
    });

    test('a language not offered is named by its code', () {
      expect(ExplanationLanguage.of('es').own, 'Español');
      expect(ExplanationLanguage.of('es').german, 'Spanisch');
      expect(ExplanationLanguage.of('hy').own, 'HY');
    });
  });

  group('SettingsStore', () {
    test('reads, then shows a change at once and saves it', () async {
      final source = _Source();
      final store = SettingsStore(source, ownerId: 'mia');
      expect(store.loading, isTrue);
      await store.show();
      expect(store.loading, isFalse);
      expect(store.settings![Setting.pace], 'slow');

      final answer = Completer<void>();
      source.answers.add(answer);
      expect(store.change(Setting.pace, 'natural'), isTrue);
      expect(store.settings![Setting.pace], 'natural');
      expect(store.saving, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(source.saves, [
        {
          'preferences': {'speaking_pace': 'natural'},
        },
      ]);
      answer.complete();
      await store.settled;
      expect(store.saving, isFalse);
      expect(store.settings![Setting.pace], 'natural');
      expect(store.unsaved, isFalse);
      // The same again changes nothing.
      expect(store.change(Setting.pace, 'natural'), isFalse);
      expect(source.saves, hasLength(1));
      store.dispose();
    });

    testWidgets('one that isn\'t saved goes back, and says so for a while', (
      tester,
    ) async {
      final source = _Source()..failing = true;
      final store = SettingsStore(source, ownerId: 'mia');
      await store.show();
      store.change(Setting.corrections, null);
      expect(store.settings![Setting.corrections], isNull);
      await store.settled;
      expect(store.settings![Setting.corrections], 'thorough');
      expect(store.unsaved, isTrue);
      await tester.pump(const Duration(seconds: 5));
      expect(store.unsaved, isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(store.unsaved, isFalse);
      store.dispose();
    });

    test('changes save one at a time, in order; a newer change of a setting '
        'decides over an older one that failed', () async {
      final source = _Source();
      final store = SettingsStore(source, ownerId: 'mia');
      await store.show();
      final first = Completer<void>(), second = Completer<void>();
      source.answers.addAll([first, second]);
      store
        ..change(Setting.dailyGoal, 30)
        ..change(Setting.dailyGoal, 5)
        ..change(Setting.topics, ['music']);
      await Future<void>.delayed(Duration.zero);
      // The second waits for the first.
      expect(source.saves, hasLength(1));
      source.failing = true;
      first.complete();
      await Future<void>.delayed(Duration.zero);
      expect(source.saves, hasLength(2));
      // The first failed, but 5 is newer: it stays, nothing said.
      expect(store.settings!.dailyGoal, 5);
      expect(store.unsaved, isFalse);
      source.failing = false;
      second.complete();
      await store.settled;
      expect(source.saves, [
        {'daily_goal_minutes': 30},
        {'daily_goal_minutes': 5},
        {
          'topics': ['music'],
        },
      ]);
      expect(store.settings!.dailyGoal, 5);
      expect(store.settings!.topics, ['music']);
      expect(source.me['daily_goal_minutes'], 5);
      store.dispose();
    });

    test('a failure goes back to what the backend has, not to what showed '
        'before', () async {
      final source = _Source();
      final store = SettingsStore(source, ownerId: 'mia');
      await store.show();
      store.change(Setting.pace, 'normal');
      await store.settled;
      source.failing = true;
      store.change(Setting.pace, 'natural');
      await store.settled;
      expect(store.settings![Setting.pace], 'normal');
      store.dispose();
    });

    test('reading again keeps changes on their way', () async {
      final source = _Source();
      final store = SettingsStore(source, ownerId: 'mia');
      await store.show();
      final hold = Completer<void>();
      source.answers.add(hold);
      store.change(Setting.address, 'du');
      // The backend, read meanwhile, doesn't have it yet.
      source.me['level'] = 'B1';
      await store.show();
      expect(store.settings![Setting.address], 'du');
      expect(store.settings!.level, CefrLevel.b1);
      hold.complete();
      await store.settled;
      expect(store.settings![Setting.address], 'du');
      // With nothing on its way, a read shows what the backend has.
      source.me['topics'] = ['art'];
      await store.show();
      expect(store.settings!.topics, ['art']);
      store.dispose();
    });

    test('a read that fails can be tried again', () async {
      final source = _FailingReads();
      final store = SettingsStore(source, ownerId: 'mia');
      await store.show();
      expect(store.readFailed, isTrue);
      expect(store.loading, isFalse);
      expect(store.change(Setting.pace, 'slow'), isFalse);
      source.down = false;
      final retry = store.retry();
      expect(store.loading, isTrue);
      await retry;
      expect(store.readFailed, isFalse);
      expect(store.settings, isNotNull);
      store.dispose();
    });

    test(
      'a save that answers after the page is gone changes nothing',
      () async {
        final source = _Source();
        final store = SettingsStore(source, ownerId: 'mia');
        await store.show();
        final hold = Completer<void>();
        source.answers.add(hold);
        store.change(Setting.pace, 'natural');
        store.dispose();
        hold.complete();
        await Future<void>.delayed(Duration.zero);
        // No notifying a disposed store (it would throw).
      },
    );
  });

  group('LearnerApi as the settings\' source', () {
    final requests = <http.Request>[];
    setUp(requests.clear);

    LearnerApi api(http.Response Function(http.Request) answer) => LearnerApi(
      client: MockClient((request) async {
        requests.add(request);
        return answer(request);
      }),
      baseUrl: 'http://localhost:8000',
      accessToken: () async => 'tok',
    );

    http.Response ok(Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );

    test('reads GET /v1/me and saves PATCH /v1/me, signed', () async {
      final learners = api((_) => ok(_me));
      final read = await learners.readSettings();
      expect(read[Setting.address], 'sie');
      final saved = await learners.saveSetting(Setting.address.patch(null));
      expect(saved.automatic[Setting.address], 'du');
      expect(requests.map((r) => r.method), ['GET', 'PATCH']);
      expect(requests.last.url.toString(), 'http://localhost:8000/v1/me');
      expect(requests.last.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(requests.last.body), {
        'preferences': {'address': null},
      });
    });

    test('a refused save throws, so the page goes back', () async {
      final learners = api((_) => http.Response('{"detail": "no"}', 422));
      expect(
        learners.saveSetting(Setting.topics.patch(['x'])),
        throwsA(isA<LearnerApiException>()),
      );
    });
  });
}

class _FailingReads implements SettingsSource {
  bool down = true;

  @override
  Future<LearnerSettings> readSettings() async {
    if (down) throw Exception('down');
    return LearnerSettings.fromJson(_me);
  }

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async =>
      LearnerSettings.fromJson(_me);
}
