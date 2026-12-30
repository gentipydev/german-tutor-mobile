import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/prosody_tracker.dart';
import 'package:german_tutor_mobile/live/text_cues.dart';
import 'package:german_tutor_mobile/live/viseme_estimator.dart';
import 'package:german_tutor_mobile/live/voice_analyzer.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_mouth.dart';

/// Reads a PCM16 WAV's mono samples and rate (stdlib only).
(List<double>, int) readWav(String path) {
  final bytes = File(path).readAsBytesSync();
  final b = ByteData.sublistView(bytes);
  var at = 12;
  int? rate, channels, start, length;
  while (at + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(at, at + 4));
    final size = b.getUint32(at + 4, Endian.little);
    if (id == 'fmt ') {
      channels = b.getUint16(at + 10, Endian.little);
      rate = b.getUint32(at + 12, Endian.little);
    } else if (id == 'data') {
      start = at + 8;
      length = math.min(size, bytes.length - start);
    }
    at += 8 + size + (size.isOdd ? 1 : 0);
  }
  final ch = channels!;
  final n = length! ~/ (2 * ch);
  return (
    [
      for (var i = 0; i < n; i++)
        b.getInt16(start! + 2 * i * ch, Endian.little) / 32768,
    ],
    rate!,
  );
}

List<double> tone(double hz, int rate, double seconds, {double amp = 0.3}) => [
  for (var i = 0; i < rate * seconds; i++)
    amp * math.sin(2 * math.pi * hz * i / rate),
];

List<double> noise(int rate, double seconds, {double amp = 0.2, int seed = 1}) {
  final r = math.Random(seed);
  return [
    for (var i = 0; i < rate * seconds; i++) amp * (r.nextDouble() * 2 - 1),
  ];
}

