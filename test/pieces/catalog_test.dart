// The app's copy of the piece catalog (`catalog/`): it is the backend's,
// and the registry is what it says. (The copy is written by the backend's
// `scripts/pieces_catalog.py sync`; nothing in the app changes it.)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'catalog_files.dart';

/// The backend's checkout beside this one, when it is there.
final _backend = File('../german-tutor-backend/catalog/catalog.json');

void main() {
  test('the copy is whole: its hash is that of its files', () {
    expect(catalogIndex['format'], 1);
    expect(catalogIndex['hash'], filesHash());
    for (final type in [...catalogTypes, topicComposition]) {
      expect(
        type.schema[r'$schema'],
        'http://json-schema.org/draft-07/schema#',
      );
      expect(type.meta['type'], type.type);
    }
  });

  test(
    'the copy isn\'t older than the backend\'s catalog',
    () {
      final theirs = jsonDecode(_backend.readAsStringSync()) as Json;
      expect(
        catalogIndex['hash'],
        theirs['hash'],
        reason:
            'run in the backend: uv run python scripts/pieces_catalog.py '
            'sync ../german-tutor-mobile',
      );
    },
    skip: _backend.existsSync()
        ? false
        : 'the backend\'s checkout isn\'t beside this one',
  );

  test(
    'every active type version is drawn, or said not to be with its reason',
    () {
      final active = {
        for (final type in catalogTypes)
          if (type.status != 'retired') type.name,
      };
      final drawn = {for (final piece in Pieces.all) piece.name};
      expect(drawn.intersection(Pieces.notDrawn.keys.toSet()), isEmpty);
      expect(drawn.union(Pieces.notDrawn.keys.toSet()), active);
      for (final reason in Pieces.notDrawn.values) {
        expect(
          reason.trim().length,
          greaterThan(15),
          reason: 'a reason, in a sentence',
        );
      }
    },
  );

  test('an entry says what its type\'s meta says', () {
    final optional =
        ((topicComposition.meta['pieces'] as Json)['optional'] as List).toSet();
    for (final type in catalogTypes) {
      final piece = Pieces.of(type.type, type.v);
      if (piece == null) continue;
      final meta = type.meta;
      expect(piece.station.wire, meta['station'], reason: type.name);
      expect(
        piece.count.wire,
        (meta['questions'] as Json)['count'],
        reason: type.name,
      );
      expect(piece.scored, meta['scored'], reason: type.name);
      expect(piece.says, meta['screen_reader'], reason: type.name);
      final needs = meta['needs'] as Json;
      expect(piece.needs.drawings, needs['drawings'], reason: type.name);
      expect(piece.needs.audio, needs['audio'], reason: type.name);
      // The course's types are the ones a topic may do without.
      expect(piece.ofCourse, optional.contains(type.type), reason: type.name);
      // What needs something on the phone says how it knows it is there.
      expect(
        piece.available != null,
        needs['audio'] == 'required' || type.type == 'grammar',
        reason: type.name,
      );
    }
  });
}
