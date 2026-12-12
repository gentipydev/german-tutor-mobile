import '../widgets/tutor_character.dart';

/// An expression suggested by something said: a mood to hold and, maybe,
/// one gesture. [strength] ranks cues found in the same sentence.
class TextCue {
  const TextCue(this.mood, {this.gesture, this.strength = 1, this.reason = ''});

  final TutorMood mood;
  final TutorGesture? gesture;
  final int strength;
  final String reason;

  @override
  String toString() => 'TextCue(${mood.name}, ${gesture?.name}, "$reason")';
}

/// Keyword cues for German and English, in what the tutor says
/// ("what he's saying") and in what the learner says.
///
/// Deliberately small and readable: tune the lists, not the code. Phrases
/// are matched on word boundaries in lower case, umlauts kept (ß → ss too).
class TextCues {
  /// Tutor sentence → mood. Strongest wins inside one sentence.
  static final _tutor = <(int, TutorMood, TutorGesture?, List<String>)>[
    (
      9,
      TutorMood.delighted,
      TutorGesture.bounce,
      [
        'perfekt',
        'ausgezeichnet',
        'fantastisch',
        'wunderbar',
        'beeindruckend',
        'großartig',
        'grossartig',
        'hervorragend',
        'spitze',
        'wow',
        'perfect',
        'excellent',
        'amazing',
        'fantastic',
        'brilliant',
        'wonderful',
        'genial',
      ],
    ),
    (
      8,
      TutorMood.proud,
      TutorGesture.nod,
      [
        'sehr gut',
        'gut gemacht',
        'toll gemacht',
        'stolz',
        'das hast du gut',
        'das hast du toll',
        'well done',
        'great job',
        'nicely done',
        'proud of you',
        'you did it',
        'geschafft',
      ],
    ),
    (
      7,
      TutorMood.reassuring,
      TutorGesture.nod,
      [
        'kein problem',
        'macht nichts',
        'keine sorge',
        'nicht schlimm',
        'fast richtig',
        'beinahe',
        'fast',
        'das ist normal',
        'ganz normal',
        'keine angst',
        'alles gut',
        'don\'t worry',
        'no problem',
        'no worries',
        'almost',
        'close',
        'it\'s okay',
        'that\'s okay',
        'it\'s fine',
        'take your time',
        'lass dir zeit',
        'nimm dir zeit',
      ],
    ),
    (
      6,
      TutorMood.happy,
      TutorGesture.nod,
      [
        'super',
        'toll',
        'stark',
        'genau',
        'richtig',
        'prima',
        'klasse',
        'schön',
        'gut',
        'freut mich',
        'gerne',
        'great',
        'nice',
        'good',
        'correct',
        'exactly',
      ],
    ),
    (
      6,
      TutorMood.greeting,
      TutorGesture.browFlash,
      [
        'hallo',
        'hi',
        'hey',
        'guten morgen',
        'guten tag',
        'guten abend',
        'willkommen',
        'servus',
        'moin',
        'grüß dich',
        'welcome',
        'hello',
        'nice to meet',
        'schön dich',
        'bis bald',
        'tschüss',
        'auf wiedersehen',
        'goodbye',
        'see you',
      ],
    ),
    (
      5,
      TutorMood.amused,
      null,
      ['haha', 'hehe', 'lustig', 'witzig', 'funny', 'lol', 'scherz', 'joke'],
    ),
    (
      4,
      TutorMood.encouraging,
      null,
      [
        'versuch',
        'probier',
        'noch einmal',
        'nochmal',
        'du schaffst',
        'los geht',
        'komm schon',
        'du bist dran',
        'jetzt du',
        'sag mal',
        'try',
        'again',
        'you can',
        'let\'s',
        'your turn',
        'go ahead',
      ],
    ),
    (
      3,
      TutorMood.explaining,
      null,
      [
        'zum beispiel',
        'bedeutet',
        'heißt',
        'heisst',
        'das wort',
        'man sagt',
        'artikel',
        'plural',
        'grammatik',
        'im deutschen',
        'weil',
        'denn',
        'means',
        'for example',
        'because',
        'the word',
        'in german',
        'article',
        'we say',
        'pronounce',
        'aussprache',
        'betonung',
      ],
    ),
    (
      2,
      TutorMood.thinking,
      null,
      ['hmm', 'mal sehen', 'lass mich', 'moment', 'let me think', 'let me see'],
    ),
  ];

