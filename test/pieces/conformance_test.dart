// The catalog's conformance suite, on the app's side: every valid example
// of every type version the app draws matches its schema, parses and is
// drawn (a picture per example, light and dark); every invalid one is
// refused by its schema where it says so, and never gets past the registry
// with anything but a FormatException.
//
// The pictures are small (one pixel per point): they are there to show
// that each example draws, and what it looks like; the app's own goldens
// (test/topics/goldens/) hold the fine detail.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/pieces/piece_views.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:json_schema/json_schema.dart';

import '../course/b1_course.dart';
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import '../topics/topic_harness.dart';
import 'catalog_files.dart';

/// The topic an example stands in: its `context` (the topic's id and the
/// pieces it points at), then the example itself as the last step.
Json topicOf(CatalogType type, Json example) {
  final context = (example['context'] as Json?) ?? const {};
  return {
    'id': context['topic_id'] ?? 'example',
    'steps': [
      for (final piece in (context['pieces'] as List?) ?? const [])
        {...(piece as Json)['data'] as Json, 'kind': piece['type']},
      stepOf(type, example),
    ],
  };
}

Json stepOf(CatalogType type, Json example) => {
  ...example['data'] as Json,
  'kind': type.type,
  'type': type.type,
  'v': type.v,
};

/// [child] on a phone at one pixel per point.
Future<void> showSmall(
  WidgetTester tester,
  Widget child,
  ThemeData theme,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      debugShowCheckedModeBanner: false,
      home: AmbientWash(child: child),
    ),
  );
}

