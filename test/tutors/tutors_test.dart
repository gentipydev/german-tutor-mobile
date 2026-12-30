import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/clip_frames.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/viseme_estimator.dart';
import 'package:german_tutor_mobile/live/voice_analyzer.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/mic_lines.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/placement_lines.dart';
import 'package:german_tutor_mobile/screens/spoken_words.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_figure.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/placement/nico_outline.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

void main() {
  group('who there is', () {
    test('Nico first, then Emma; each found by the id the backend uses', () {
      expect(Tutors.all.map((t) => t.id), ['nico', 'emma']);
      for (final tutor in Tutors.all) {
        expect(Tutors.byId(tutor.id), tutor);
      }
      expect(Tutors.byId(null), isNull);
      expect(Tutors.byId('max'), isNull);
    });

    test('a conversation the backend says nothing about was with Nico', () {
      expect(Tutors.whoTaught(null), Tutors.nico);
      expect(Tutors.whoTaught('emma'), Tutors.emma);
      expect(Tutors.whoTaught('max'), Tutors.nico);
    });

    test('a presence is Nico\'s unless it is told otherwise', () {
      final his = TutorPresence(), hers = TutorPresence(tutor: Tutors.emma);
      addTearDown(his.dispose);
      addTearDown(hers.dispose);
      expect(his.tutor, Tutors.nico);
      expect(hers.tutor, Tutors.emma);
      expect(his.face, isNot(hers.face));
    });

    test('each has a face and a voice of their own, in the bundle', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(Tutors.all.map((t) => t.figure.asset).toSet(), hasLength(2));
      expect(Tutors.all.map((t) => t.voice.name).toSet(), hasLength(2));
      for (final tutor in Tutors.all) {
        expect(File(tutor.figure.asset).existsSync(), isTrue);
        expect(pubspec, contains('- ${tutor.figure.asset}\n'));
        for (final part in [
          'greetings',
          'greetings/alone',
          'onboarding',
          'mic',
          'placement',
        ]) {
          expect(pubspec, contains('- assets/${tutor.clips}/$part/\n'));
        }
      }
    });
  });

  group('Nico is as he was', () {
    final lines = Tutors.nico.lines;

    test('his face, drawn as it is in his file', () {
      expect(Tutors.nico.figure, TutorFigure.nico);
      expect(TutorFigure.nico.asset, 'assets/rive/tutor_character.riv');
      expect(TutorFigure.nico.asDrawn, isTrue);
      expect(Tutors.nico.outline, same(NicoOutline.outline));
    });

    test('his lines are the ones in his files, in the same order', () {
      expect(lines.greetings.all, Greeting.all);
      expect(lines.onboarding.all, OnboardingLine.all);
      expect(lines.onboarding.questions, OnboardingLine.questions);
      expect(lines.onboarding.statements, OnboardingLine.statements);
      expect(lines.onboarding.closings, OnboardingLine.closings);
      expect(lines.mic.all, MicLines.all);
      expect(lines.placement.all, PlacementLines.all);
      expect(lines.invitation.mouth, Invitation.mouth);
      expect(lines.invitation.text, Invitation.text);
      expect(lines.welcome.clip, Welcome.clip);
      expect(lines.welcome.mouth, Welcome.mouth);
      for (final MapEntry(key: clip, value: starts)
          in spokenWordStarts.entries) {
        expect(lines.words[clip], starts);
        expect(Tutors.wordStarts(clip), starts);
      }
    });

    test('his voice is read as it was', () {
      const bands = VowelBands();
      expect((bands.open, bands.spread, bands.round), (0.3, 0.45, 0.12));
      expect(Tutors.nico.voice.vowels, same(const VowelBands()));
    });
  });

  // What a new tutor has to keep to, checked on everyone there is.
  for (final tutor in Tutors.all) {
    group('${tutor.name} says what every tutor says', () {
      final lines = tutor.lines, nico = Tutors.nico.lines;

      /// The words without the name in them.
      String same(String text, Tutor of) => text.replaceAll(of.name, '…');

      test('the same words on every line, the name aside', () {
        for (final (mine, his) in [
          (lines.onboarding.all, nico.onboarding.all),
          (lines.mic.all, nico.mic.all),
          (lines.placement.all, nico.placement.all),
        ]) {
          expect(
            [for (final l in mine) (same(l.text, tutor), l.hint == null)],
            [for (final l in his) (same(l.text, Tutors.nico), l.hint == null)],
          );
        }
        expect(
          [for (final g in lines.greetings.all) g.text],
          [for (final g in nico.greetings.all) g.text],
        );
        expect(lines.invitation.text, nico.invitation.text);
        expect(lines.welcome.text, nico.welcome.text);
      });

      test('the same face on every line, moment for moment', () {
        for (final (mine, his) in [
          (lines.onboarding.all, nico.onboarding.all),
          (lines.mic.all, nico.mic.all),
        ]) {
          for (final (i, line) in mine.indexed) {
            expect(
              [for (final c in line.face) (c.mood, c.gesture, c.glance)],
              [for (final c in his[i].face) (c.mood, c.gesture, c.glance)],
              reason: line.text,
            );
            expect(line.chipsAt != null, his[i].chipsAt != null);
            expect(line.askAt != null, his[i].askAt != null);
            expect(line.clearAt != null, his[i].clearAt != null);
          }
        }
      });

      test('a reply for every level, and a question for every card', () {
        final onboarding = lines.onboarding, placement = lines.placement;
        expect(onboarding.levelReplies.keys, CefrLevel.values);
        expect(onboarding.goalsReplies.keys, CefrLevel.values);
        expect(onboarding.levelClosings.keys, CefrLevel.values);
        expect(placement.results.keys, nico.placement.results.keys);
        expect(placement.prompts.keys, nico.placement.prompts.keys);
      });

      test('every recording is in their folder', () {
        for (final clip in [
          for (final g in lines.greetings.all) ...[g.clip, g.aloneClip],
          lines.invitation.clip,
          lines.welcome.clip,
          for (final l in lines.onboarding.all) l.clip,
          for (final l in lines.mic.all) l.clip,
          for (final l in lines.placement.all) l.clip,
        ]) {
          expect(clip, startsWith('${tutor.clips}/'));
          expect(File('assets/$clip').existsSync(), isTrue, reason: clip);
          expect(
            File('assets/${FramesFile.pathOf(clip)}').existsSync(),
            isTrue,
            reason: clip,
          );
        }
      });
    });
  }

  test('the texts take the name and the forms that go with it', () {
    final nico = Tutors.nico, emma = Tutors.emma;
    expect(nico.gender.noun, 'Tutor');
    expect(emma.gender.noun, 'Tutorin');
    expect(nico.stillWriting, 'Nico schreibt noch seine Notizen …');
    expect(emma.stillWriting, 'Emma schreibt noch ihre Notizen …');
    expect(nico.stillWritingEn, 'Nico is still writing his notes…');
    expect(emma.stillWritingEn, 'Emma is still writing her notes…');
    expect(emma.talk, 'Mit Emma sprechen');
    expect(emma.tapToTalk, 'Tap to start talking with Emma');
    expect(emma.recast, 'Emma hat es im Gespräch verbessert.');
  });

  test('a live lesson asks the backend for the tutor on screen', () {
    final live = Uri.parse('wss://api.example.com/v1/live');
    expect(GptLiveClient.withTutor(live, null), live);
    expect(
      GptLiveClient(uri: live, token: 't', tutor: 'emma').uri.toString(),
      'wss://api.example.com/v1/live?tutor=emma',
    );
    expect(
      GptLiveClient.withTutor(
        Uri.parse('ws://localhost:8000/v1/live?x=1'),
        'nico',
      ).queryParameters,
      {'x': '1', 'tutor': 'nico'},
    );
  });

  test('a voice brings its own vowel bands to the live mouth', () {
    // A vowel between Nico's bands and Emma's.
    const frame = VoiceFrame(
      rms: 0.2,
      level: 0.6,
      bands: [0.66, 0.34, 0.06, 0.005, 0.005],
      zcr: 0.05,
      pitchHz: 190,
    );
    TutorViseme read(Tutor tutor) =>
        VisemeEstimator.classify(frame, const [], vowels: tutor.voice.vowels);
    expect(read(Tutors.nico), TutorViseme.open);
    expect(read(Tutors.emma), TutorViseme.wide);
    final live = VisemeEstimator(vowels: Tutors.emma.voice.vowels);
    for (var i = 0; i < 8; i++) {
      live.next(frame, const []);
    }
    expect(live.current, TutorViseme.wide);
  });

  test('a figure drawn off its place says so', () {
    expect(const TutorFigure('a.riv').asDrawn, isTrue);
    expect(const TutorFigure('a.riv', scale: 1.05).asDrawn, isFalse);
    expect(const TutorFigure('a.riv', offset: Offset(0, 4)).asDrawn, isFalse);
    // Drawn past its sides, it still stands where it is, as big as it is.
    expect(const TutorFigure('a.riv', beside: 48).asDrawn, isTrue);
  });

  group('what reaches past the sides of the drawing is drawn, too', () {
    const art = TutorCharacter.artboard;

    test('Emma has the room for it, Nico needs none', () {
      expect(Tutors.emma.figure.beside, 48);
      expect(Tutors.nico.figure.beside, 0);
      expect(
        const TutorFigure('a.riv', beside: 48),
        isNot(const TutorFigure('a.riv')),
      );
      expect(Tutors.nico.figure.roomIn(const Size(280, 420), art, 3), 0);
    });

    test('in whole pixels, at least as much as she needs', () {
      for (final box in const [
        Size(280.28, 460), // taller than she is
        Size(400, 300), // wider
        Size(223.08, 325.7),
        Size(64, 93.44), // the picture over the messages
        Size.zero,
      ]) {
        for (final ratio in const [1.0, 2.0, 2.625, 3.0, 3.5]) {
          final room = Tutors.emma.figure.roomIn(box, art, ratio);
          final unit = math.min(box.width / art.width, box.height / art.height);
          final pixels = room * ratio;
          expect(pixels, closeTo(pixels.roundToDouble(), 1e-6));
          expect(pixels, greaterThanOrEqualTo(48 * unit * ratio - 1e-6));
          expect(pixels, lessThan(48 * unit * ratio + 1));
        }
      }
    });

    test('and there is a page beside her on every phone', () {
      // The page's sides on the narrowest phone and on a wide one.
      for (final size in const [Size(360, 420), Size(440, 620)]) {
        final box = TutorStage.nicoBox(size);
        final room = Tutors.emma.figure.roomIn(box.size, art, 3);
        expect(box.left - room, greaterThan(0), reason: '$size');
      }
    });
  });
}
