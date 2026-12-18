// The pieces gallery (lib/main_pieces_gallery.dart): a developer's page
// that shows the catalog's examples through the registry, and previews a
// pasted piece with the backend's report. Not part of a release build.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/pieces/gallery/gallery_catalog.g.dart';
import 'package:german_tutor_mobile/pieces/gallery/pieces_gallery.dart';
import 'package:german_tutor_mobile/pieces/piece_source_line.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';

import '../../tool/pieces_gallery_data.dart' as tool;
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import '../topics/topic_harness.dart';
import 'catalog_files.dart';

final Json _catalog = jsonDecode(galleryCatalogJson) as Json;
List<Json> get _types => (_catalog['types'] as List).cast<Json>();
Json _type(String name) => _types.firstWhere((t) => t['type'] == name);

const _gap = {
  'sentence': 'Ich ___ aus Berlin.',
  'options': ['komme', 'kommst', 'kommt'],
  'en': 'I come from Berlin.',
};

/// Every Dart file [entry] reaches through its relative imports.
Set<String> _reached(String entry) {
  final seen = <String>{};
  void visit(String path) {
    if (!seen.add(path)) return;
    final file = File(path);
    if (!file.existsSync()) return;
    for (final match in RegExp(
      r'''^(?:import|export|part)\s+'([^':]+\.dart)';''',
      multiLine: true,
    ).allMatches(file.readAsStringSync())) {
      visit(file.parent.uri.resolve(match[1]!).toFilePath());
    }
  }

  visit(File(entry).absolute.path);
  return seen;
}