void main() {
  final schemas = {
    for (final type in [...catalogTypes, topicComposition, cardComposition])
      type.name: JsonSchema.create(type.schema),
  };

  // (The phone has every unit's recordings and cards, B1's made-up one's too.)
  setUp(() {
    useSound(clips: b1Clips());
    GrammarSet.current = GrammarSet('the phone\'s', [
      ...fixtureGrammar().cards,
      b1Grammar()[b1Rule]!,
    ]);
    addTearDown(() => GrammarSet.current = GrammarSet.none);
  });

  for (final type in catalogTypes) {
    final piece = Pieces.of(type.type, type.v);
    if (piece == null) continue; // not drawn by this app (Pieces.notDrawn)

    group(type.name, () {
      for (final (name, example) in type.examples('valid')) {
        test('valid/$name matches its schema and parses', () {
          expect(schemas[type.name]!.validate(example['data']).isValid, isTrue);
          if (!piece.isStep) {
            // A part of a grammar card: read by its entry's own parser.
            expect(
              Pieces.part<Object>(stepOf(type, example), type: type.type),
              isNotNull,
            );
            return;
          }
          final topic = topicOf(type, example);
          // (A topic shows its own kinds, never a grammar card's.)
          expect(Pieces.shows(stepOf(type, example), topic), !piece.onCards);
          final step = Pieces.parse(stepOf(type, example), topic);
          expect(piece.holds(step), isTrue);
          expect(step.questions > 0, piece.scored);
        });

        for (final (look, theme) in [
          ('light', AppTheme.light),
          ('dark', AppTheme.dark),
        ]) {
          testWidgets('valid/$name is drawn, $look', (tester) async {
            final level = example['level'];
            final help = level == 'A0' || level == 'A1';
            final Widget drawn;
            if (piece.isStep) {
              final topic = topicOf(type, example);
              drawn = PieceViews.build(
                PieceScene(
                  step: Pieces.parse(stepOf(type, example), topic),
                  help: help,
                  seed: 7,
                  cues: StepRecorder().cues,
                  topic: topic['id'] as String,
                  tutor: 'emma',
                  onAnswer: (_, _) {},
                  onDone: () {},
                ),
              );
            } else {
              drawn = Padding(
                padding: const EdgeInsets.all(24),
                // (In a column, as its card holds it: at its own height.)
                child: Column(
                  children: [
                    PieceViews.part(
                      type.type,
                      Pieces.part<Object>(
                        stepOf(type, example),
                        type: type.type,
                      ),
                      PartScene(help: help),
                      v: type.v,
                    ),
                  ],
                ),
              );
            }
            await showSmall(tester, page(drawn), theme);
            // (A topic's words find their groups first.)
            await (piece.isStep &&
                    const {'words', 'expressions'}.contains(type.type)
                ? wordsLand(tester)
                : frames(tester, 2500));
            expect(tester.takeException(), isNull);
            await expectLater(
              find.byType(AmbientWash),
              matchesGoldenFile(
                'goldens/${type.type}_v${type.v}_${name}_$look.png',
              ),
            );
            // Let what still plays or waits come to its end.
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 1000);
          });
        }
      }

      for (final (name, example) in type.examples('invalid')) {
        test('invalid/$name is refused or left out', () {
          final error = example['error'] as Json;
          if (error['by'] == 'schema') {
            expect(
              schemas[type.name]!.validate(example['data']).isValid,
              isFalse,
              reason: 'its schema refuses it',
            );
          }
          // Whatever it is, the registry answers with a step or says no:
          // nothing else is thrown.
          final topic = topicOf(type, example);
          try {
            if (piece.onCards) {
              Pieces.parse(stepOf(type, example));
            } else if (piece.isStep) {
              TopicStep.maybe(stepOf(type, example), topic);
            } else {
              Pieces.part<Object>(stepOf(type, example), type: type.type);
            }
          } on FormatException {
            // Left out, as an incomplete step always was.
          }
        });
      }
    });
  }

  group('topic@1', () {
    for (final (name, example) in topicComposition.examples('valid')) {
      test('valid/$name: its fields match the schema and it parses whole', () {
        final fields = example['data'] as Json;
        expect(schemas['topic@1']!.validate(fields).isValid, isTrue);
        final detail = TopicDetail.fromJson({
          ...fields,
          'format': fields['format'] ?? 'training',
          'step_count': 0,
          'questions': 0,
          'steps': [
            for (final piece in example['pieces'] as List)
              {...(piece as Json)['data'] as Json, 'kind': piece['type']},
          ],
        });
        expect(detail.steps, hasLength((example['pieces'] as List).length));
      });
    }

    for (final (name, example) in topicComposition.examples('invalid')) {
      test('invalid/$name: a schema error is one for the app too', () {
        final error = example['error'] as Json;
        if (error['by'] == 'schema') {
          expect(
            schemas['topic@1']!.validate(example['data']).isValid,
            isFalse,
          );
        }
      });
    }
  });

  group('grammar_card@1', () {
    Json served(Json example) => {
      'key': (example['data'] as Json)['pattern_key'],
      'level': example['level'],
      'title_de': 'Karte',
      'rule_de': (example['data'] as Json)['rule_de'],
      'rule_en': (example['data'] as Json)['rule_en'],
      'examples': [
        for (final piece in (example['pieces'] as List).cast<Json>())
          if (piece['role'] == 'example')
            {...piece['data'] as Json, 'type': piece['type'], 'v': 1},
      ],
      'exercises': [
        for (final piece in (example['pieces'] as List).cast<Json>())
          if (piece['role'] == 'exercise')
            {
              ...piece['data'] as Json,
              'kind': piece['type'],
              'type': piece['type'],
              'v': 1,
            },
      ],
    };

    for (final (name, example) in cardComposition.examples('valid')) {
      test('valid/$name: its fields match the schema and it parses whole', () {
        expect(
          schemas['grammar_card@1']!.validate(example['data']).isValid,
          isTrue,
        );
        final card = GrammarCard.maybe(served(example));
        expect(card, isNotNull);
        expect(card!.examples, hasLength(2));
        expect(card.exercises.length, inInclusiveRange(3, 4));
      });
    }

    for (final (name, example) in cardComposition.examples('invalid')) {
      test('invalid/$name: a schema error is one for the app too', () {
        final error = example['error'] as Json;
        if (error['by'] == 'schema') {
          expect(
            schemas['grammar_card@1']!.validate(example['data']).isValid,
            isFalse,
          );
        }
        // Whatever it is: a card, or none; never an exception.
        GrammarCard.maybe(served(example));
      });
    }
  });
}
