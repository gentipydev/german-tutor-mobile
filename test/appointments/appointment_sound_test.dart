// What "Termin üben" says: the texts come from the backend, the recordings are in
// the app, and a recording is found only by the name the backend makes of the
// sentence itself (trap 17).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment.dart';
import 'package:german_tutor_mobile/appointments/appointment_sound.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';

import '../course/fake_sound.dart';
import 'appointments_harness.dart';

class _Bundle extends CachingAssetBundle {
  _Bundle(this.text);

  final String? text;

  @override
  Future<ByteData> load(String key) async => text == null
      ? throw FlutterError('no $key')
      : ByteData.sublistView(utf8.encode(text!));
}

const _name = 'seit_wann_wohnen_sie_9b80c4c8';

Said _said({String? sound = _name}) =>
    Said((de: 'Seit wann wohnen Sie dort?', en: 'Since when?'), sound: sound);

void main() {
  test('the index says which sentences there are, and how long each is', () {
    final clips = AppointmentClips(
      AppointmentClips.parse({
        'clips': {
          _name: {'ms': 1830},
          'not_readable': 'yes',
        },
      }),
    );
    expect(clips.count, 1);
    final clip = clips.of(_said())!;
    expect(clip.length, const Duration(milliseconds: 1830));
    expect(clip.asset, 'audio/appointments/$_name.m4a');
    expect(clip.face, isFalse);
  });

  test('a changed sentence has another name, and so no sound instead of the '
      'wrong one', () {
    final clips = AppointmentClips(
      AppointmentClips.parse({
        'clips': {
          _name: {'ms': 1830},
        },
      }),
    );
    expect(clips.of(_said(sound: 'seit_wann_leben_sie_00000000')), isNull);
    expect(clips.of(_said(sound: null)), isNull);
  });

  test(
    'without an index, or with one it cannot read, the app says none',
    () async {
      for (final text in [null, '', '[]', '{"clips": 3}']) {
        expect((await AppointmentClips.load(bundle: _Bundle(text))).count, 0);
      }
    },
  );

  test('a sentence keeps the name of its recording on the phone', () {
    for (final said in [_said(), _said(sound: null)]) {
      final kept = Said.fromJson(
        jsonDecode(jsonEncode(said.toJson())) as Map<String, dynamic>,
      );
      expect((kept.text, kept.sound), (said.text, said.sound));
    }
  });

  group('the speaker', () {
    testWidgets('says the sentence, and a second tap stops it', (tester) async {
      final semantics = tester.ensureSemantics();
      final sound = useSound();
      recorded([_name]);
      await show(tester, Center(child: SayIt(_said())));
      expect(
        tester.getSemantics(find.byType(HearButton)),
        isSemantics(label: 'Anhören', isButton: true, isSelected: false),
      );
      await tester.tap(find.byType(SayIt));
      await tester.pump();
      expect(sound.played, [AppointmentClips.current.of(_said())]);
      expect(sound.playing.value, isNotNull);
      await tester.tap(find.byType(SayIt));
      await tester.pump();
      expect(sound.playing.value, isNull);
      expect(sound.played, hasLength(1));
      semantics.dispose();
    });

    testWidgets('is not there where nothing is recorded', (tester) async {
      useSound();
      await show(tester, Center(child: SayIt(_said())));
      expect(find.byType(HearButton), findsNothing);
      expect(tester.getSize(find.byType(SayIt)), Size.zero);
    });
  });
}
