import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';

/// A conversation on a clock that jumps, ticked as the call's loop does.
class _Talk {
  final turns = CallTurns();
  int _ms = 0;

  /// Everything the page was told: from when on (ms), and whose turn it was.
  final told = <(int, CallTurn)>[];

  CallTurn get now => turns.now;

  void pass(
    double seconds, {
    bool tutor = false,
    bool learner = false,
    bool soon = false,
    bool open = true,
  }) {
    final until = _ms + (seconds * 1000).round();
    for (; _ms < until; _ms += 10) {
      final changed = turns.tick(
        Duration(milliseconds: _ms),
        heard: tutor,
        soon: soon,
        speaks: learner,
        open: open,
      );
      if (changed) told.add((_ms, turns.now));
    }
  }

  /// The tutor says [words]: their text comes 0.3 s before they are heard.
  void tutor(String words, {double seconds = 1.5}) {
    turns.tutorSaid(words);
    pass(0.3);
    pass(seconds, tutor: true);
  }

  /// The learner says [words]: their text comes 0.4 s after their voice.
  void learner(String words, {double seconds = 1.5}) {
    pass(seconds, learner: true);
    pass(0.4);
    turns.learnerSaid();
  }

  /// How long it takes until it is [turn], in seconds; null: longer than 12.
  double? until(CallTurn turn) {
    final from = _ms;
    while (turns.now != turn) {
      if (_ms - from > 12000) return null;
      pass(0.01);
    }
    return (_ms - from) / 1000;
  }
}

