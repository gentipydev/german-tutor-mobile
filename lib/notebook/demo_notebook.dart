import 'dart:async';

import 'notebook_api.dart';
import 'notebook_models.dart';

/// Notebook fixtures for working on the screen without a backend
/// (`NOTEBOOK_DEMO` in `.env`; tests). Every state the screen has:
/// recaps, all three practice groups, a mastered pattern, a conversation
/// still being reviewed that finishes after [reviewPolls] more looks, and a
/// transcript with three corrections, one of them not found in its line.
///
/// Served as JSON through the models' `fromJson`, as the backend's would be.
/// [level] is "B1" (no English help), "A1" (help lines), "A0" (help, no
/// practice cards) or "EMPTY" (a learner before their first conversation).
class DemoNotebook implements NotebookSource {
  DemoNotebook({
    this.level = 'B1',
    this.reviewPolls = 2,
    DateTime Function()? clock,
    this.delay = const Duration(milliseconds: 120),
  }) : _clock = clock ?? DateTime.now {
    _reviewed = reviewPolls == null || reviewPolls! <= 0;
  }

  final String level;

  /// Overview looks after the first before the latest conversation's review
  /// is done; null or 0: done from the start.
  final int? reviewPolls;

  /// How long each answer takes, as a network would.
  final Duration delay;

  final DateTime Function() _clock;
  late bool _reviewed;
  int _looks = 0;

  bool get _empty => level == 'EMPTY';
  bool get _help => level == 'A0' || level == 'A1';
  bool get _beginner => level == 'A0' || level == 'A1';

