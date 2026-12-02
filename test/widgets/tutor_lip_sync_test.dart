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

    test('a voice that is expected holds until its first shape', () {
      final lipSync = TutorLipSync();
      var calls = 0;
      lipSync.addListener(() => calls++);
      expect(lipSync.expected, isFalse);
      lipSync
        ..expect()
        ..expect();
      expect(lipSync.expected, isTrue);
      expect(calls, 1);
      lipSync.set(viseme: TutorViseme.rest, level: 0);
      expect(lipSync.expected, isTrue, reason: 'silence is not a shape');
      lipSync.set(viseme: TutorViseme.open, level: 0.5);
      expect(lipSync.expected, isFalse);
    });

    test('stop ends the wait for a voice, and says so', () {
      final lipSync = TutorLipSync()..expect();
      var calls = 0;
      lipSync.addListener(() => calls++);
      lipSync.stop();
      expect(lipSync.expected, isFalse);
      expect(calls, 1);
      lipSync.stop();
      expect(calls, 1);
    });

    test('a shape set directly ends the wait too', () {
      final lipSync = TutorLipSync()..expect();
      lipSync.viseme = TutorViseme.wide;
      expect(lipSync.expected, isFalse);
    });

    test('a shape\'s cap limits the opening; a new shape lifts it', () {
      final schwa = germanVisemes('bitte').last;
      final lipSync = TutorLipSync()
        ..set(viseme: schwa.viseme, maxLevel: schwa.maxLevel, level: 0.9);
      expect(lipSync.viseme, TutorViseme.open);
      expect(lipSync.level, 0.9);
      expect(lipSync.opening, VisemeSpan.schwaLevel);

      // The loudness moves under the cap; the shape keeps it.
      lipSync.set(level: 0.2);
      expect(lipSync.opening, 0.2);
      lipSync.pushLoudness(1, const Duration(seconds: 1));
      expect(lipSync.opening, VisemeSpan.schwaLevel);

      // The stressed a of the next word opens fully again.
      lipSync.set(viseme: TutorViseme.open);
      expect(lipSync.opening, closeTo(1, 1e-6));
      lipSync
        ..set(viseme: TutorViseme.wide, maxLevel: 0.3)
        ..viseme = TutorViseme.round;
      expect(lipSync.maxLevel, 1);
      lipSync
        ..set(maxLevel: 0.3)
        ..stop();
      expect(lipSync.maxLevel, 1);
    });

    test('viseme names match the Rive enum values', () {
      expect(TutorViseme.values.map((v) => v.name), [
        'rest',
        'open',
        'wide',
        'round',
        'closed',
        // Phase 5, appended so the earlier indices never move.
        'fv',
        'tongue',
        'sh',
        'ee',
        'bmp',
      ]);
    });
  });

  group('German spelling to visemes', () {
    /// Each span as `letters:shape`, plus `/cap` when it opens only a little.
    List<String> spans(String text) => [
      for (final s in germanVisemes(text))
        '${text.substring(s.start, s.end)}:${s.viseme.name}'
            '${s.maxLevel < 1 ? '/${s.maxLevel}' : ''}',
    ];

    test('the words from the review', () {
      const words = {
        'ein': ['e:open', 'i:ee', 'n:tongue'],
        'mein': ['m:bmp', 'e:open', 'i:ee', 'n:tongue'],
        'zwei': ['z:tongue', 'w:fv', 'e:open', 'i:ee'],
        'Haus': ['Ha:open', 'u:round', 's:tongue'],
        'Deutsch': ['D:tongue', 'eu:round', 't:tongue', 'sch:sh'],
        'Pferd': ['P:bmp', 'f:fv', 'e:wide', 'd:tongue'],
        'Zeit': ['Z:tongue', 'e:open', 'i:ee', 't:tongue'],
        'quer': ['qu:fv', 'e:wide'],
        'Wasser': ['W:fv', 'a:open', 'ss:tongue', 'e:open/0.4'],
        'Stein': ['S:sh', 't:tongue', 'e:open', 'i:ee', 'n:tongue'],
        'sechs': ['s:tongue', 'e:wide', 's:tongue'],
        'ich': ['i:ee'],
        'ach': ['a:open'],
        'Buch': ['B:bmp', 'u:round'],
        'Kuh': ['Ku:round'],
        'Kraft': ['Kra:open', 'f:fv', 't:tongue'],
        'bitte': ['b:bmp', 'i:ee', 'tt:tongue', 'e:open/0.3'],
        'haben': ['ha:open', 'b:bmp', 'e:open/0.3', 'n:tongue'],
        'Mutter': ['M:bmp', 'u:round', 'tt:tongue', 'e:open/0.4'],
      };
      for (final MapEntry(key: word, value: shapes) in words.entries) {
        expect(spans(word), shapes, reason: word);
      }
    });

    test('ei, ai and au are two shapes in a row; eu and äu stay round', () {
      expect(spans('Mai'), ['M:bmp', 'a:open', 'i:ee']);
      expect(spans('Bau'), ['B:bmp', 'a:open', 'u:round']);
      expect(spans('neu'), ['n:tongue', 'eu:round']);
      expect(spans('Bäume'), ['B:bmp', 'äu:round', 'm:bmp', 'e:open/0.3']);
    });

    test('pf is bmp then fv; tsch and dsch are tongue then sh', () {
      expect(spans('Apfel'), [
        'A:open',
        'p:bmp',
        'f:fv',
        'e:open/0.3',
        'l:tongue',
      ]);
      expect(spans('klatschen'), [
        'l:tongue',
        'a:open',
        't:tongue',
        'sch:sh',
        'e:open/0.3',
        'n:tongue',
      ]);
      expect(spans('Dschungel'), [
        'D:tongue',
        'sch:sh',
        'u:round',
        'nge:open/0.3',
        'l:tongue',
      ]);
    });

    test('j is ee, ä is wide, w, qu and ph are fv, z and ß are tongue', () {
      expect(spans('ja'), ['j:ee', 'a:open']);
      expect(spans('Käse'), ['Kä:wide', 's:tongue', 'e:open/0.3']);
      expect(spans('Wolle'), ['W:fv', 'o:round', 'll:tongue', 'e:open/0.3']);
      expect(spans('Quelle'), ['Qu:fv', 'e:wide', 'll:tongue', 'e:open/0.3']);
      expect(spans('Phase'), ['Ph:fv', 'a:open', 's:tongue', 'e:open/0.3']);
      expect(spans('Fuß'), ['F:fv', 'u:round', 'ß:tongue']);
      expect(spans('Katze'), ['Ka:open', 'tz:tongue', 'e:open/0.3']);
    });

    test('a word\'s first st or sp starts with sh; later ones are s', () {
      expect(spans('Sport'), ['S:sh', 'p:bmp', 'o:round', 't:tongue']);
      expect(spans('Straße'), [
        'S:sh',
        't:tongue',
        'ra:open',
        'ß:tongue',
        'e:open/0.3',
      ]);
      expect(spans('Fenster'), ['F:fv', 'e:wide', 'nst:tongue', 'e:open/0.4']);
      expect(spans('ist'), ['i:ee', 'st:tongue']);
    });

    test('k, g, ch, r, ng and h take the shape of the vowel after them', () {
      expect(spans('Kind'), ['Ki:ee', 'nd:tongue']);
      expect(spans('rot'), ['ro:round', 't:tongue']);
      expect(spans('Nico'), ['N:tongue', 'i:ee', 'co:round']);
      expect(spans('Hallo'), ['Ha:open', 'll:tongue', 'o:round']);
      expect(spans('lange'), ['l:tongue', 'a:open', 'nge:open/0.3']);
      // The n of nk is [ŋ], with no tongue tip.
      expect(spans('danke'), ['d:tongue', 'a:open', 'nke:open/0.3']);
    });

    test('...and keep the shape before them at a consonant or the end', () {
      expect(spans('noch'), ['n:tongue', 'o:round']);
      expect(spans('nicht'), ['n:tongue', 'i:ee', 't:tongue']);
      // Nothing before the k: the face keeps whatever it showed.
      expect(spans('Knie'), ['n:tongue', 'ie:ee']);
    });

    test('an h after a vowel is silent and keeps the shape before it', () {
      expect(spans('Sohn'), ['S:tongue', 'o:round', 'n:tongue']);
      expect(spans('fahren'), ['f:fv', 'a:open', 're:open/0.3', 'n:tongue']);
      expect(spans('sehen'), ['s:tongue', 'e:wide', 'e:open/0.3', 'n:tongue']);
    });

    test('chs and x are k + s', () {
      expect(spans('sechs'), ['s:tongue', 'e:wide', 's:tongue']);
      expect(spans('Fuchs'), ['F:fv', 'u:round', 's:tongue']);
      expect(spans('Taxi'), ['T:tongue', 'a:open', 'x:tongue', 'i:ee']);
    });

    test('a double consonant is one sound', () {
      expect(spans('Himmel'), ['Hi:ee', 'mm:bmp', 'e:open/0.3', 'l:tongue']);
      expect(spans('Ecke'), ['E:wide', 'cke:open/0.3']);
      expect(spans('Herr'), ['He:wide']);
    });

    test('only an unstressed final e opens just a little', () {
      expect(spans('den'), ['d:tongue', 'e:wide', 'n:tongue']);
      expect(spans('wen'), ['w:fv', 'e:wide', 'n:tongue']);
      expect(spans('der'), ['d:tongue', 'e:wide']);
      expect(spans('Bett'), ['B:bmp', 'e:wide', 'tt:tongue']);
      // ee and ie are long vowels, never unstressed.
      expect(spans('See'), ['S:tongue', 'ee:wide']);
      expect(spans('Idee'), ['I:ee', 'd:tongue', 'ee:wide']);
      expect(spans('hier'), ['hie:ee']);
      // Only the last e; the r before it takes its shape.
      expect(spans('Lehrer'), ['L:tongue', 'e:wide', 're:open/0.4']);
    });

    test('in a phrase, neighbours merge, but not across a pause', () {
      expect(spans('Ich bin Nico.'), [
        'I:ee',
        'b:bmp',
        'i:ee',
        'n N:tongue',
        'i:ee',
        'co:round',
      ]);
      expect(spans('Hallo Oma'), [
        'Ha:open',
        'll:tongue',
        'o O:round',
        'm:bmp',
        'a:open',
      ]);
      expect(spans('Hallo. Oma'), [
        'Ha:open',
        'll:tongue',
        'o:round',
        'O:round',
        'm:bmp',
        'a:open',
      ]);
    });

    test('spans index the text as written, in any case', () {
      expect(spans('STRASSE'), [
        'S:sh',
        'T:tongue',
        'RA:open',
        'SS:tongue',
        'E:open/0.3',
      ]);
      expect(germanVisemes(''), isEmpty);
      expect(germanVisemes(' … 42 '), isEmpty);
    });

    test('one sound on its own', () {
      const open = TutorViseme.open, ee = TutorViseme.ee;
      expect(visemesForSound('ei'), [open, ee]);
      expect(visemesForSound('ai'), [open, ee]);
      expect(visemesForSound('au'), [open, TutorViseme.round]);
      expect(visemesForSound('pf'), [TutorViseme.bmp, TutorViseme.fv]);
      expect(visemesForSound('tsch'), [TutorViseme.tongue, TutorViseme.sh]);
      expect(visemesForSound('eu'), [TutorViseme.round]);
      expect(visemesForSound('äu'), [TutorViseme.round]);
      expect(visemesForSound('j'), [ee]);
      expect(visemesForSound('Ä'), [TutorViseme.wide]);
      expect(visemesForSound('qu'), [TutorViseme.fv]);
      expect(visemesForSound('W'), [TutorViseme.fv]);
      expect(visemesForSound('ss'), [TutorViseme.tongue]);
      for (final sound in ['k', 'g', 'ch', 'r', 'ng', 'h']) {
        expect(visemesForSound(sound), isEmpty, reason: sound);
      }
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
