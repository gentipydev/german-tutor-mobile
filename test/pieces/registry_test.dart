// The piece registry (lib/pieces/, the piece catalog, 2026-12-18): what the
// app says it draws, how a step finds its parser and its widget, and what
// it keeps of the piece a step came from.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/pieces/piece_source_line.dart';
import 'package:german_tutor_mobile/pieces/piece_views.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import '../topics/topic_harness.dart';

const _gap = {
  'sentence': 'Ich ___ aus Berlin.',
  'options': ['komme', 'kommst', 'kommt'],
  'en': 'I come from Berlin.',
};

List<Json> _topics(String path) => [
  for (final t
      in (jsonDecode(File(path).readAsStringSync()) as Json)['topics'] as List)
    t as Json,
];

void main() {
  test('every type version drawn has its parser and its widget', () {
    final names = [for (final piece in Pieces.all) piece.name];
    expect(names.toSet().length, names.length, reason: 'each once');
    // A step of a topic, or an exercise of a grammar card, has a page; what
    // else a grammar card is made of its own widget.
    expect(PieceViews.all.keys.toSet(), {
      for (final p in Pieces.all)
        if (p.isStep) p.name,
    });
    expect(PieceViews.parts.keys.toSet(), {
      for (final p in Pieces.all)
        if (!p.isStep) p.name,
    });
    expect(PieceViews.parts.keys, ['grammar.example@1', 'grammar.scene@1']);
    expect(Pieces.all, hasLength(20));
    expect(Pieces.all.every((p) => p.v == 1), isTrue);
    // What can be asked on a page of its own (a grammar card, the review).
    expect(PieceViews.single.keys.toSet(), {
      'gap@1',
      'build@1',
      'article@1',
      'choice@1',
      'hear_pick@1',
      'hear_build@1',
      'hear_word@1',
      'grammar.sort@1',
      'grammar.endings@1',
      'grammar.change@1',
    });
    // What a card's practice can be of: each has a page of its own, and asks
    // one thing.
    expect(Pieces.exercises, {
      'gap',
      'build',
      'article',
      'choice',
      'grammar.sort',
      'grammar.endings',
      'grammar.change',
    });
    for (final type in Pieces.exercises) {
      expect(PieceViews.single, contains('$type@1'));
    }
  });

  test('X-Pieces lists them, sorted, as type@v, and that the app follows the '
      'grammar path', () {
    expect(Pieces.headerName, 'X-Pieces');
    expect(
      Pieces.header,
      'argue@1,article@1,build@1,choice@1,dialogue@1,expressions@1,gap@1,'
      'grammar.change@1,grammar.endings@1,grammar.example@1,grammar.scene@1,'
      'grammar.sort@1,grammar@1,grammar_path@1,hear_build@1,hear_pick@1,'
      'hear_word@1,'
      'listen@1,match@1,reading@1,words@1',
    );
  });

  test('the kinds shown, the course\'s, and the stations come from it', () {
    expect(TopicStep.shown, Pieces.types);
    expect(TopicStep.ofCourse, {
      'listen',
      'hear_pick',
      'hear_build',
      'hear_word',
      'grammar',
    });
    // (A card's example is no step, and its own exercises are no topic's:
    // they are no kinds a topic shows.)
    expect(TopicStep.shown, hasLength(15));
    expect(TopicStep.shows('grammar.example'), isFalse);
    expect(TopicStep.shows('grammar.sort'), isFalse);
    expect(
      TopicStep.maybe({
        'kind': 'grammar.sort',
        'prompt': 'der oder die?',
        'en': 'der or die?',
        'columns': [
          {'de': 'der'},
          {'de': 'die'},
        ],
        'items': [
          for (final (i, w) in ['Tag', 'Uhr', 'Tee', 'Tür'].indexed)
            {'de': w, 'column': i % 2},
        ],
      }),
      isNull,
    );
    for (final piece in Pieces.all) {
      expect(Station.ofKind(piece.type), piece.station, reason: piece.name);
      expect(piece.scored, piece.count != PieceCount.none);
    }
    expect(Station.ofKind('essay'), isNull);
    expect(Pieces.of('gap')?.station, Station.exercises);
  });

  group('a step finds its entry', () {
    test('by its kind alone (content from before the catalog)', () {
      final step = TopicStep.fromJson({'kind': 'gap', ..._gap});
      expect(step, isA<GapStep>());
      expect(Pieces.ofStep(step).name, 'gap@1');
      expect(TopicDetail.kindOf(step), 'gap');
    });

    test('by its type and version (the piece catalog)', () {
      final json = {
        'kind': 'gap',
        'type': 'gap',
        'v': 1,
        'id': 'x.gap.1',
        'rev': 3,
        ..._gap,
      };
      expect(TopicStep.fromJson(json), isA<GapStep>());
      expect(Pieces.ofJson(json)?.name, 'gap@1');
    });

    test('a version it doesn\'t draw is left out, never shown wrongly', () {
      final json = {'kind': 'gap', 'type': 'gap', 'v': 2, ..._gap};
      expect(Pieces.ofJson(json), isNull);
      expect(TopicStep.maybe(json), isNull);
      expect(() => TopicStep.fromJson(json), throwsFormatException);
      expect(TopicStep.maybe({'kind': 'crossword'}), isNull);
      expect(TopicStep.maybe({'type': 'gap', 'v': '1', ..._gap}), isNull);
    });

    test('every parsed step of every topic has exactly one entry', () {
      useSound();
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      var steps = 0;
      for (final topic in _topics('test/topics/topics.json')) {
        for (final step in TopicDetail.fromJson(topic).steps) {
          steps++;
          expect(Pieces.all.where((p) => p.holds(step)), hasLength(1));
          expect(Pieces.ofStep(step).scored, step.questions > 0);
        }
      }
      expect(steps, 281);
    });
  });

  group('what the app keeps of a step\'s piece', () {
    test('its id, type, version and rev; the topic\'s rev', () {
      useSound();
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      final json = _topics('test/pieces/topics.json').first;
      final detail = TopicDetail.fromJson(json);
      expect(detail.topic.rev, 1);
      expect(detail.pieces, hasLength(detail.steps.length));
      expect(
        detail.pieceOf(0),
        const PieceInfo(id: 'hallo.words.1', type: 'words', v: 1, rev: 1),
      );
      expect(detail.pieceOf(0)!.key, 'hallo.words.1@1');
      expect(detail.pieceOf(99), isNull);
      for (var i = 0; i < detail.steps.length; i++) {
        expect(detail.pieceOf(i)!.type, TopicDetail.kindOf(detail.steps[i]));
      }
      // Outside the course its classic steps alone, each still with its piece.
      final outside = detail.outsideCourse();
      expect(outside.pieces, hasLength(outside.steps.length));
      expect(
        [for (final p in outside.pieces) p!.type],
        [for (final s in outside.steps) TopicDetail.kindOf(s)],
      );
      expect(detail.withSaved({'Name'}).pieces, detail.pieces);
      expect(detail.withTopic(detail.topic).pieces, detail.pieces);
    });

    test('content that names no piece has none', () {
      useSound();
      final detail = TopicDetail.fromJson(
        _topics('test/topics/topics.json').first,
      );
      expect(detail.pieces.every((p) => p == null), isTrue);
      expect(detail.pieceOf(0), isNull);
      expect(detail.topic.rev, isNull);
    });

    test('both fixtures give the same steps', () {
      useSound();
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      final plain = _topics('test/topics/topics.json');
      final pieces = _topics('test/pieces/topics.json');
      expect(pieces, hasLength(plain.length));
      for (var i = 0; i < plain.length; i++) {
        final a = TopicDetail.fromJson(plain[i]),
            b = TopicDetail.fromJson(pieces[i]);
        expect(b.topic.id, a.topic.id);
        expect(b.questions, a.questions);
        expect(
          [for (final s in b.steps) TopicDetail.kindOf(s)],
          [for (final s in a.steps) TopicDetail.kindOf(s)],
        );
      }
    });

    test('its source, where the licence asks for it', () {
      final info = PieceInfo.maybe({
        'id': 'i.b.gap.1',
        'type': 'gap',
        'v': 1,
        'rev': 2,
        'source': {'attribution': 'CK on Tatoeba', 'licence': 'CC-BY-2.0-FR'},
      });
      expect(info!.source, (
        attribution: 'CK on Tatoeba',
        licence: 'CC-BY-2.0-FR',
      ));
      expect(PieceInfo.maybe({'id': 'x', 'type': 'gap', 'v': 1}), isNull);
      expect(
        PieceInfo.maybe({'id': 'x', 'type': 'gap', 'v': 1, 'rev': 1})!.source,
        isNull,
      );
    });
  });

  testWidgets('"Quelle" names a piece\'s source under its page', (
    tester,
  ) async {
    await show(
      tester,
      const Center(
        child: PieceSourceLine(
          source: (
            attribution: 'CK on Tatoeba (https://tatoeba.org)',
            licence: 'CC-BY-2.0-FR',
          ),
        ),
      ),
    );
    expect(
      find.text('Quelle: CK on Tatoeba (https://tatoeba.org) · CC-BY-2.0-FR'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('in fewer words under every exercise of a card', () {
    String short(String attribution, String licence) => PieceSourceLine(
      source: (attribution: attribution, licence: licence),
      short: true,
    ).text;
    expect(
      short(
        'Tatoeba (tatoeba.org): maaster, rul · Wiktionary '
            '(de.wiktionary.org, en.wiktionary.org)',
        'CC-BY-SA-4.0',
      ),
      'Quelle: tatoeba.org: maaster, rul · de.wiktionary.org · CC\u00A0BY-SA\u00A04.0',
    );
    expect(
      short('Tatoeba (tatoeba.org): CK', 'CC-BY-2.0-FR'),
      'Quelle: tatoeba.org: CK · CC\u00A0BY\u00A02.0\u00A0FR',
    );
    expect(short('Somebody', 'CC0-1.0'), 'Quelle: Somebody · CC0\u00A01.0');
  });

  test('every request tells the backend what the app draws', () async {
    final requests = <http.Request>[];
    final api = ApiClient(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          '{}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      baseUrl: 'http://localhost:8000/',
      accessToken: () async => 'tok',
    );
    await api.get('/v1/content/manifest');
    await api.send(
      'POST',
      '/v1/topics/hallo/stations',
      body: {'station': 'words'},
    );
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.headers['X-Pieces'], Pieces.header);
    }
  });
}