void main() {
  group('VoiceAnalyzer', () {
    test('frames every 10 ms, finds pitch of a voiced tone', () {
      final a = VoiceAnalyzer();
      final frames = a.addSamples(tone(150, 24000, 0.5));
      expect(frames.length, 50);
      final pitched = frames.skip(10).where((f) => f.pitchHz != null);
      expect(pitched.length, greaterThan(30));
      for (final f in pitched) {
        expect(f.pitchHz!, closeTo(150, 12));
      }
      expect(frames.last.level, greaterThan(0.5));
    });

    test('silence is level 0, noise is unvoiced and high', () {
      final a = VoiceAnalyzer();
      final silent = a.addSamples(List.filled(2400, 0.0));
      expect(silent.every((f) => f.level == 0), isTrue);
      final hiss = a.addSamples(noise(24000, 0.3)).skip(5).toList();
      expect(hiss.where((f) => f.voiced).length, lessThan(hiss.length ~/ 5));
      expect(hiss.last.bands[3] + hiss.last.bands[4], greaterThan(0.4));
    });

    test('PCM16 bytes in, same as samples', () {
      final s = tone(200, 24000, 0.1);
      final bytes = ByteData(s.length * 2);
      for (var i = 0; i < s.length; i++) {
        bytes.setInt16(i * 2, (s[i] * 32767).round(), Endian.little);
      }
      final frames = VoiceAnalyzer().addBytes(bytes.buffer.asUint8List());
      expect(frames.length, 10);
    });
  });

  group('VisemeEstimator', () {
    VoiceFrame frame({
      double level = 0.6,
      List<double> bands = const [0.2, 0.2, 0.2, 0.2, 0.2],
      double? pitch = 120,
    }) => VoiceFrame(
      rms: level * 0.1,
      level: level,
      bands: bands,
      zcr: 0.05,
      pitchHz: pitch,
    );

    test('rules for the main shapes', () {
      final c = VisemeEstimator.classify;
      expect(
        c(frame(bands: [0.3, 0.6, 0.05, 0.03, 0.02]), []),
        TutorViseme.open,
      );
      expect(
        c(frame(bands: [0.55, 0.1, 0.32, 0.02, 0.01]), []),
        TutorViseme.ee,
      );
      expect(
        c(frame(bands: [0.9, 0.07, 0.008, 0.01, 0.01]), []),
        TutorViseme.round,
      );
      expect(
        c(frame(bands: [0.85, 0.1, 0.03, 0.01, 0.01]), []),
        TutorViseme.wide,
      );
      expect(
        c(frame(pitch: null, bands: [0.05, 0.05, 0.1, 0.2, 0.6]), []),
        TutorViseme.tongue,
      );
      expect(
        c(frame(pitch: null, bands: [0.05, 0.05, 0.1, 0.5, 0.3]), []),
        TutorViseme.sh,
      );
      expect(c(frame(level: 0), [], silentFor: 3), TutorViseme.closed);
      expect(c(frame(level: 0), [], silentFor: 100), TutorViseme.rest);
    });

    test('lips press before a voiced low onset (b/m/p lookahead)', () {
      final onset = frame(bands: [0.9, 0.07, 0.01, 0.01, 0.01]);
      expect(
        VisemeEstimator.classify(frame(level: 0), [
          frame(level: 0),
          onset,
        ], silentFor: 3),
        TutorViseme.bmp,
      );
      final vowel = frame(bands: [0.4, 0.5, 0.06, 0.02, 0.02]);
      expect(
        VisemeEstimator.classify(frame(level: 0), [vowel], silentFor: 3),
        TutorViseme.closed,
      );
    });

    test('debounces single-frame blips', () {
      final e = VisemeEstimator();
      final open = frame(bands: [0.3, 0.6, 0.05, 0.03, 0.02]);
      final ee = frame(bands: [0.55, 0.1, 0.32, 0.02, 0.01]);
      for (var i = 0; i < 10; i++) {
        e.next(open, const []);
      }
      expect(e.current, TutorViseme.open);
      e.next(ee, const []);
      expect(e.current, TutorViseme.open, reason: 'one frame is a blip');
      e.next(ee, const []);
      expect(e.current, TutorViseme.ee);
    });

    test('real German recordings use a varied, plausible set of shapes', () {
      for (final name in [
        'tragbare_katze',
        'risikoappetit',
        'ohrenentzuendung',
        'klaustrophobie',
      ]) {
        final (samples, rate) = readWav('audio_masters/$name.wav');
        final frames = VoiceAnalyzer(sampleRate: rate).addSamples(samples);
        final e = VisemeEstimator();
        final counts = <TutorViseme, int>{};
        var changes = 0;
        var prev = TutorViseme.rest;
        for (var i = 0; i < frames.length; i++) {
          final v = e.next(
            frames[i],
            frames.sublist(i + 1, math.min(frames.length, i + 7)),
          );
          counts[v] = (counts[v] ?? 0) + 1;
          if (v != prev) changes++;
          prev = v;
        }
        final talking = frames.where((f) => f.level > 0).length;
        // ignore: avoid_print
        print(
          '$name: ${frames.length} frames, $talking voiced-ish, '
          '$changes changes, '
          '${counts.entries.map((e) => '${e.key.name}=${e.value}').join(' ')}',
        );
        final shapes = counts.keys
            .where((v) => v != TutorViseme.rest && v != TutorViseme.closed)
            .length;
        expect(shapes, greaterThanOrEqualTo(3), reason: name);
        // Not chattering: on average a shape lasts 50 ms or more.
        expect(frames.length / math.max(1, changes), greaterThan(5));
      }
    });
  });

  group('TextCues', () {
    test('tutor praise, reassurance, questions, explanations', () {
      expect(
        TextCues.tutor('Perfekt! Das war richtig.')!.mood,
        TutorMood.delighted,
      );
      expect(TextCues.tutor('Sehr gut gemacht.')!.mood, TutorMood.proud);
      expect(
        TextCues.tutor('Kein Problem, versuch es noch einmal.')!.mood,
        TutorMood.reassuring,
      );
      expect(TextCues.tutor('Wie heißt du?')!.mood, TutorMood.asking);
      expect(TextCues.tutor('Wie heißt du?')!.gesture, TutorGesture.tilt);
      expect(
        TextCues.tutor('Super, und was ist das?')!.mood,
        TutorMood.happy,
        reason: 'praise beats the question',
      );
      expect(
        TextCues.tutor('Zum Beispiel: der Apfel.')!.mood,
        TutorMood.explaining,
      );
      expect(TextCues.tutor('Hallo! Ich bin Nico.')!.mood, TutorMood.greeting);
      expect(TextCues.tutor('Das ist ein Tisch.'), isNull);
    });

    test('words only on boundaries', () {
      // "gut" must not fire inside "Gutschein"; "hi" not inside "nicht".
      expect(TextCues.tutor('Der Gutschein ist nicht hier.'), isNull);
    });

    test('learner cues', () {
      expect(TextCues.student('Ich weiß nicht.')!.mood, TutorMood.reassuring);
      expect(TextCues.student("I don't know")!.mood, TutorMood.reassuring);
      expect(TextCues.student('Danke!')!.mood, TutorMood.happy);
      expect(TextCues.student('Ich heiße Anna.'), isNull);
    });

    test('SentenceSplitter joins deltas', () {
      final s = SentenceSplitter();
      expect(s.add('Hallo! Wie'), ['Hallo!']);
      expect(s.add(' geht'), isEmpty);
      expect(s.add(' es dir? Gut'), ['Wie geht es dir?']);
      expect(s.add('.'), isEmpty, reason: 'may continue as "Gut..."');
      expect(s.flush(), 'Gut.');
      expect(s.add('Es kostet 3.5 Euro. '), ['Es kostet 3.5 Euro.']);
    });
  });

  group('ExpressionDirector', () {
    late Duration now;
    late ExpressionDirector d;
    late List<TutorGesture> played;

    void advance(
      Duration by, {
      Duration step = const Duration(milliseconds: 50),
    }) {
      final end = now + by;
      while (now < end) {
        now += step;
        d.tick();
      }
    }

    setUp(() {
      now = Duration.zero;
      d = ExpressionDirector(clock: () => now);
      played = [];
      d.gestures.where((g) => g != TutorGesture.flare).listen(played.add);
    });

    /// The same with the moods that grin switched on.
    void withGrins() {
      d.dispose();
      d = ExpressionDirector(clock: () => now, grins: true);
      d.gestures.where((g) => g != TutorGesture.flare).listen(played.add);
    }

    tearDown(() => d.dispose());

    test('phases: listening → thinking → speaking → idle', () async {
      d.setStudentSpeaking(true);
      advance(const Duration(milliseconds: 400));
      expect(d.phase, ConversationPhase.listening);
      expect(d.mood, TutorMood.attentive);
      d.setStudentSpeaking(false);
      advance(const Duration(milliseconds: 300));
      expect(d.phase, ConversationPhase.listening, reason: 'short pause');
      advance(const Duration(seconds: 3));
      expect(d.phase, ConversationPhase.thinking);
      expect(d.mood, TutorMood.thinking);
      d.setTutorSpeaking(true);
      expect(d.talking, isTrue);
      advance(const Duration(seconds: 3));
      expect(d.mood, TutorMood.neutral);
      d.setTutorSpeaking(false);
      advance(const Duration(seconds: 3));
      expect(d.phase, ConversationPhase.idle);
    });

    test('he never grins, whatever is said and however lively', () async {
      final seen = <TutorMood>{};
      d.addListener(() => seen.add(d.mood));
      for (final said in [
        'Hallo Marta!',
        'Super, genau!',
        'Perfekt!',
        'Haha, lustig!',
        'Tschüss, bis bald!',
      ]) {
        final cue = TextCues.tutor(said)!;
        expect(FlexMouth.grins, contains(cue.mood), reason: said);
        d.setTutorSpeaking(true);
        d.tutorCue(cue);
        d.prosody(ProsodyCue.excited);
        advance(const Duration(seconds: 3));
        expect(d.mood, TutorMood.neutral, reason: '$said, while he speaks');
        d.setTutorSpeaking(false);
        advance(const Duration(seconds: 3));
      }
      d.setStudentSpeaking(true);
      d.studentCue(TextCues.student('Danke, super!')!);
      advance(const Duration(seconds: 3));
      expect(d.mood, TutorMood.attentive, reason: 'he goes on listening');
      d.lessonEvent(LessonEvent.complete);
      advance(const Duration(seconds: 5));
      expect(seen.intersection(FlexMouth.grins), isEmpty);
    });

    test('praise keeps its nod, and ends the mood before it', () async {
      d.setTutorSpeaking(true);
      d.tutorCue(const TextCue(TutorMood.explaining, reason: 'bedeutet'));
      advance(const Duration(milliseconds: 2500));
      expect(d.mood, TutorMood.explaining);
      final cue = TextCues.tutor('Genau!')!;
      d.tutorCue(cue);
      d.tutorGesture(cue.gesture!, cue.reason);
      advance(const Duration(milliseconds: 500));
      await Future<void>.delayed(Duration.zero);
      expect(d.mood, TutorMood.neutral);
      expect(played, [TutorGesture.nod]);
    });

    test('moods without a grin are as they were', () {
      d.setTutorSpeaking(true);
      for (final (said, mood) in [
        ('Sehr gut gemacht!', TutorMood.proud),
        ('Kein Problem.', TutorMood.reassuring),
        ('Probier es noch einmal.', TutorMood.encouraging),
      ]) {
        d.tutorCue(TextCues.tutor(said)!);
        advance(const Duration(milliseconds: 2500));
        expect(d.mood, mood, reason: said);
      }
    });

    test('mood changes at most every 2 s', () {
      withGrins();
      final changes = <(Duration, TutorMood)>[];
      d.addListener(() {
        final last = changes.isEmpty ? TutorMood.neutral : changes.last.$2;
        if (last != d.mood) {
          changes.add((now, d.mood));
        }
      });
      d.setTutorSpeaking(true);
      for (final m in [
        TutorMood.happy,
        TutorMood.explaining,
        TutorMood.asking,
        TutorMood.reassuring,
      ]) {
        d.tutorCue(TextCue(m, reason: m.name));
        advance(const Duration(milliseconds: 400));
      }
      advance(const Duration(seconds: 5));
      for (var i = 1; i < changes.length; i++) {
        expect(
          changes[i].$1 - changes[i - 1].$1,
          greaterThanOrEqualTo(ExpressionDirector.moodDwell),
        );
      }
      expect(changes.first.$2, TutorMood.happy);
    });

    test('lesson events beat text, text beats audio', () {
      withGrins();
      d.setTutorSpeaking(true);
      advance(const Duration(seconds: 3));
      d.prosody(ProsodyCue.excited);
      advance(const Duration(milliseconds: 400));
      expect(d.mood, TutorMood.happy);
      advance(const Duration(seconds: 2));
      d.tutorCue(const TextCue(TutorMood.explaining, reason: 'bedeutet'));
      advance(const Duration(milliseconds: 400));
      expect(d.mood, TutorMood.explaining);
      d.lessonEvent(LessonEvent.correct);
      expect(d.mood, TutorMood.proud, reason: 'lesson events are immediate');
    });

    test('a question waits for the answer, then yields to listening', () async {
      d.setTutorSpeaking(true);
      d.tutorCue(const TextCue(TutorMood.asking, gesture: TutorGesture.tilt));
      advance(const Duration(milliseconds: 400));
      d.setTutorSpeaking(false);
      advance(const Duration(seconds: 4));
      expect(d.mood, TutorMood.asking);
      d.setStudentSpeaking(true);
      advance(const Duration(seconds: 3));
      expect(d.mood, TutorMood.attentive);
    });

    test('gestures are rate-limited and dropped with reduce motion', () async {
      for (var i = 0; i < 6; i++) {
        d.tutorGesture(TutorGesture.nod, 'x');
        advance(const Duration(milliseconds: 500));
      }
      await Future<void>.delayed(Duration.zero);
      expect(played, [TutorGesture.nod], reason: 'same gesture: 6 s apart');

      d.tutorGesture(TutorGesture.browFlash, 'x');
      d.tutorGesture(TutorGesture.wink, 'x'); // too soon: waits, then expires
      advance(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      expect(played, [TutorGesture.nod, TutorGesture.browFlash]);

      d.reduceMotion = true;
      advance(const Duration(seconds: 10));
      d.tutorGesture(TutorGesture.tilt, 'x');
      d.lessonEvent(LessonEvent.complete);
      await Future<void>.delayed(Duration.zero);
      expect(played.length, 2);
      expect(d.mood, TutorMood.proud, reason: 'held moods still show');
    });

    test('listening nods in the learner\'s pauses', () async {
      d.setStudentSpeaking(true);
      advance(const Duration(seconds: 2));
      d.setStudentSpeaking(false);
      advance(const Duration(milliseconds: 400));
      await Future<void>.delayed(Duration.zero);
      expect(played, [TutorGesture.nod]);
    });

    test('learner "ich weiß nicht" → reassuring into his reply', () {
      d.setStudentSpeaking(true);
      advance(const Duration(seconds: 1));
      d.studentCue(TextCues.student('Ich weiß nicht')!);
      d.setStudentSpeaking(false);
      advance(const Duration(milliseconds: 2500));
      expect(d.mood, TutorMood.reassuring);
      d.setTutorSpeaking(true);
      advance(const Duration(seconds: 1));
      expect(d.mood, TutorMood.reassuring);
    });
  });

  group('ProsodyTracker', () {
    VoiceFrame f(double level, double? pitch) => VoiceFrame(
      rms: level / 10,
      level: level,
      bands: const [0.3, 0.3, 0.2, 0.1, 0.1],
      zcr: 0.05,
      pitchHz: pitch,
    );

    List<ProsodyCue> phrase(ProsodyTracker t, double Function(int) pitch) {
      final cues = <ProsodyCue>[];
      for (var i = 0; i < 80; i++) {
        final c = t.add(f(0.6, pitch(i)));
        if (c != null) cues.add(c);
      }
      for (var i = 0; i < 25; i++) {
        final c = t.add(f(0, null));
        if (c != null) cues.add(c);
      }
      return cues;
    }

    test('flat phrases are quiet; a rising end is a question', () {
      final t = ProsodyTracker();
      expect(phrase(t, (_) => 120), isEmpty); // learns the baseline
      expect(phrase(t, (_) => 120), isEmpty);
      expect(phrase(t, (i) => i < 60 ? 120 : 160), [ProsodyCue.rising]);
    });
  });
}
