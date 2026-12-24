// The catalog's own examples of Wohin oder wo? (`grammar.place`), for the tests
// that ask them.
import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// The rule they practise.
const placeRule = 'case.two_way_preposition';

/// The catalog's valid examples of the type, by their file's name.
Map<String, Json> placeExamples() => {
  for (final file
      in Directory('catalog/types/grammar.place/v1/examples/valid')
          .listSync()
          .whereType<File>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
    file.uri.pathSegments.last.replaceFirst('.json', ''): {
      ...(jsonDecode(file.readAsStringSync()) as Json)['data'] as Json,
      'type': 'grammar.place',
    },
};

PlaceStep placeStep(String name) =>
    Pieces.parse(placeExamples()[name]!) as PlaceStep;

/// One of them as an exercise of a card's practice.
PracticeItem placeItem(String name, {String level = 'A2'}) =>
    PracticeItem.maybe({
      ...placeExamples()[name]!,
      'id': 'i.test.$name',
      'v': 1,
      'rev': 1,
      'level': level,
    })!;
