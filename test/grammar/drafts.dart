// What waits for approval, read from the backend's checkout beside this one (its
// content/drafts, or DRAFTS, a folder): grammar cards, exercises, and since
// 2027-01-01 whole units. For the tests that hold that the app can show and ask
// them. Nothing of them is in the app, and approved they leave that folder.
import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart' show Json;

final Directory draftsFolder = Directory(
  Platform.environment['DRAFTS'] ?? '../german-tutor-backend/content/drafts',
);
final Directory draftCards = Directory('${draftsFolder.path}/grammar');
final Directory draftTopics = Directory('${draftsFolder.path}/topics');

/// The rules whose card waits.
List<String> draftRules() => _waiting(draftCards);

/// The units that wait, by their id.
List<String> draftUnits() => _waiting(draftTopics);

List<String> _waiting(Directory folder) => folder.existsSync()
    ? ([
        for (final file in folder.listSync().whereType<File>())
          if (file.path.endsWith('.json'))
            file.uri.pathSegments.last.replaceFirst('.json', ''),
      ]..sort())
    : const [];

/// The unit [id] that waits, as `GET /v1/topics/{id}` would send it.
Json draftUnit(String id) {
  final raw = jsonDecode(
    File('${draftTopics.path}/$id.json').readAsStringSync(),
  ) as Json;
  final pieces = (raw.remove('pieces') as List).cast<Json>();
  return {
    ...raw,
    'rev': 1,
    'format': 'training',
    'step_count': pieces.length,
    'questions': 0,
    'steps': [
      for (final p in pieces)
        {
          'kind': p['type'],
          ...p['data'] as Json,
          'id': p['id'],
          'type': p['type'],
          'v': p['v'],
          'rev': 1,
        },
    ],
  };
}

/// The exercises of [rule] that wait.
List<PracticeItem> draftPractice(String rule) => [
  for (final line in File(
    '${draftsFolder.path}/practice/$rule.jsonl',
  ).readAsLinesSync())
    if (jsonDecode(line) case final Json json)
      PracticeItem.maybe({
        ...json['data'] as Json,
        'id': json['external_id'],
        'type': json['type'],
        'v': json['v'],
        'rev': 1,
        'level': json['level'],
      })!,
];

/// The card of [rule] that waits, as the set `grammar.v2` would hold it, with its
/// exercises.
GrammarCard draftCard(String rule) {
  final practice = draftPractice(rule);
  final raw = jsonDecode(
    File('${draftCards.path}/$rule.json').readAsStringSync(),
  ) as Json;
  List<Json> of(String role) => [
    for (final p in (raw['pieces'] as List).cast<Json>())
      if (p['role'] == role)
        {
          ...p['data'] as Json,
          'id': p['id'],
          'type': p['type'],
          'v': p['v'],
          'rev': 1,
        },
  ];
  return GrammarCard.maybe({
    'key': raw['pattern_key'],
    // (The easiest it has exercises for: the brain's catalog says it.)
    'level': practice
        .map((item) => item.level)
        .reduce((a, b) => a.index < b.index ? a : b)
        .code,
    'title_de': 'x',
    'rule_de': raw['rule_de'],
    'rule_en': raw['rule_en'],
    'scene': of('scene').single,
    'examples': of('example'),
    'exercises': of('exercise'),
  })!.practising(practice);
}