  /// Learner sentence → how the tutor reacts while listening / before
  /// replying (empathy, not mirroring).
  static final _student = <(int, TutorMood, TutorGesture?, List<String>)>[
    (
      8,
      TutorMood.reassuring,
      null,
      [
        'ich weiß nicht',
        'weiß nicht',
        'weiss nicht',
        'keine ahnung',
        'verstehe nicht',
        'versteh nicht',
        'schwer',
        'schwierig',
        'hilfe',
        'entschuldigung',
        'sorry',
        'i don\'t know',
        'no idea',
        'difficult',
        'hard',
        'i don\'t understand',
        'confused',
        'help',
        'oh nein',
      ],
    ),
    (7, TutorMood.amused, null, ['haha', 'hehe', 'lol', 'lustig', 'funny']),
    (
      6,
      TutorMood.greeting,
      TutorGesture.browFlash,
      ['hallo', 'hi', 'hey', 'guten morgen', 'guten tag', 'hello', 'servus'],
    ),
    (
      5,
      TutorMood.happy,
      TutorGesture.nod,
      ['danke', 'dankeschön', 'thank', 'thanks', 'cool', 'super', 'toll'],
    ),
  ];

  static TextCue? tutor(String sentence) => _scan(_tutor, sentence, true);

  static TextCue? student(String sentence) => _scan(_student, sentence, false);

  static TextCue? _scan(
    List<(int, TutorMood, TutorGesture?, List<String>)> table,
    String sentence,
    bool tutor,
  ) {
    final text = ' ${_normalise(sentence)} ';
    TextCue? best;
    for (final (strength, mood, gesture, phrases) in table) {
      if (best != null && best.strength >= strength) break;
      for (final p in phrases) {
        if (text.contains(' $p ')) {
          best = TextCue(mood, gesture: gesture, strength: strength, reason: p);
          break;
        }
      }
    }
    // A tutor question (that isn't already praise etc.) asks, with a tilt.
    if (tutor && sentence.trimRight().endsWith('?')) {
      if (best == null || best.strength < 6) {
        return const TextCue(
          TutorMood.asking,
          gesture: TutorGesture.tilt,
          strength: 5,
          reason: '?',
        );
      }
    }
    return best;
  }

  /// Lower case, punctuation to spaces, single spaces.
  static String _normalise(String s) => s
      .toLowerCase()
      .replaceAll('’', '\'')
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s\x27]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Joins streamed transcript fragments and hands back whole sentences.
class SentenceSplitter {
  final _buf = StringBuffer();

  /// Appends a delta exactly as received; returns completed sentences.
  List<String> add(String delta) {
    _buf.write(delta);
    final text = _buf.toString();
    final out = <String>[];
    var start = 0;
    for (final m in RegExp(r'[.!?…]+(\s|$)').allMatches(text)) {
      // Only a terminator followed by whitespace (or the end, if the next
      // delta can't extend it) ends a sentence; "3.5" must not split.
      if (m.end == text.length && m.group(1)!.isEmpty) continue;
      final s = text.substring(start, m.end).trim();
      if (s.isNotEmpty) out.add(s);
      start = m.end;
    }
    _buf
      ..clear()
      ..write(text.substring(start));
    return out;
  }

  /// The unfinished rest, e.g. when a turn ends without punctuation.
  String flush() {
    final s = _buf.toString().trim();
    _buf.clear();
    return s;
  }

  String get pending => _buf.toString();
}
