import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_face.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';

/// The tutor's face goes with what is written, calmly.
void main() {
  void run(void Function(FakeAsync time, ChatFace face) test) =>
      fakeAsync((time) {
        final face = ChatFace();
        test(time, face);
        face.dispose();
      });

  test('he takes it in, thinks, shows what he writes, and rests', () {
    run((time, face) {
      final gestures = <TutorGesture>[];
      face.gestures.listen(gestures.add);
      face.typing();
      expect(face.mood, TutorMood.attentive);
      face.sent('Das ist schwer. Hilfe!');
      expect((face.mood, face.writing), (TutorMood.reassuring, true));
      time.elapse(ChatFace.takesIn);
      expect(face.mood, TutorMood.thinking);
      time.elapse(const Duration(seconds: 3));
      expect(face.mood, TutorMood.thinking);
      face
        ..hears('Kein Prob')
        ..hears('lem! ')
        ..hears('Was ist heute ')
        ..hears('schwer?');
      // Each mood stays a moment; the last of them comes after it.
      expect(face.mood, TutorMood.attentive);
      time.elapse(ChatFace.dwell);
      expect(face.mood, TutorMood.reassuring);
      face.done();
      expect(face.writing, isFalse);
      time.elapse(ChatFace.dwell);
      expect(face.mood, TutorMood.asking);
      expect(gestures, contains(TutorGesture.tilt));
      time.elapse(ChatFace.after);
      expect(face.mood, TutorMood.neutral);
    });
  });

  test('when no answer comes, he stays kind', () {
    run((time, face) {
      face.sent('Hallo!');
      time.elapse(const Duration(seconds: 2));
      face.failed();
      expect((face.mood, face.writing), (TutorMood.reassuring, false));
      time.elapse(ChatFace.after);
      expect(face.mood, TutorMood.neutral);
    });
  });
}