void main() {
  late _Talk talk;
  setUp(() => talk = _Talk());

  group('the greeting:', () {
    test('the tutor is about to begin until somebody is heard', () {
      talk.turns.begins();
      talk.pass(3);
      expect(talk.now, CallTurn.thinking);
      talk.tutor('Hallo!');
      expect(talk.now, CallTurn.tutor);
    });

    test('the learner may begin', () {
      talk
        ..pass(1)
        ..pass(0.2, learner: true);
      expect(talk.now, CallTurn.learner);
    });

    test('where the tutor says nothing, it becomes the learner\'s turn', () {
      expect(talk.until(CallTurn.learner), closeTo(8, 0.05));
    });
  });

  group('the tutor\'s pause ends the turn', () {
    for (final (words, seconds) in const [
      ('Wie heißt du?', 0.5),
      ('Fragst du: „Wie geht es dir?“', 0.5),
      ('Das ist gut.', 0.8),
      ('Sehr gut! ', 0.8),
      ('Man sagt: „Ich bin müde.“', 0.8),
      ('Also', 1.6),
      ('Ich gehe heute,', 1.6),
      ('Sag bitte: „Ich habe', 1.6),
    ]) {
      test('after $seconds s: "$words"', () {
        talk.tutor(words);
        expect(talk.until(CallTurn.learner), closeTo(seconds, 0.05));
      });
    }

    test('but not while their next words are here', () {
      talk
        ..tutor('Das ist gut.')
        ..pass(0.7)
        ..tutor(' Und jetzt du:')
        ..pass(1.2)
        ..tutor(' Wie heißt du?');
      expect(talk.told.map((t) => t.$2), [CallTurn.tutor]);
    });

    test('nor while their next sound is, to be heard in a moment', () {
      talk
        ..tutor('Bist du fertig?')
        ..pass(0.4)
        ..pass(0.3, soon: true)
        ..pass(1, tutor: true);
      expect(talk.told.map((t) => t.$2), [CallTurn.tutor]);
      expect(talk.until(CallTurn.learner), closeTo(0.5, 0.05));
    });

    test(
      'nor so soon after their words that these can\'t have been heard yet',
      () {
        // "Wie war das für dich? Schön oder eher stressig?": the words of the
        // second question are here before the voice pauses after the first.
        talk
          ..tutor('Wie war das für dich?', seconds: 1)
          ..turns.tutorSaid(' Schön oder eher stressig?')
          ..pass(0.3, tutor: true)
          ..pass(0.9)
          ..pass(1.2, tutor: true);
        expect(talk.told.map((t) => t.$2), [CallTurn.tutor]);
        expect(talk.until(CallTurn.learner), closeTo(0.5, 0.05));

        // A tutor who was stopped has no such words.
        talk
          ..tutor('Und morgen?', seconds: 0.2)
          ..turns.stopped()
          ..pass(0.05);
        expect(talk.now, CallTurn.learner);
      },
    );

    test('and at once when the learner speaks in it', () {
      for (final soon in [false, true]) {
        talk
          ..tutor('Ich gehe heute')
          ..pass(0.4, soon: soon)
          ..pass(0.05, learner: true, soon: soon);
        expect(talk.now, CallTurn.learner);
        talk.pass(0.7);
      }
    });
  });

  group('both at once:', () {
    test('the learner\'s "Mhm" takes no turn', () {
      talk
        ..tutor('Ich gehe heute')
        ..pass(0.4, tutor: true, learner: true)
        ..pass(1, tutor: true);
      expect(talk.turns.learnerSaid(), isFalse);
      expect(talk.told.map((t) => t.$2), [CallTurn.tutor]);
    });

    test('nor does the tutor\'s', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Mir geht es')
        ..pass(0.4, tutor: true, learner: true)
        ..pass(1, learner: true);
      expect(talk.told.map((t) => t.$2), [CallTurn.tutor, CallTurn.learner]);
    });

    test('a tutor who goes on talking has it', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Mir geht es')
        ..pass(0.6, tutor: true, learner: true);
      expect(talk.now, CallTurn.tutor);
    });
  });

  group('thinking', () {
    test('begins 1.2 s after the learner\'s voice, and lasts until the answer '
        'is heard', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Mir geht es gut');
      expect(talk.until(CallTurn.thinking), closeTo(0.8, 0.05));
      talk.turns.tutorSaid('Das');
      talk.pass(0.3);
      expect(talk.now, CallTurn.thinking);
      talk.pass(0.05, tutor: true);
      expect(talk.now, CallTurn.tutor);
    });

    test('has nothing to do with a cough', () {
      talk
        ..tutor('Wie geht es dir?')
        ..pass(1)
        ..pass(0.3, learner: true);
      expect(talk.until(CallTurn.thinking), isNull);
    });

    test('ends when the learner goes on', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Mir geht es')
        ..pass(1);
      expect(talk.now, CallTurn.thinking);
      talk.pass(0.05, learner: true);
      expect(talk.now, CallTurn.learner);
    });

    test('doesn\'t begin once the first words of the answer are here', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Gut')
        ..pass(0.6)
        ..tutor('Das freut mich.');
      expect(talk.told.map((t) => t.$2), [
        CallTurn.tutor,
        CallTurn.learner,
        CallTurn.tutor,
      ]);
    });

    test('ends after 8 s without an answer', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Gut')
        ..pass(1);
      expect(talk.until(CallTurn.learner), closeTo(8 - 0.4 - 1, 0.05));
      expect(talk.until(CallTurn.thinking), isNull);
    });

    test('counts from the last words where the voice is too soft', () {
      talk
        ..tutor('Wie geht es dir?')
        ..pass(2);
      for (var i = 0; i < 5; i++) {
        talk.turns.learnerSaid();
        talk.pass(0.8);
        expect(talk.now, CallTurn.learner);
      }
      expect(talk.until(CallTurn.thinking), closeTo(0.4, 0.05));
    });
  });

  group('looking something up:', () {
    setUp(() {
      talk
        ..tutor('Was möchtest du üben?')
        ..learner('Was hatten wir letztes Mal?')
        ..pass(1);
      talk.turns.looksUp();
    });

    test('the tutor\'s pause is no turn of the learner\'s', () {
      talk
        ..tutor('Ich schaue kurz nach.')
        ..pass(3);
      expect(talk.now, CallTurn.thinking);
      talk.tutor(' Letztes Mal hatten wir den Dativ.');
      expect(talk.now, CallTurn.tutor);
      expect(talk.until(CallTurn.learner), closeTo(0.8, 0.05));
    });

    test('at most for 4 s', () {
      talk.tutor('Ich schaue kurz nach.');
      expect(talk.until(CallTurn.learner), closeTo(4, 0.05));
    });

    test('a question is for the learner', () {
      talk.tutor('Meinst du den Dativ?');
      expect(talk.until(CallTurn.learner), closeTo(0.5, 0.05));
    });

    test('and the learner may speak into it', () {
      talk
        ..tutor('Ich schaue kurz nach.')
        ..pass(1.5)
        ..pass(0.05, learner: true);
      expect(talk.now, CallTurn.learner);
    });
  });

  test('a stopped tutor has no turn, whatever was still to come', () {
    talk.tutor('Ich gehe heute');
    talk.turns
      ..tutorSaid(' ins Kino')
      ..stopped();
    expect(talk.now, CallTurn.learner);
    talk.pass(2);
    // (The page is told, too.)
    expect(talk.told.map((t) => t.$2), [CallTurn.tutor, CallTurn.learner]);
  });

  test('words that come late are of the turn before', () {
    talk
      ..tutor('Wie geht es dir?')
      ..learner('Mir geht es')
      ..tutor('Schön.', seconds: 0.6);
    expect(talk.turns.learnerSaid(), isFalse);
    talk.pass(0.1, tutor: true);
    expect(talk.now, CallTurn.tutor);
  });

  test('nor are they in a pause that is nearly over', () {
    talk
      ..tutor('Bis morgen!')
      ..learner('Tschüss')
      ..tutor('Tschüss.', seconds: 0.6)
      ..pass(0.6, soon: true);
    expect(talk.turns.learnerSaid(), isFalse);
    talk.pass(0.5, tutor: true);
    expect(talk.told.map((t) => t.$2), [
      CallTurn.tutor,
      CallTurn.learner,
      CallTurn.tutor,
    ]);
  });

  test('nor are they once the answer\'s first words are here', () {
    talk
      ..tutor('Was machst du heute?')
      ..pass(1)
      ..learner('Ich gehe')
      ..turns.tutorSaid(' Schön!');
    expect(talk.turns.learnerSaid(), isFalse); // nobody speaks
    talk.pass(0.1, learner: true);
    expect(talk.turns.learnerSaid(), isTrue); // they go on
  });

  group('the learner is told that they may speak', () {
    test('after 6 s of their turn, until they do', () {
      talk
        ..tutor('Wie geht es dir?')
        ..pass(0.5 + 5.9);
      expect(talk.turns.waiting, isFalse);
      talk.pass(0.2);
      expect(talk.turns.waiting, isTrue);
      talk.pass(0.05, learner: true);
      expect(talk.turns.waiting, isFalse);
    });

    test('not once they have said something', () {
      talk
        ..tutor('Wie geht es dir?')
        ..learner('Gut');
      for (var i = 0; i < 30; i++) {
        talk.pass(0.5);
        expect(talk.turns.waiting, isFalse);
      }
    });

    test('not while the tutor talks', () {
      talk.tutor('Ich erzähle dir etwas.', seconds: 20);
      expect(talk.turns.waiting, isFalse);
    });

    test('not while nobody can hear them, and then from the beginning', () {
      talk
        ..tutor('Wie geht es dir?')
        ..pass(2)
        ..pass(20, open: false);
      expect(talk.turns.waiting, isFalse);
      talk.pass(5.9);
      expect(talk.turns.waiting, isFalse);
      talk.pass(0.2);
      expect(talk.turns.waiting, isTrue);
      talk.pass(0.05, open: false);
      expect(talk.turns.waiting, isFalse);
    });
  });

  test('a new call begins with nothing of the last one', () {
    talk
      ..tutor('Wie geht es dir?')
      ..pass(8);
    expect(talk.turns.waiting, isTrue);
    talk.turns.reset();
    expect(talk.turns.waiting, isFalse);
    expect(talk.now, CallTurn.thinking);
  });
}
