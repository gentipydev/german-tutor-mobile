// What an app that knows B1's course gets from a backend that has it on for the
// learner: every topic, card and step of the path there is, and with them a
// made-up B1 unit with its rule (b1_unit.json, written by the backend's
// `python -m tests.b1_unit`). Made up, so that these tests don't hang on what the
// content has; the units themselves play in every_topic_plays_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../grammar/fake_grammar.dart';
import '../topics/fake_topics.dart';
import 'fake_sound.dart';

const b1Unit = 'probe_zelt', b1Rule = 'relative.pronoun';

Json _made() =>
    jsonDecode(File('test/course/b1_unit.json').readAsStringSync()) as Json;

/// The made-up unit, numbered 1, and as many copies of it as make [many], each
/// with an id of its own ("probe_zelt_2").
List<Json> b1Units({int many = 1}) => [
  for (var n = 1; n <= many; n++)
    if (n == 1)
      (_made()['topics'] as List).single as Json
    else
      _copy((_made()['topics'] as List).single as Json, n),
];

Json _copy(Json unit, int n) {
  final copy = jsonDecode(
    jsonEncode(unit).replaceAll('"$b1Unit', '"${b1Unit}_$n'),
  ) as Json;
  (copy['course'] as Json)['unit'] = n;
  copy['title_de'] = '${unit['title_de']} ($n)';
  return copy;
}

List<String> b1UnitIds({int many = LevelCheck.coreUnits}) => [
  for (final unit in b1Units(many: many)) unit['id'] as String,
];

/// The backend with [units] of B1's course beside everything else.
class B1Topics extends FakeTopics {
  B1Topics({int units = 1, super.help}) {
    // (Not where the course has them, as a backend may send them.)
    sent.addAll(b1Units(many: units).reversed);
  }
}

/// The sets `grammar.v2` and `grammar.path` as they are sent with its rule.
Json b1Cards() => {
  'version': 'with b1',
  'cards': [
    for (final card in stagesJson()['cards'] as List) card as Json,
    for (final card in _made()['cards'] as List) card as Json,
  ],
};

Json b1Steps() {
  final json =
      jsonDecode(File('test/grammar/path.json').readAsStringSync()) as Json;
  return {
    'version': 'with b1',
    'steps': [...json['steps'] as List, ..._made()['steps'] as List],
    'exercises': {
      ...json['exercises'] as Json,
      ..._made()['exercises'] as Json,
    },
  };
}

GrammarSet b1Grammar() => GrammarSet.fromItems('with b1', [
  for (final card in b1Cards()['cards'] as List) card as Json,
]);

GrammarPath b1Path() => GrammarPath.fromJson(b1Steps());

/// The recordings there would be, of its units too.
UnitClips b1Clips({int units = 1}) => FakeUnitClips(
  texts: {
    ...fixtureClipTexts(),
    ...clipTextsOf(b1Units(many: units)),
  },
);

/// Everything a unit has, done.
Map<String, Set<Station>> b1Done(Iterable<String> ids) => {
  for (final id in ids) id: {...Station.values},
};

/// The phone has B1's cards and path (until [forgetB1]).
void rememberB1() {
  GrammarSet.current = b1Grammar();
  GrammarPath.current = b1Path();
}

void forgetB1() {
  GrammarSet.current = GrammarSet.none;
  GrammarPath.current = GrammarPath.none;
}

/// The made-up unit as the phone reads it.
TopicDetail b1Detail() =>
    TopicDetail.fromJson(detailJson(b1Unit, topics: b1Units()));
