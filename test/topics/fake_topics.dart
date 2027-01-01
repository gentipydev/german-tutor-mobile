import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// What the backend sends: every topic as `GET /v1/topics/{id}` answers
/// (`test/topics/topics.json`, written from the backend's response models
/// by its scripts/topics_app_data.py), with the learner's own fields added.
List<Json> _topics() => [
  for (final t
      in (jsonDecode(File('test/topics/topics.json').readAsStringSync())
              as Json)['topics']
          as List)
    t as Json,
];

/// How many topics each level has.
const topicsPerLevel = {
  'A0': 8,
  'A1': 8,
  'A2': 8,
  'B1': 8,
  'B2': 8,
  'C1': 8,
  'C2': 8,
};

/// Every topic of the fixture, in order.
List<String> get fixtureIds => [for (final t in _topics()) t['id'] as String];

/// The fixture's topics of [level] ("A1"), in their order.
List<Json> topicsAt(String level) => [
  for (final t in _topics())
    if (t['level'] == level) t,
];

/// Every topic (its steps too, as the phone's copy of the content has them:
/// the list reads each topic's stations from them), with [help], results
/// and the stations done as asked; or [topics], where a test sends others.
Json listJson({
  bool help = false,
  Map<String, Json> progress = const {},
  Map<String, Set<Station>> stations = const {},
  List<Json>? topics,
}) => {
  'help': help,
  'topics': [
    for (final t in topics ?? _topics())
      {
        ...t,
        'progress': progress[t['id']],
        'stations': {
          for (final s in stations[t['id']] ?? const <Station>{})
            s.wire: '2026-12-15T10:00:00+00:00',
        },
      },
  ],
};

Json detailJson(
  String id, {
  bool help = false,
  List<String> saved = const [],
  Set<Station> stations = const {},
  List<Json>? topics,
}) => {
  ...(topics ?? _topics()).firstWhere((t) => t['id'] == id),
  'help': help,
  'saved': saved,
  'progress': null,
  'stations': {for (final s in stations) s.wire: '2026-12-15T10:00:00+00:00'},
};

Json progressJson(int best, int last, {int total = 14, int times = 1}) => {
  'best_correct': best,
  'best_total': total,
  'last_correct': last,
  'last_total': total,
  'times_done': times,
  'first_done_at': '2026-12-15T10:00:00+00:00',
  'last_done_at': '2026-12-15T10:00:00+00:00',
};

/// Stands in for the backend: the fixtures, the results sent, the words
/// kept; it can fail on request and answer late.
class FakeTopics implements TopicSource {
  FakeTopics({this.help = false, this.delay = Duration.zero});

  final bool help;
  Duration delay;

  /// The topics it sends, in their order.
  late final List<Json> sent = _topics();
  final Map<String, Json> progress = {};
  final Set<String> kept = {};
  final List<(String, int, int)> finished = [];

  /// The stations done, by topic, and each report as it came.
  final Map<String, Set<Station>> stations = {};
  final List<(String, Station)> stationsSent = [];
  int listReads = 0;
  final Map<String, int> topicReads = {};
  ApiException? failing, failingFinish, failingTopic;
  ApiException? failingStation;
  bool closed = false;

  Future<T> _answer<T>(T Function() value, [ApiException? failure]) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (failure != null) throw failure;
    return value();
  }

  @override
  Future<TopicList> topics() {
    listReads++;
    return _answer(
      () => TopicList.fromJson(
        listJson(
          help: help,
          progress: progress,
          stations: stations,
          topics: sent,
        ),
      ),
      failing,
    );
  }

  @override
  Future<TopicDetail> topic(String id) {
    topicReads[id] = (topicReads[id] ?? 0) + 1;
    return _answer(() {
      final json = detailJson(
        id,
        help: help,
        saved: [
          for (final k in kept)
            if (k.startsWith('$id/')) k.substring(id.length + 1),
        ],
        stations: stations[id] ?? const {},
        topics: sent,
      );
      json['progress'] = progress[id];
      return TopicDetail.fromJson(json);
    }, failing ?? failingTopic);
  }

  @override
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  }) => _answer(() {
    finished.add((id, correct, total));
    final old = progress[id];
    final oldBest = old == null ? -1 : old['best_correct'] as int;
    final best = correct > oldBest ? correct : oldBest;
    progress[id] = progressJson(
      best,
      correct,
      times: old == null ? 1 : (old['times_done'] as int) + 1,
    );
    return FinishResult.fromJson({
      'progress': progress[id],
      'improved': old != null && correct > oldBest,
      'first': old == null,
    });
  }, failing ?? failingFinish);

  @override
  Future<void> stationDone(String id, Station station, DateTime at) =>
      _answer(() {
        stationsSent.add((id, station));
        (stations[id] ??= {}).add(station);
      }, failing ?? failingStation);

  @override
  void close() => closed = true;
}

