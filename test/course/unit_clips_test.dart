// The units' recordings (the course, phase 2, 2026-12-17): which words and
// lines the phone can play and in whose voice, and that a step that is
// heard is there only with its sound (hidden, not broken), only for a
// learner with the course.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';

import '../topics/fake_topics.dart';
import 'fake_sound.dart';

/// A bundle with these indexes (tutor → its index.json's text).
class _Bundle extends CachingAssetBundle {
  _Bundle(this.indexes);

  final Map<String, String> indexes;

  @override
  Future<ByteData> load(String key) async {
    for (final entry in indexes.entries) {
      if (key == BundledUnitClips.indexOf(entry.key)) {
        return ByteData.sublistView(
          Uint8List.fromList(utf8.encode(entry.value)),
        );
      }
    }
    throw StateError('no asset $key');
  }
}

TopicDetail _detail(String id) => TopicDetail.fromJson(detailJson(id));

List<String> _kinds(TopicDetail d) => [
  for (final s in d.steps) TopicDetail.kindOf(s),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the bundle', () {
    test('reads each tutor\'s index: lengths, word starts, faces', () async {
      final clips = await BundledUnitClips.load(
        bundle: _Bundle({
          'emma': jsonEncode({
            'tutor': 'emma',
            'clips': {
              'baecker/l_l1': {
                'ms': 2310,
                'face': true,
                'starts': [40, 420, 700, 1100, 1500],
              },
              'baecker/w_brot': {'ms': 812},
              'broken': {'ms': 'long'},
            },
          }),
        }),
      );
      final line = clips.of('emma', 'baecker/l_l1')!;
      expect(line.length, const Duration(milliseconds: 2310));
      expect(line.starts, [40, 420, 700, 1100, 1500]);
      expect(line.face, isTrue);
      expect(line.asset, 'audio/units/emma/baecker/l_l1.m4a');
      final word = clips.of('emma', 'baecker/w_brot')!;
      expect((word.starts, word.face), (null, false));
      // What it can't read is left out; a tutor without an index has none.
      expect(clips.of('emma', 'broken'), isNull);
      expect(clips.of('nico', 'baecker/l_l1'), isNull);
      expect(clips.countOf('nico'), 0);
    });

    test(
      'a bundle without any index has nothing, and breaks nothing',
      () async {
        final clips = await BundledUnitClips.load(bundle: _Bundle({}));
        expect(clips.word('baecker', 'brot'), isNull);
        expect(clips.hasLines('baecker', ['l1']), isFalse);
      },
    );

    test(
      'the app\'s own bundle has Emma\'s recordings of every recorded unit',
      () async {
        final clips = await BundledUnitClips.load();
        final texts = recordedClipTexts();
        expect(clips.countOf('emma'), texts.length);
        for (final key in texts.keys) {
          expect(clips.of('emma', key), isNotNull, reason: key);
        }
        // Nico's come later (3.4).
        expect(clips.countOf('nico'), 0);
      },
    );
  });

  group('whose voice (3.4)', () {
    test('with Emma alone, every learner hears her, whoever their tutor', () {
      final clips = FakeUnitClips(tutors: {'emma'});
      for (final tutor in ['nico', 'emma', null]) {
        expect(clips.word('baecker', 'brot', tutor: tutor)?.tutor, 'emma');
        expect(
          clips.line('baecker', 'l1', partner: true, tutor: tutor)?.tutor,
          'emma',
        );
        expect(
          clips.line('baecker', 'l2', partner: false, tutor: tutor)?.tutor,
          'emma',
        );
      }
    });

    test('once both have a line, the learner\'s tutor speaks the partner and '
        'the other one the model of the learner\'s line', () {
      final clips = FakeUnitClips(tutors: {'emma', 'nico'});
      for (final (tutor, other) in [('nico', 'emma'), ('emma', 'nico')]) {
        expect(
          clips.line('baecker', 'l1', partner: true, tutor: tutor)?.tutor,
          tutor,
        );
        expect(
          clips.line('baecker', 'l2', partner: false, tutor: tutor)?.tutor,
          other,
        );
        // A word: the learner's own tutor.
        expect(clips.word('baecker', 'brot', tutor: tutor)?.tutor, tutor);
      }
    });
  });

  group('a step that is heard', () {
    test('is there with its sound: Hören and the listening exercises, '
        'with their station', () {
      useSound();
      final d = _detail('baecker');
      expect(_kinds(d), [
        'words',
        'listen',
        'dialogue',
        'gap',
        'article',
        'build',
        'hear_pick',
        'match',
        'gap',
        'article',
        'build',
        'hear_build',
      ]);
      expect(d.topic.stations, [
        Station.words,
        Station.listen,
        Station.dialogue,
        Station.exercises,
      ]);
      final listen = d.steps[1] as ListenStep;
      expect(listen.dialogue.lines, hasLength(10));
      final pick = d.steps.whereType<HearPickStep>().single;
      expect(pick.line.id, 'l5');
      expect(pick.line.partner, isTrue);
      expect(pick.questions, 1);
      // A0's word game: the word heard first, with its drawing.
      final word = _detail('hallo').steps.whereType<HearWordStep>().single;
      expect(word.word.id, 'nacht');
      expect(word.options.map((w) => w.drawing), everyElement(isNotNull));
    });

    test('is left out without its sound, and so is a station that is only '
        'heard; the rest stays', () {
      useSound(clips: UnitClips.none);
      final d = _detail('baecker');
      expect(
        _kinds(d).where(TopicStep.ofCourse.contains),
        isEmpty,
        reason: 'no recordings on the phone',
      );
      expect(d.topic.stations, [
        Station.words,
        Station.dialogue,
        Station.exercises,
      ]);
    });

    test('a line without its recording takes Hören and its own exercise '
        'away, nothing else', () {
      useSound(clips: FakeUnitClips(without: {'baecker/l_l5'}));
      final d = _detail('baecker');
      expect(_kinds(d), isNot(contains('listen')));
      expect(_kinds(d), isNot(contains('hear_pick')));
      expect(_kinds(d), contains('hear_build'));
      expect(d.topic.stations, isNot(contains(Station.listen)));
    });

    test('a word without its recording takes its word game away', () {
      useSound(clips: FakeUnitClips(without: {'hallo/w_nacht'}));
      expect(_kinds(_detail('hallo')), isNot(contains('hear_word')));
      expect(_kinds(_detail('hallo')), contains('listen'));
    });

    test('outside the course the topic is as before the course: its classic '
        'steps and stations alone', () {
      useSound();
      final d = _detail('baecker');
      final outside = d.outsideCourse();
      expect(_kinds(outside).where(TopicStep.ofCourse.contains), isEmpty);
      expect(outside.steps, hasLength(d.steps.length - 3));
      expect(outside.topic.stations, [
        Station.words,
        Station.dialogue,
        Station.exercises,
      ]);
      expect(outside.questions, d.questions - 2);
    });

    test('the store shows them only to a learner with the course', () async {
      useSound();
      final store = TopicStore(FakeTopics(), ownerId: 'mia');
      addTearDown(store.dispose);
      await store.load();
      bool listens() =>
          store.topicOf('baecker')!.stations.contains(Station.listen);
      bool hears() =>
          store.detailOf('baecker')!.steps.any((s) => s is HearPickStep);
      expect(store.course, isFalse);
      expect((listens(), hears()), (false, false));
      var told = 0;
      store.addListener(() => told++);
      store.course = true;
      expect(told, 1);
      expect((listens(), hears()), (true, true));
      expect(
        (await store.open('baecker'))!.steps.whereType<ListenStep>(),
        hasLength(1),
      );
      store.course = false;
      expect((listens(), hears()), (false, false));
      // B1–C2 are preparations: nothing of theirs is heard either way.
      store.course = true;
      final b1 = store.list!.topics.firstWhere((t) => t.level == TopicLevel.b1);
      expect(b1.stations, Station.ofPreparation);
    });
  });
}
