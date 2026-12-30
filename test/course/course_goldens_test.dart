import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';

/// The Themen page as the course, as it looks (2026-12-17), light and dark,
/// for an A0 learner (with the English help lines) and an A2 learner
/// (German alone): a fresh learner; midway (unit 1 finished with its check,
/// unit 2 two of three stations and "Als Nächstes"); every unit finished.
/// Midway also at large text (1.5: one column).
void main() {
  Future<void> golden(WidgetTester tester, String name) => expectLater(
    find.byType(AmbientWash),
    matchesGoldenFile('goldens/course_$name.png'),
  );

  /// The topics as the backend has them for a learner [far] into [level].
  FakeTopics source(String level, _Far far) {
    final units = unitsOf(level);
    final fake = FakeTopics(help: level == 'A0' || level == 'A1');
    switch (far) {
      case _Far.fresh:
        break;
      case _Far.midway:
        fake.stations[units[0]] = {...allThree};
        fake.stations[units[1]] = {Station.words, Station.dialogue};
      case _Far.done:
        for (final id in units) {
          fake.stations[id] = {...allThree};
        }
    }
    return fake;
  }

  for (final (far, level, theme, scale) in [
    (_Far.fresh, CefrLevel.a0, 'light', 1.0),
    (_Far.fresh, CefrLevel.a2, 'dark', 1.0),
    (_Far.midway, CefrLevel.a0, 'light', 1.0),
    (_Far.midway, CefrLevel.a2, 'dark', 1.0),
    (_Far.midway, CefrLevel.a0, 'light', 1.5),
    (_Far.done, CefrLevel.a0, 'dark', 1.0),
    (_Far.done, CefrLevel.a2, 'light', 1.0),
  ]) {
    final large = scale > 1;
    final name =
        '${far.name}_${level.code.toLowerCase()}_$theme'
        '${large ? '_large' : ''}';
    testWidgets('the course\'s page, ${far.name}: ${level.code}, $theme'
        '${large ? ', large text' : ''}', (tester) async {
      await openCourse(
        tester,
        source: source(level.code, far),
        level: level,
        theme: theme == 'dark' ? AppTheme.dark : AppTheme.light,
        textScale: scale,
      );
      // The drawings, and a finished unit's check drawing itself.
      await frames(tester, 2600);
      expect(tester.takeException(), isNull);
      final units = unitsOf(level.code);
      expect(upNextOn(tester), switch (far) {
        _Far.fresh => [units[0]],
        _Far.midway => [units[1]],
        _Far.done => isEmpty,
      });
      expect(
        find.byType(TopicCheck),
        findsNWidgets(switch (far) {
          _Far.fresh => 0,
          _Far.midway => 1,
          _Far.done => units.length,
        }),
      );
      if (large) {
        // One column: down to the unit to do next, the finished one still
        // in view over it.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -240));
        await frames(tester, 600);
      }
      await golden(tester, name);
    });
  }
}

/// How far into their level's units the learner is.
enum _Far { fresh, midway, done }
