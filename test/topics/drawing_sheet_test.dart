import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/theme_context.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_drawing.dart';
import 'package:german_tutor_mobile/widgets/topics/word_drawings.dart';

/// Every drawing the content names, in the app's own painter: one sheet of
/// the words' (each at the plate's size and at 48 pt) and one of the
/// topics', light and dark. The illustrator's review looks at these; the
/// goldens keep them as reviewed. Also: every drawing id in the content is
/// one the app has.
void main() {
  final content =
      jsonDecode(File('test/topics/topics.json').readAsStringSync()) as Map;
  final topics = (content['topics'] as List).cast<Map<String, dynamic>>();

  /// The words' drawing ids, by topic, in the content's order.
  final words = <String, List<(String, String)>>{};
  for (final t in topics) {
    for (final s in (t['steps'] as List).cast<Map<String, dynamic>>()) {
      if (s['kind'] != 'words') continue;
      for (final w in (s['words'] as List).cast<Map<String, dynamic>>()) {
        final label = w['article'] == null
            ? w['de'] as String
            : '${w['article']} ${w['de']}';
        (words[t['id'] as String] ??= []).add((w['drawing'] as String, label));
      }
    }
  }

  test('every drawing the content names is one the app draws', () {
    final missing = <String>[
      for (final t in topics)
        if (!TopicDrawings.knows(t['drawing'] as String?)) 'topic ${t['id']}',
      for (final MapEntry(:key, :value) in words.entries)
        for (final (id, label) in value)
          if (!WordDrawings.knows(id)) '$key: $label ($id)',
      for (final t in topics)
        for (final s in (t['steps'] as List).cast<Map<String, dynamic>>())
          if (s['kind'] == 'match' && s['pictures'] == true)
            for (final p in (s['pairs'] as List).cast<Map<String, dynamic>>())
              if (!WordDrawings.knows(p['drawing'] as String?))
                '${t['id']}: match ${p['de']}',
    ];
    expect(missing, isEmpty);
  });

  Widget label(BuildContext context, String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: context.text.labelSmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    ),
  );

  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    testWidgets('the words\' drawings, $name', (tester) async {
      final cells = [for (final MapEntry(:value) in words.entries) ...value];
      const width = 6 * 132.0;
      final height = (cells.length / 6).ceil() * 150.0 + 16;
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          debugShowCheckedModeBanner: false,
          home: AmbientWash(
            child: Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  children: [
                    for (final (id, word) in cells)
                      SizedBox(
                        width: 129,
                        height: 150,
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                SizedBox.square(
                                  dimension: 84,
                                  child: WordDrawingView(
                                    drawing: id,
                                    stroke: 1.6,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                // At 48 pt, as the brief asks each to read.
                                SizedBox.square(
                                  dimension: 36,
                                  child: WordDrawingView(drawing: id),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            label(context, word),
                            label(context, id),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/drawings_words_$name.png'),
      );
    });

    testWidgets('the topics\' drawings, $name', (tester) async {
      const width = 4 * 190.0;
      final height = (topics.length / 4).ceil() * 150.0 + 16;
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          debugShowCheckedModeBanner: false,
          home: AmbientWash(
            child: Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  children: [
                    for (final t in topics)
                      SizedBox(
                        width: 186,
                        height: 150,
                        child: Column(
                          children: [
                            SizedBox(
                              width: 150,
                              height: 100,
                              child: TopicDrawingView(
                                drawing: t['drawing'] as String,
                              ),
                            ),
                            const SizedBox(height: 6),
                            label(context, '${t['level']} · ${t['title_de']}'),
                            label(context, t['drawing'] as String),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/drawings_topics_$name.png'),
      );
    });
  }
}