void main() {
  setUp(() {
    useSound();
    GrammarSet.current = fixtureGrammar();
    addTearDown(() => GrammarSet.current = GrammarSet.none);
  });

  test(
    'its examples are the catalog\'s (the generated file is up to date)',
    () {
      expect(
        File(tool.output).readAsStringSync(),
        tool.galleryCatalogSource(),
        reason: 'run: dart run tool/pieces_gallery_data.dart',
      );
      expect(_catalog['hash'], catalogIndex['hash']);
      expect(_types, hasLength(catalogTypes.length));
      for (final type in catalogTypes) {
        final mine = _type(type.type);
        expect(mine['valid'], hasLength(type.examples('valid').length));
        expect(mine['invalid'], hasLength(type.examples('invalid').length));
      }
    },
  );

  test('a release build holds neither the gallery nor the examples', () {
    final app = _reached('lib/main.dart');
    expect(app.length, greaterThan(100));
    expect(app.where((p) => p.contains('/pieces/gallery/')), isEmpty);
    expect(app.where((p) => p.endsWith('main_pieces_gallery.dart')), isEmpty);
    // And the gallery's own entry point reaches both, and the registry.
    final gallery = _reached('lib/main_pieces_gallery.dart');
    expect(
      gallery.where((p) => p.endsWith('gallery_catalog.g.dart')),
      hasLength(1),
    );
    expect(
      gallery.where((p) => p.endsWith('pieces/pieces.dart')),
      hasLength(1),
    );
    // The catalog's files are no asset of the app either.
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('- catalog/')),
    );
  });

  testWidgets('the page opens on the first type and draws its first example', (
    tester,
  ) async {
    await show(tester, PiecesGallery(catalog: _catalog));
    await frames(tester, 1200);
    expect(tester.takeException(), isNull);
    expect(find.byType(PieceStage), findsOneWidget);
    expect(find.text('valid 1'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Reduce motion'), findsOneWidget);
    expect(find.text('Large text'), findsOneWidget);
    // What the type is, from its meta.
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await frames(tester, 600);
    expect(find.textContaining('Screen reader'), findsOneWidget);
    expect(find.textContaining('This example\'s data'), findsOneWidget);
  });

  for (final look in const [
    GalleryLook(),
    GalleryLook(dark: true),
    GalleryLook(reduceMotion: true),
    GalleryLook(largeText: true),
    GalleryLook(dark: true, reduceMotion: true, largeText: true, help: false),
  ]) {
    testWidgets('a gap as a learner sees it: dark ${look.dark}, reduce motion '
        '${look.reduceMotion}, large ${look.largeText}', (tester) async {
      final gap = _type('gap');
      await show(
        tester,
        PieceStage(
          type: 'gap',
          v: 1,
          example: (gap['valid'] as List).first as Json,
          look: look,
        ),
      );
      await frames(tester, 1200);
      expect(tester.takeException(), isNull);
      final context = tester.element(find.byType(ExerciseStepView));
      expect(
        Theme.of(context).brightness,
        look.dark ? Brightness.dark : Brightness.light,
      );
      expect(MediaQuery.disableAnimationsOf(context), look.reduceMotion);
      expect(
        MediaQuery.textScalerOf(context).scale(10),
        look.largeText ? 14 : 10,
      );
    });
  }

  testWidgets(
    'every example of every type goes on the stage without an error',
    (tester) async {
      var shown = 0;
      for (final type in _types) {
        for (final kind in ['valid', 'invalid']) {
          for (final example in (type[kind] as List).cast<Json>()) {
            await show(
              tester,
              PieceStage(
                key: ValueKey('${type['type']}/$kind/${example['name']}'),
                type: type['type'] as String,
                v: type['v'] as int,
                example: example,
                // English help as the app gives it: to A0 and A1 only.
                look: GalleryLook(
                  reduceMotion: true,
                  help: example['level'] == 'A0' || example['level'] == 'A1',
                ),
              ),
              theme: AppTheme.light,
            );
            await frames(tester, 300);
            expect(
              tester.takeException(),
              isNull,
              reason: '${type['type']}/$kind/${example['name']}',
            );
            shown++;
          }
        }
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 600);
      }
      expect(shown, greaterThan(140));
    },
  );

  testWidgets('a type the app doesn\'t draw, and data it can\'t read, say so', (
    tester,
  ) async {
    await show(
      tester,
      const PieceStage(
        type: 'crossword',
        v: 1,
        example: {'data': {}},
        look: GalleryLook(),
      ),
    );
    expect(find.text('Not drawn by this app'), findsOneWidget);
    await show(
      tester,
      const PieceStage(
        key: Key('b'),
        type: 'gap',
        v: 1,
        example: {
          'data': {'options': <String>[]},
        },
        look: GalleryLook(),
      ),
    );
    expect(find.text('Left out'), findsOneWidget);
    expect(Pieces.of('crossword'), isNull);
  });

  group('the preview', () {
    test('reads a piece, an old step, bare data, or an id', () {
      expect(PiecePreview.read('m.gap.3f9a1c2e07', type: 'gap'), {
        'id': 'm.gap.3f9a1c2e07',
      });
      expect(
        PiecePreview.read(
          jsonEncode({'type': 'build', 'data': _gap}),
          type: 'gap',
        ),
        {'type': 'build', 'v': 1, 'data': _gap},
      );
      expect(
        PiecePreview.read(jsonEncode({'kind': 'gap', ..._gap}), type: 'build'),
        {'type': 'gap', 'v': 1, 'data': _gap},
      );
      expect(PiecePreview.read(jsonEncode(_gap), type: 'gap'), {
        'type': 'gap',
        'v': 1,
        'data': _gap,
      });
      expect(PiecePreview.read('{not json', type: 'gap'), isNull);
      expect(PiecePreview.read('[1, 2]', type: 'gap'), isNull);
    });

    Future<void> open(WidgetTester tester, {PieceValidator? validate}) async {
      await show(
        tester,
        PiecePreview(
          types: _types,
          look: const GalleryLook(),
          validate: validate,
        ),
      );
    }

    testWidgets('a pasted piece is drawn, with the backend\'s report', (
      tester,
    ) async {
      final asked = <Json>[];
      await open(
        tester,
        validate: (request) async {
          asked.add(request);
          return {
            'report': {
              'ok': false,
              'errors': [
                {
                  'rule': 'one_gap',
                  'path': 'sentence',
                  'message':
                      'The sentence has exactly one gap (___). (it has 2)',
                },
              ],
              'warnings': <Json>[],
            },
          };
        },
      );
      await tester.enterText(
        find.byKey(const Key('preview-text')),
        jsonEncode({
          'type': 'gap',
          'data': {..._gap, 'sentence': 'Ich ___ aus ___.'},
          'level': 'A1',
          'source': {'attribution': 'CK on Tatoeba', 'licence': 'CC-BY-2.0-FR'},
        }),
      );
      await tester.tap(find.text('Show'));
      await frames(tester, 800);
      expect(find.byType(ExerciseStepView), findsOneWidget);
      expect(find.byType(PieceSourceLine), findsOneWidget);
      expect(asked, isEmpty);
      await tester.tap(find.text('Show and check'));
      await frames(tester, 800);
      expect(asked.single, {
        'type': 'gap',
        'v': 1,
        'data': {..._gap, 'sentence': 'Ich ___ aus ___.'},
        'level': 'A1',
      });
      expect(
        find.text('The check refuses it: it would not be served.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Error at sentence: The sentence has exactly one gap (___). (it has 2)',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a draft\'s id brings the piece and its report from the backend',
      (tester) async {
        await open(
          tester,
          validate: (request) async {
            expect(request, {'id': 'm.gap.3f9a1c2e07'});
            return {
              'id': 'm.gap.3f9a1c2e07',
              'type': 'gap',
              'v': 1,
              'data': _gap,
              'level': 'A1',
              'topic_id': null,
              'status': 'draft',
              'report': {
                'ok': true,
                'errors': <Json>[],
                'warnings': [
                  {
                    'rule': 'spelling',
                    'path': 'sentence',
                    'message': 'Words the list doesn\'t know.',
                  },
                ],
              },
            };
          },
        );
        await tester.enterText(
          find.byKey(const Key('preview-text')),
          'm.gap.3f9a1c2e07',
        );
        await tester.tap(find.text('Show'));
        await frames(tester, 800);
        expect(find.byType(ExerciseStepView), findsOneWidget);
        expect(find.text('The check passes, with warnings.'), findsOneWidget);
        expect(find.textContaining('Warning at sentence'), findsOneWidget);
      },
    );

    testWidgets('the real backend\'s answer for a draft (taken from a run of '
        'POST /v1/admin/pieces/validate on 2026-12-18) is drawn and reported', (
      tester,
    ) async {
      const answer =
          r'''{"id":"m.gap.b385c6d98f","type":"gap","v":1,"data":{"en":"We are going to the cinema today.","options":["gehen","geht","gehst"],"sentence":"Wir ___ heute ins Kino."},"level":"A1","topic_id":null,"status":"draft","report":{"ok":true,"errors":[],"warnings":[],"checked":true,"by":"backend","catalog":"fc490f26edb33630","checks":"37244c51"}}''';
      await open(tester, validate: (_) async => jsonDecode(answer) as Json);
      await tester.enterText(
        find.byKey(const Key('preview-text')),
        'm.gap.b385c6d98f',
      );
      await tester.tap(find.text('Show'));
      await frames(tester, 800);
      expect(find.byType(ExerciseStepView), findsOneWidget);
      expect(find.text('The check passes.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'what isn\'t JSON, and a backend that can\'t be asked, are said',
      (tester) async {
        await open(tester, validate: (_) async => throw StateError('403'));
        await tester.enterText(find.byKey(const Key('preview-text')), '{oops');
        await tester.tap(find.text('Show'));
        await tester.pump();
        expect(find.text('Not JSON, and not a piece\'s id.'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('preview-text')),
          jsonEncode({'type': 'gap', 'data': _gap}),
        );
        await tester.tap(find.text('Show and check'));
        await frames(tester, 800);
        expect(
          find.textContaining('It needs a signed-in admin'),
          findsOneWidget,
        );
        expect(
          find.byType(ExerciseStepView),
          findsOneWidget,
        ); // drawn all the same
      },
    );

    testWidgets('"Template" puts the type\'s template in', (tester) async {
      await open(tester);
      await tester.tap(find.text('Template'));
      await tester.pump();
      final text = tester
          .widget<TextField>(find.byKey(const Key('preview-text')))
          .controller!
          .text;
      final first = _types.first;
      expect(jsonDecode(text), {
        'type': first['type'],
        'v': 1,
        'data': first['template'],
      });
    });
  });
}
