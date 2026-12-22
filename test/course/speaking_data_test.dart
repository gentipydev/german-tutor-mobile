// The course, phase 3: what the phone knows about speaking. The live
// minutes (the backend's allowance; its week: weekly_minutes_test.dart) and one call's record; Probe as a unit's
// station for a learner whose tutor has recorded its lines (Emma's, until
// Nico's recordings come: hidden for his learners, and their unit is done
// without it); Sprechzeit with a mark of its own, outside "finished".
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../topics/fake_topics.dart';
import 'fake_sound.dart';

/// The backend's allowance: [left] seconds until [resets], [used] of them
/// [today]. With [week] false, as a backend from before the week says it.
Map<String, Object?> allowanceJson({
  bool limited = true,
  int used = 240,
  int left = 360,
  String resets = '2026-12-18T00:00:00Z',
  String? olderReset,
  String starts = '2026-12-11T00:00:00Z',
  String today = '2026-12-17',
  bool week = true,
}) => {
  'limited': limited,
  'daily_seconds': 600,
  'used_seconds': used,
  'left_seconds': left,
  'min_call_seconds': 45,
  'mission_seconds': 240,
  'free_seconds': 900,
  'resets_at': olderReset ?? resets,
  if (week) ...{
    'plan': 'free',
    'period': 'week',
    'period_seconds': 600,
    'period_starts_at': starts,
    'renews_at': resets,
    'today': today,
    'today_seconds': used,
  },
};

Topic _unit(String id, {Set<Station> done = const {}}) =>
    TopicList.fromJson(listJson(stations: {id: done})).topics
        .firstWhere((t) => t.id == id);

void main() {
  final noon = DateTime.utc(2026, 12, 17, 12);

  group('the allowance', () {
    test('reads the backend\'s answer, and nothing it can\'t read', () {
      final a = LiveAllowance.fromJson(allowanceJson())!;
      expect(a.limited, isTrue);
      expect(a.leftAt(noon), 360);
      expect(a.canStartAt(noon), isTrue);
      expect(a.missionMinutesAt(noon), 4);
      // The tutor page's offer counts it in whole minutes (2026-12-18).
      expect(a.minutesLeftAt(noon), 6);
      expect(a.totalMinutes, 10);
      expect(a.freshAt(noon), isFalse);
      expect(a.usedUpAt(noon), isFalse);
      expect(LiveAllowance.fromJson(null), isNull);
      expect(LiveAllowance.fromJson({'limited': true}), isNull);
    });

    test('used up it says so; once they are back it is whole again', () {
      final a = LiveAllowance.fromJson(allowanceJson(used: 570, left: 30))!;
      expect(a.canStartAt(noon), isFalse);
      expect(a.usedUpAt(noon), isTrue);
      expect(a.minutesLeftAt(noon), 0);
      final back = DateTime.utc(2026, 12, 18, 7);
      expect(a.leftAt(back), 600);
      expect(a.canStartAt(back), isTrue);
      expect(a.freshAt(back), isTrue);
      expect(a.minutesLeftAt(back), 10);
    });

    test('under a minute, but enough to start, still counts as one', () {
      final a = LiveAllowance.fromJson(allowanceJson(used: 550, left: 50))!;
      expect(a.canStartAt(noon), isTrue);
      expect(a.minutesLeftAt(noon), 1);
    });

    test('a Sprechzeit is as long as what is left, when that is less', () {
      final a = LiveAllowance.fromJson(allowanceJson(used: 450, left: 150))!;
      expect(a.missionMinutesAt(noon), 3);
    });

    test('without limits every call may start', () {
      final a = LiveAllowance.fromJson(
        allowanceJson(limited: false, used: 0, left: 0),
      )!;
      expect(a.canStartAt(noon), isTrue);
      expect(a.missionMinutesAt(noon), 4);
    });
  });

  group('a call\'s record', () {
    test('reads the mission\'s result and the recap once written', () {
      final r = CallRecord.fromJson({
        'id': 'c1',
        'topic_id': 'baecker',
        'mode': 'mission',
        'end_reason': 'limit',
        'mission': {
          'used': ['Ich hätte gern …'],
          'turns': 4,
          'seconds': 240,
          'done': true,
        },
        'recap_de': null,
        'recap_en': '',
      })!;
      expect(r.ended, isTrue);
      expect(r.mission!.used, ['Ich hätte gern …']);
      expect(r.mission!.done, isTrue);
      expect(r.recapDe, isNull);
      expect(r.recapEn, isNull);
      expect(CallRecord.fromJson({'mode': 'free'}), isNull);
      expect(CallRecord.fromJson({'id': 'c2'})!.ended, isFalse);
    });
  });

  group('Probe as a station', () {
    test('only for the learner of a tutor who recorded the lines', () {
      useSound(clips: FakeUnitClips(tutors: {'emma'}));
      final unit = _unit('baecker');
      expect(unit.probeVoices, {'emma'});
      expect(unit.forTutor('emma').stations.last, Station.probe);
      expect(unit.forTutor('emma').hasProbe, isTrue);
      expect(unit.forTutor('nico').hasProbe, isFalse);
      expect(unit.forTutor(null).hasProbe, isFalse);
      expect(unit.hasSprechzeit, isTrue);
    });

    test('a line missing a recording: no Probe for anyone', () {
      useSound(clips: FakeUnitClips(without: {'baecker/l_l3'}));
      expect(_unit('baecker').probeVoices, isEmpty);
    });

    test('done with it for Emma\'s learners, without it for Nico\'s', () {
      useSound(clips: FakeUnitClips(tutors: {'emma'}));
      final steps = _unit('baecker').stations.toSet();
      final unit = _unit('baecker', done: steps);
      expect(unit.forTutor('nico').finished, isTrue);
      expect(unit.forTutor('emma').finished, isFalse);
      expect(unit.forTutor('emma').next, Station.probe);
      final rehearsed = _unit('baecker', done: {...steps, Station.probe});
      expect(rehearsed.forTutor('emma').finished, isTrue);
    });

    test('Sprechzeit has its own mark and never decides "finished"', () {
      useSound(clips: FakeUnitClips(tutors: {'emma'}));
      final steps = _unit('baecker').stations.toSet();
      final talked = _unit('baecker', done: {...steps, Station.sprechzeit});
      expect(talked.sprechzeitDone, isTrue);
      expect(talked.forTutor('nico').finished, isTrue);
      expect(_unit('baecker', done: steps).sprechzeitDone, isFalse);
    });

    test('a topic outside the course has neither', () {
      useSound(clips: FakeUnitClips(tutors: {'emma', 'nico'}));
      final list = TopicList.fromJson(listJson()).topics;
      final prepared = list.where((t) => t.course == null);
      for (final t in prepared) {
        expect(t.forTutor('emma').hasProbe, isFalse, reason: t.id);
        expect(t.hasSprechzeit, isFalse, reason: t.id);
      }
    });
  });
}