/// A small preparation for a conversation (B1): every step kind of the
/// format, each at its least, as the backend's `tests/prepared_topic.py`.
Json preparedJson({String id = 'probe_debate', String level = 'B1'}) => {
  'id': id,
  'level': level,
  'format': 'prepare',
  'title_de': 'Homeoffice oder Büro?',
  'title_en': 'Home or office?',
  'blurb_de': 'Zwei Seiten einer Frage',
  'blurb_en': 'Two sides of a question',
  'drawing': 'homeoffice',
  'minutes': 6,
  'step_count': 5,
  'questions': 2 + 1 + 1 + 5,
  'steps': [
    {
      'kind': 'reading',
      'title': 'Zu Hause arbeiten',
      'text':
          'Viele Menschen arbeiten heute zu Hause.\n\nAndere fahren lieber '
          'jeden Tag ins Büro.',
      'questions': [
        {
          'question': 'Wo arbeiten viele?',
          'options': ['Zu Hause.', 'Im Park.', 'Im Zug.'],
        },
        {
          'question': 'Wohin fahren andere?',
          'options': ['Ins Büro.', 'Ans Meer.', 'Nach Hause.'],
        },
      ],
    },
    {
      'kind': 'expressions',
      'items': [
        {
          'de': 'eine Entscheidung treffen',
          'en': 'to make a decision',
          'example': 'Wir müssen bald eine Entscheidung treffen.',
        },
        for (var i = 0; i < 5; i++)
          {
            'de': 'Ausdruck $i',
            'en': 'expression $i',
            'example': 'Ausdruck $i hier.',
          },
      ],
    },
    {
      'kind': 'gap',
      'skill': 'connector',
      'sentence': 'Ich arbeite gern zu Hause, ___ es ruhig ist.',
      'options': ['weil', 'deshalb', 'aber'],
      'note': 'Nach „weil“ steht das Verb am Ende.',
    },
    {
      'kind': 'choice',
      'skill': 'register',
      'prompt': 'Welcher Satz ist formell?',
      'sentence': 'Kannst du mir helfen?',
      'options': [
        'Könnten Sie mir bitte helfen?',
        'Hilf mir mal!',
        'Kannst du mir mal helfen?',
      ],
      'note': 'Formell: Sie und der Konjunktiv.',
    },
    {
      'kind': 'argue',
      'question': 'Homeoffice oder Büro?',
      'points': [
        for (final id in ['a', 'b', 'c', 'd', 'e', 'f'])
          {'id': id, 'de': 'Man hat $id.', 'after': 'hat man $id.'},
      ],
      'sides': [
        {
          'view': 'Für das Homeoffice',
          'points': ['a', 'b', 'c'],
          'conclusion': 'c',
          'connectors': ['Erstens', 'Außerdem', 'Deshalb'],
        },
        {
          'view': 'Für das Büro',
          'points': ['d', 'e', 'f'],
          'conclusion': 'f',
          'connectors': ['Zunächst', 'Außerdem', 'Darum'],
        },
      ],
    },
  ],
};

/// Every level's topics ([topicsPerLevel]), A0 to C2: the fixture's own
/// where it has them, else copies of a training (A0–A2) or of [preparedJson] (B1–C2)
/// under ids and titles of their own. For the page's levels, whatever the
/// content.
class LevelTopics extends FakeTopics {
  LevelTopics({super.help});

  static const levels = ['A0', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

  /// Every topic as `GET /v1/topics/{id}` answers, in order.
  static final List<Json> all = () {
    final base = _topics();
    final out = <Json>[];
    for (final level in levels) {
      final own = [
        for (final t in base)
          if (t['level'] == level) t,
      ];
      out.addAll(own);
      for (var i = own.length; i < topicsPerLevel[level]!; i++) {
        final prepare = const {'B1', 'B2', 'C1', 'C2'}.contains(level);
        final copy = prepare
            ? preparedJson(id: '${level.toLowerCase()}_t$i', level: level)
            : {
                ...base.first,
                'id': '${level.toLowerCase()}_t$i',
                'level': level,
              };
        copy['title_de'] = 'Thema $level ${i + 1}';
        copy['title_en'] = 'Topic $level ${i + 1}';
        out.add(copy);
      }
    }
    return out;
  }();

  @override
  Future<TopicList> topics() async {
    listReads++;
    return TopicList.fromJson({
      'help': help,
      'topics': [
        for (final t in all)
          {...t, 'progress': progress[t['id']]}..remove('steps'),
      ],
    });
  }

  @override
  Future<TopicDetail> topic(String id) async {
    topicReads[id] = (topicReads[id] ?? 0) + 1;
    final json = {
      ...all.firstWhere((t) => t['id'] == id),
      'help': help,
      'saved': <String>[],
      'progress': progress[id],
    };
    return TopicDetail.fromJson(json);
  }
}
