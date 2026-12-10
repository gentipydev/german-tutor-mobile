import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/placement/dot_path.dart';
import 'package:german_tutor_mobile/widgets/placement/nico_outline.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

/// Phones and a tablet: the safe area each gives the page.
const _screens = [
  (name: 'SE', size: Size(375, 647)),
  (name: '390', size: Size(390, 763)),
  (name: 'Pro Max', size: Size(440, 863)),
  (name: 'small Android', size: Size(360, 616)),
  (name: 'iPad', size: Size(834, 1150)),
];

void main() {
  testWidgets('a dot between the top of the page and the band goes around '
      'Nico, on every screen, from every progress dot, on its own side', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    for (final screen in _screens) {
      final stage = StageGeometry.of(
        screen.size,
        TutorStage.bandExtent(context),
      );
      final width = screen.size.width;
      for (var i = 0; i < 7; i++) {
        final dot = Offset(width / 2 + (i - 3) * 14, 22);
        final left = i < 3.5;
        // Down to where the badge is, and up from an answer (a sentence's
        // top edge, a card on the stage, a card low on the page).
        final ends = [
          Offset(width / 2, stage.bandTop + 110),
          Offset(width / 2, stage.bandTop),
          Offset(width / 2 - 60, stage.bandTop + 24),
          Offset(width / 2 + 80, stage.bandTop + 150),
        ];
        for (final end in ends) {
          for (final down in [true, false]) {
            final path = down
                ? DotPath(dot, end, stage, left: left)
                : DotPath(end, dot, stage, left: left);
            expect((path.at(0) - (down ? dot : end)).distance, lessThan(0.01));
            expect((path.at(1) - (down ? end : dot)).distance, lessThan(0.01));
            for (var t = 0.0; t <= 1.0; t += 1 / 120) {
              final at = path.at(t);
              final why = '${screen.name} dot $i to $end at $t: $at';
              expect(
                NicoOutline.clear(
                  Rect.fromCircle(center: at, radius: 5),
                  stage,
                  margin: 2,
                ),
                isTrue,
                reason: why,
              );
              expect(at.dx, greaterThanOrEqualTo(5), reason: why);
              expect(at.dx, lessThanOrEqualTo(width - 5), reason: why);
              // On its own side of him once it is beside him.
              if (at.dy > stage.figure.top + stage.figure.height * 0.3 &&
                  at.dy < stage.bandTop - 20) {
                expect(
                  left ? at.dx < width / 2 : at.dx > width / 2,
                  isTrue,
                  reason: why,
                );
              }
            }
          }
        }
      }
    }
  });

  test('where nothing is in the way, it goes straight', () {
    final stage = StageGeometry.of(const Size(390, 763), 300);
    final path = DotPath(
      const Offset(100, 5),
      const Offset(200, 10),
      stage,
      left: true,
    );
    expect(path.at(0.5).dx, closeTo(150, 0.5));
    expect(path.at(0.5).dy, closeTo(7.5, 0.5));
  });
}
