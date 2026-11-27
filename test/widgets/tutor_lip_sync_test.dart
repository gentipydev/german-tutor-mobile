import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/lip_sync_demo.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

void main() {
  group('TutorLipSync', () {
    test('clamps the level to 0–1 and notifies only on change', () {
      final lipSync = TutorLipSync();
      var calls = 0;
      lipSync.addListener(() => calls++);
      lipSync.level = 1.7;
      expect(lipSync.level, 1);
      lipSync.level = 1;
      lipSync.level = -2;
      expect(lipSync.level, 0);
      expect(calls, 2);
    });

    test('opens fast and closes slower', () {
      final rise = TutorLipSync()
        ..pushLoudness(1, const Duration(milliseconds: 35));
      final fall = TutorLipSync(level: 1)
        ..pushLoudness(0, const Duration(milliseconds: 35));
      expect(rise.level, closeTo(0.63, 0.01)); // one attack time constant
      expect(1 - fall.level, lessThan(rise.level)); // release is slower
    });

    test('stop returns to the mood mouth', () {
      final lipSync = TutorLipSync()
        ..set(viseme: TutorViseme.round, level: 0.6, held: true)
        ..stop();
      expect(lipSync.viseme, TutorViseme.rest);
      expect(lipSync.level, 0);
      expect(lipSync.held, isFalse);
    });

    test('viseme names match the Rive enum values', () {
      expect(TutorViseme.values.map((v) => v.name), [
        'rest',
        'open',
        'wide',
        'round',
        'closed',
      ]);
    });
  });

  group('LipSyncDemo', () {
    test('the loudness wave stays in 0–1 and pauses so the mouth closes', () {
      final levels = [
        for (var t = 0.0; t < 10; t += 1 / 30) LipSyncDemo.speechLevel(t),
      ];
      expect(levels.every((l) => l >= 0 && l <= 1), isTrue);
      expect(levels.where((l) => l == 0).length, greaterThan(30));
      expect(levels.where((l) => l > 0.5), isNotEmpty);
    });

    test('the mouth-shapes script uses every viseme but rest', () {
      final seen = {
        for (var t = 0.0; t < 5; t += 0.01) LipSyncDemo.syllable(t).$1,
      };
      expect(seen, {
        TutorViseme.open,
        TutorViseme.wide,
        TutorViseme.round,
        TutorViseme.closed,
      });
    });

    test('the rounded mouth is a held pose', () {
      final lipSync = TutorLipSync();
      LipSyncDemo.roundHold.apply(lipSync, 0);
      expect(lipSync.viseme, TutorViseme.round);
      expect(lipSync.held, isTrue);
      LipSyncDemo.none.apply(lipSync, 0);
      expect(lipSync.viseme, TutorViseme.rest);
    });
  });
}