  Future<T> _later<T>(T Function() make) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return make();
  }

  DateTime get _now => _clock();
  String _at(Duration ago) => _now.subtract(ago).toUtc().toIso8601String();

  @override
  Future<NotebookOverview> overview() => _later(() {
    if (!_reviewed && ++_looks > reviewPolls!) _reviewed = true;
    return NotebookOverview.fromJson(_overview());
  });

  @override
  Future<WordPage> words({String? before}) => _later(() {
    final all = _words();
    // Pages of 8, so paging shows in the demo too.
    final start = before == null ? 0 : int.tryParse(before) ?? 0;
    final page = all.skip(start).take(8).toList();
    final next = start + 8 < all.length ? '${start + 8}' : null;
    return WordPage.fromJson({'items': page, 'next': next, 'ignored_key': 1});
  });

  @override
  Future<Practice> practice() => _later(() => Practice.fromJson(_practice()));

  @override
  Future<ConversationPage> conversations({String? before}) => _later(() {
    final all = _conversations();
    final start = before == null ? 0 : int.tryParse(before) ?? 0;
    final page = all.skip(start).take(4).toList();
    final next = start + 4 < all.length ? '${start + 4}' : null;
    return ConversationPage.fromJson({'items': page, 'next': next});
  });

  @override
  Future<ConversationDetail> conversation(String id) => _later(() {
    final row = _conversations().where((c) => c['id'] == id).firstOrNull;
    if (row == null) {
      throw const ApiException(ApiFailure.notFound, 'no such conversation');
    }
    return ConversationDetail.fromJson(_detail(row));
  });

  @override
  void close() {}

  // ---- The fixtures -------------------------------------------------------------

  Map<String, Object?> _overview() {
    if (_empty) {
      return {
        'name': 'Mia',
        'level': 'A1',
        'help': true,
        'stats': {},
        'latest': null,
        'just_mastered': [],
        'up_next': null,
        'reviewing': false,
      };
    }
    final latest = _conversations().first;
    final practice = _practice();
    return {
      'name': 'Mia',
      'level': level,
      'help': _help,
      'stats': {
        'conversations': 12,
        'minutes': 190,
        'words': _words().length,
        'practising': (practice['practising']! as List).length,
        'improving': (practice['improving']! as List).length,
        'mastered': (practice['mastered']! as List).length,
      },
      'latest': {
        for (final k in [
          'id',
          'started_at',
          'minutes',
          'status',
          'title_de',
          'title_en',
          'recap_de',
          'recap_en',
        ])
          k: latest[k],
      },
      'just_mastered': _reviewed && !_beginnerA0
          ? [
              {
                'key': 'word_order.verb_second',
                'label_de': 'Verb an Position 2',
              },
            ]
          : [],
      'up_next': _beginnerA0
          ? null
          : {
              'key': 'tense.perfekt_auxiliary',
              'label_de': 'Perfekt: sein oder haben?',
            },
      'reviewing': !_reviewed,
      'a_key_from_a_newer_backend': {'ignored': true},
    };
  }

  bool get _beginnerA0 => level == 'A0';

  List<Map<String, Object?>> _words() {
    if (_empty) return [];
    Map<String, Object?> w(
      int id,
      String lemma,
      String? article,
      String pos,
      String gloss,
      Duration ago, {
      String source = 'taught',
      int seen = 1,
      bool isNew = false,
      (String, String?)? talk,
      String? sentence,
    }) => {
      'id': id,
      'lemma': lemma,
      'article': article,
      'pos': pos,
      'gloss': gloss,
      'source': source,
      'times_seen': seen,
      'first_seen_at': _at(
        talk == null ? ago + const Duration(days: 2) * (seen - 1) : ago,
      ),
      'last_seen_at': _at(ago),
      'new': isNew,
      'talk_id': ?talk?.$1,
      'talk_title': ?talk?.$2,
      'sentence': ?sentence,
    };
    const m = Duration(minutes: 1), d = Duration(days: 1);
    const hamburg = ('demo-hamburg', 'Ein Tag in Hamburg');
    const doctor = ('demo-termin', 'Beim Arzt');
    const evening = ('demo-feierabend', 'Mein Feierabend');
    // (Before conversations had titles.)
    const journey = ('demo-reise', null);
    return [
      w(
        14,
        'Fischbrötchen',
        'das',
        'noun',
        'fish roll',
        m * 30,
        source: 'asked',
        isNew: true,
        talk: hamburg,
        sentence: 'Ein Fischbrötchen ist typisch für Hamburg.',
      ),
      w(
        13,
        'Hafen',
        'der',
        'noun',
        'harbour',
        m * 34,
        isNew: true,
        talk: hamburg,
        sentence: 'Dann sind wir zum Hafen gegangen.',
      ),
      w(
        12,
        'Brötchen',
        'das',
        'noun',
        'bread roll',
        m * 36,
        source: 'saved',
        isNew: true,
        talk: hamburg,
        sentence: 'Das ist ein Brötchen mit Fisch.',
      ),
      w(
        11,
        'Termin',
        'der',
        'noun',
        'appointment',
        d * 1,
        seen: 2,
        talk: doctor,
        sentence: 'Ich habe morgen einen Termin beim Arzt.',
      ),
      w(
        10,
        'umsteigen',
        null,
        'verb',
        'to change (trains)',
        d * 1,
        seen: 3,
        talk: doctor,
        sentence: 'In Altona musst du umsteigen.',
      ),
      w(
        9,
        'Haltestelle',
        'die',
        'noun',
        'stop (bus, tram)',
        d * 1,
        source: 'asked',
        talk: doctor,
      ),
      w(
        8,
        'Feierabend',
        'der',
        'noun',
        'end of the working day',
        d * 3,
        source: 'saved',
        talk: evening,
        sentence: 'Nach dem Feierabend koche ich gern.',
      ),
      w(
        7,
        'gemütlich',
        null,
        'adjective',
        'cosy',
        d * 3,
        source: 'asked',
        talk: evening,
        sentence: 'Mein Sofa ist sehr gemütlich.',
      ),
      w(
        6,
        'Rechnung',
        'die',
        'noun',
        'bill',
        d * 9,
        talk: journey,
        sentence: 'Die Rechnung kommt mit der Post.',
      ),
      w(
        5,
        'sich freuen auf',
        null,
        'phrase',
        'to look forward to',
        d * 9,
        source: 'saved',
        talk: journey,
        sentence: 'Ich freue mich auf die Reise.',
      ),
      w(
        4,
        'Verspätung',
        'die',
        'noun',
        'delay',
        d * 9,
        seen: 2,
        talk: journey,
        sentence: 'Der Zug hat Verspätung.',
      ),
      w(3, 'Gleis', 'das', 'noun', 'platform', d * 40),
      w(2, 'spazieren gehen', null, 'phrase', 'to go for a walk', d * 40),
      w(1, 'Wochenende', 'das', 'noun', 'weekend', d * 40, source: 'saved'),
    ];
  }

  static Map<String, Object?> _pattern(
    String key,
    String status,
    int occurrences,
    int sessions,
    int clean,
    String lastSeen,
    List<(String, String)> examples,
  ) {
    final (label, de, en) = _catalog[key]!;
    return {
      'key': key,
      'label_de': label,
      'description_de': de,
      'description_en': en,
      'status': status,
      'occurrences': occurrences,
      'sessions_seen': sessions,
      'correct_uses': clean * 2,
      'clean_sessions': clean,
      'last_seen_at': lastSeen,
      'examples': [
        for (final (said, correct) in examples)
          {'said': said, 'correct': correct},
      ],
    };
  }

  Map<String, List<Map<String, Object?>>> _practice() {
    if (_empty || _beginnerA0) {
      return {'practising': [], 'improving': [], 'mastered': []};
    }
    const d = Duration(days: 1);
    return {
      'practising': [
        _pattern(
          'tense.perfekt_auxiliary',
          'active',
          5,
          2,
          0,
          _at(const Duration(minutes: 20)),
          [
            ('Ich habe nach Hamburg gefahren', 'Ich bin nach Hamburg gefahren'),
            ('Wir haben spät aufgestanden', 'Wir sind spät aufgestanden'),
          ],
        ),
        _pattern('case.dative_preposition', 'active', 3, 2, 0, _at(d), [
          ('mit meine Freundin', 'mit meiner Freundin'),
        ]),
        if (!_beginner)
          _pattern('word_order.verb_final', 'active', 2, 1, 0, _at(d * 3), [
            ('weil es hat viel geregnet', 'weil es viel geregnet hat'),
          ]),
      ],
      'improving': [
        _pattern('separable.prefix', 'improving', 4, 3, 2, _at(d * 3), [
          ('Ich rufe an dich morgen', 'Ich rufe dich morgen an'),
        ]),
        _pattern('gender.noun', 'improving', 3, 2, 1, _at(d * 9), [
          ('der Lampe', 'die Lampe'),
          ('das Tisch', 'der Tisch'),
        ]),
      ],
      'mastered': [
        _pattern('word_order.verb_second', 'resolved', 6, 3, 3, _at(d * 9), [
          (
            'Gestern ich bin ins Kino gegangen',
            'Gestern bin ich ins Kino gegangen',
          ),
        ]),
      ],
    };
  }

  List<Map<String, Object?>> _conversations() {
    if (_empty) return [];
    const m = Duration(minutes: 1), d = Duration(days: 1);
    final simple = _beginner;
    Map<String, Object?> c(
      String id,
      Duration ago,
      int minutes,
      String status,
      String? de,
      String? en,
      int corrections,
      int words, [
      (String, String)? title,
    ]) => {
      'id': id,
      'started_at': _at(ago),
      'minutes': minutes,
      'status': status,
      'title_de': status == 'done' ? title?.$1 : null,
      'title_en': status == 'done' ? title?.$2 : null,
      'recap_de': status == 'done' ? de : null,
      'recap_en': status == 'done' ? en : null,
      'corrections': status == 'done' ? corrections : 0,
      'words': status == 'done' ? words : 0,
    };
    return [
      c(
        'demo-hamburg',
        m * 40,
        14,
        _reviewed ? 'done' : 'reviewing',
        simple
            ? 'Wir haben über Hamburg gesprochen. Du warst am Hafen, schön! Nächstes Mal '
                  'üben wir das Perfekt mit sein: ich bin gefahren.'
            : 'Wir haben über deine Reise nach Hamburg gesprochen, über den Hafen und das '
                  'Wetter. Nächstes Mal üben wir das Perfekt mit sein, zum Beispiel ich bin '
                  'gefahren.',
        simple
            ? 'We talked about Hamburg. You were at the harbour, nice! Next time we will '
                  'practise the Perfekt with sein: ich bin gefahren.'
            : 'We talked about your trip to Hamburg, the harbour and the weather. Next time '
                  "we'll practise the Perfekt with sein, for example ich bin gefahren.",
        3,
        3,
        ('Ein Tag in Hamburg', 'A day in Hamburg'),
      ),
      c(
        'demo-termin',
        d * 1,
        11,
        'done',
        'Du hast von deinem Termin beim Arzt erzählt und wie du mit der Bahn hingefahren '
            'bist. Nächstes Mal üben wir trennbare Verben wie umsteigen.',
        'You told me about your doctor’s appointment and how you got there by train. Next '
            'time we’ll practise separable verbs like umsteigen.',
        1,
        3,
        ('Beim Arzt', 'At the doctor’s'),
      ),
      c('demo-kurz', d * 2, 2, 'none', null, null, 0, 0),
      c(
        'demo-feierabend',
        d * 3,
        16,
        'done',
        'Wir haben über deinen Feierabend gesprochen und was du gern kochst. Nächstes Mal '
            'üben wir der, die und das bei Möbeln.',
        'We talked about your evenings after work and what you like to cook. Next time '
            'we’ll practise der, die and das with furniture.',
        2,
        2,
        ('Mein Feierabend', 'My evening after work'),
      ),
      c(
        'demo-reise',
        d * 9,
        21,
        'done',
        'Du hast mir von deiner Arbeit erzählt und wir haben eine Reise geplant. Nächstes '
            'Mal üben wir Sätze mit weil.',
        'You told me about your work and we planned a trip. Next time we’ll practise '
            'sentences with weil.',
        2,
        4,
      ),
      c(
        'demo-kino',
        d * 40,
        12,
        'done',
        'Wir haben über einen Film gesprochen, den du gesehen hast. Nächstes Mal üben wir '
            'das Verb an Position 2.',
        'We talked about a film you saw. Next time we’ll practise the verb in second '
            'place.',
        1,
        2,
      ),
    ];
  }

  Map<String, Object?> _detail(Map<String, Object?> row) {
    final reviewed = row['status'] == 'done';
    // As the backend writes them down: the "Mhm" in between is gone, and what
    // stood around it is one line, with the first one's number.
    const lines = {
      0: ('tutor', 'Hallo Mia! Wie war dein Wochenende?'),
      1: ('learner', 'Hallo Nico! Ich habe nach Hamburg gefahren.'),
      2: (
        'tutor',
        'Oh, schön! Du bist nach Hamburg gefahren. Was hast du dort gemacht?',
      ),
      3: (
        'learner',
        'Wir haben spät aufgestanden und dann sind wir zum Hafen gegangen. '
            'Mit meine Freundin, sie wohnt dort.',
      ),
      6: ('tutor', 'Wie schön, mit deiner Freundin! Wie war das Wetter?'),
      7: ('learner', 'Es war kalt und es hat viel geregnet.'),
      8: ('tutor', 'Oh nein! Hast du ein Fischbrötchen gegessen?'),
      9: ('learner', 'Ja! Was ist ein Fischbrötchen genau?'),
      10: ('tutor', 'Ein Brötchen mit Fisch. Typisch für Hamburg!'),
    };
    Map<String, Object?> mark(
      int seq,
      String said,
      String correct,
      String key, {
      bool placed = true,
      bool recast = true,
    }) {
      final (label, de, en) = _catalog[key]!;
      final text = lines[seq]!.$2;
      final at = text.toLowerCase().indexOf(said.toLowerCase());
      return {
        'turn_seq': seq,
        'start': placed && at >= 0 ? at : null,
        'end': placed && at >= 0 ? at + said.length : null,
        'said': said,
        'correct': correct,
        'key': key,
        'label_de': label,
        'description_de': de,
        'description_en': en,
        'tutor_corrected': recast,
      };
    }

    return {
      for (final k in [
        'id',
        'started_at',
        'minutes',
        'status',
        'title_de',
        'title_en',
        'recap_de',
        'recap_en',
      ])
        k: row[k],
      'turns': [
        for (final MapEntry(key: seq, value: (speaker, text)) in lines.entries)
          {'seq': seq, 'speaker': speaker, 'text': text},
      ],
      'marks': reviewed
          ? [
              mark(
                1,
                'Ich habe nach Hamburg gefahren',
                'Ich bin nach Hamburg gefahren',
                'tense.perfekt_auxiliary',
              ),
              // Said differently from the line: shown under it.
              mark(
                3,
                'wir haben aufgestanden',
                'wir sind aufgestanden',
                'tense.perfekt_auxiliary',
                placed: false,
                recast: false,
              ),
              mark(
                3,
                'Mit meine Freundin',
                'mit meiner Freundin',
                'case.dative_preposition',
              ),
            ]
          : [],
      'words': reviewed
          ? [
              {
                'lemma': 'Hafen',
                'article': 'der',
                'gloss': 'harbour',
                'source': 'taught',
                'turn_seq': 3,
              },
              {
                'lemma': 'Fischbrötchen',
                'article': 'das',
                'gloss': 'fish roll',
                'source': 'asked',
                'turn_seq': 9,
              },
              {
                'lemma': 'Brötchen',
                'article': 'das',
                'gloss': 'bread roll',
                'source': 'saved',
                'turn_seq': 10,
              },
            ]
          : [],
    };
  }

  /// The catalog's notebook text for the patterns the demo uses (the
  /// backend's app/brain/catalog.py).
  static const _catalog = {
    'tense.perfekt_auxiliary': (
      'Perfekt: sein oder haben?',
      'Bewegung und Veränderung mit „sein“: „Ich bin gegangen.“ Sonst mit „haben“.',
      "Perfekt with 'sein' for movement or change ('ich bin gegangen'), 'haben' otherwise",
    ),
    'case.dative_preposition': (
      'Dativ nach mit, bei, von …',
      'Nach mit, bei, von, zu, aus, nach und seit kommt der Dativ: „mit meiner Freundin“.',
      'The dative after mit, bei, von, zu, aus, nach and seit',
    ),
    'word_order.verb_final': (
      'Verb am Ende (weil, dass …)',
      'Nach weil, dass, wenn und ob steht das Verb am Ende: „…, weil ich müde bin.“',
      'After weil, dass, wenn or ob the verb goes to the end',
    ),
    'separable.prefix': (
      'Trennbare Verben',
      'Die Vorsilbe steht am Ende: „Ich rufe dich an.“',
      "A separable prefix goes to the end: 'Ich rufe dich an'",
    ),
    'gender.noun': (
      'der, die oder das?',
      'Jedes Nomen hat sein Genus: der Tisch, die Lampe, das Buch.',
      'The gender of a noun (der, die, das)',
    ),
    'word_order.verb_second': (
      'Verb an Position 2',
      'Im Hauptsatz steht das Verb an zweiter Stelle: „Gestern bin ich …“, nicht '
          '„Gestern ich bin …“.',
      "The verb comes second in a main clause: 'Gestern bin ich…', not 'Gestern ich bin…'",
    ),
  };
}
