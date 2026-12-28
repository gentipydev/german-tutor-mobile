import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/topics/step_swipe.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import 'fake_topics.dart';
import 'topic_harness.dart';

/// Where a topic's words rest (2026-12-27), for every topic of the fixture (28,
/// A0–C2) on the phones they are read on and at the text sizes learners set: no
/// card over another, every one a finger wide, each under its own article, and
/// all of it on the page of an ordinary iPhone without scrolling.
void main() {
  const phones = {
    'the smallest iPhone': (Size(375, 667), EdgeInsets.only(top: 20)),
    'an iPhone': (Size(390, 844), EdgeInsets.only(top: 47, bottom: 34)),
    'the largest iPhone': (
      Size(440, 956),
      EdgeInsets.only(top: 62, bottom: 34),
    ),
    'an iPad': (Size(820, 1180), EdgeInsets.only(top: 24, bottom: 20)),
  };

  for (final MapEntry(key: phone, value: (size, insets)) in phones.entries) {
    for (final scale in [1.0, 1.35, 2.0]) {
      testWidgets('$phone, text × $scale: every topic', (tester) async {
        for (final topic in LevelTopics.all) {
          final id = topic['id'] as String;
          final help = const {'A0', 'A1'}.contains(topic['level']);
          final detail = TopicDetail.fromJson({
            ...topic,
            'help': help,
            'saved': <String>[],
          });
          final at = detail.steps.indexWhere(
            (s) => s is WordsStep || s is ExpressionsStep,
          );
          final store = TopicStore(FakeTopics(), ownerId: 'mia');
          await show(
            tester,
            page(
              TrainingView(
                key: ValueKey(id),
                detail: detail,
                store: store,
                onClose: () {},
                random: math.Random(1),
                firstStep: at,
              ),
            ),
            size: size,
            insets: insets,
            textScale: scale,
            reduceMotion: true,
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: id);

          final view = tester.widget<WordsStepView>(find.byType(WordsStepView));
          final groups = WordsStepView.groupsOf(
            view.items,
            expressions: view.expressions,
          );
          final field = tester.getRect(
            find.descendant(
              of: find.byType(WordsStepView),
              matching: find.byType(SingleChildScrollView),
            ),
          );
          Rect card(PlateItem item) => tester.getRect(
            find.byWidgetPredicate(
              (w) => w is WordTile && identical(w.item, item) && !w.bare,
            ),
          );
          final cards = [
            for (final group in groups)
              for (final item in group.items) card(item),
          ];
          final heads = [
            if (!view.expressions)
              for (final group in groups)
                tester.getRect(
                  find.text(group.article ?? WordsStepView.others),
                ),
          ];

          // Nothing over anything else.
          final all = [...cards, ...heads];
          for (var a = 0; a < all.length; a++) {
            for (var b = a + 1; b < all.length; b++) {
              expect(
                all[a].deflate(0.01).overlaps(all[b].deflate(0.01)),
                isFalse,
                reason: '$id: ${all[a]} over ${all[b]}',
              );
            }
          }
          for (final (i, rect) in cards.indexed) {
            // Inside the page, and large enough for a finger.
            expect(rect.left, greaterThanOrEqualTo(Space.sm), reason: id);
            expect(
              rect.right,
              lessThanOrEqualTo(size.width - Space.sm),
              reason: id,
            );
            expect(
              math.min(rect.width, rect.height),
              greaterThanOrEqualTo(OrbSize.minTapTarget),
              reason: '$id, $i',
            );
            // Its word is all on it, in one line where the page is wide enough.
            final word = tester.getRect(
              find.descendant(
                of: find.byWidgetPredicate(
                  (w) =>
                      w is WordTile &&
                      identical(
                        w.item,
                        [for (final g in groups) ...g.items][i],
                      ),
                ),
                matching: find.byType(Text),
              ),
            );
            expect(word.width, lessThanOrEqualTo(rect.width), reason: id);
            expect(word.height, lessThanOrEqualTo(rect.height), reason: id);
          }
          // Each under its own article.
          var i = 0;
          for (final (g, group) in groups.indexed) {
            for (final _ in group.items) {
              final rect = cards[i++];
              if (view.expressions) continue;
              expect(
                rect.top,
                greaterThanOrEqualTo(heads[g].bottom),
                reason: id,
              );
              if (group.article == null) continue;
              final over = [
                for (final (h, head) in heads.indexed)
                  if (groups[h].article != null && head.bottom <= rect.top) h,
              ];
              final nearest = over.reduce(
                (a, b) =>
                    (heads[a].center - rect.center).distance <=
                        (heads[b].center - rect.center).distance
                    ? a
                    : b,
              );
              expect(nearest, g, reason: '$id: ${group.article}');
            }
          }
          // The sign stands under the field, never over it.
          expect(
            tester.getRect(find.byType(SwipeSign)).top,
            greaterThanOrEqualTo(field.bottom),
          );
          if (scale == 1 && size.height > 800) {
            for (final rect in cards) {
              expect(rect.bottom, lessThanOrEqualTo(field.bottom), reason: id);
              expect(rect.top, greaterThanOrEqualTo(field.top), reason: id);
            }
          }
          store.dispose();
        }
      });
    }
  }
}
