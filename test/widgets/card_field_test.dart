import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/placement/card_field.dart';
import 'package:german_tutor_mobile/widgets/placement/nico_outline.dart';
import 'package:german_tutor_mobile/widgets/placement/placement_metrics.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

/// Phones and a tablet: the safe area each gives the page.
const _screens = [
  (name: 'SE', size: Size(375, 647)),
  (name: '390', size: Size(390, 763)),
  (name: 'Pro Max', size: Size(440, 863)),
  (name: 'small Android', size: Size(360, 616)),
  (name: 'iPad', size: Size(834, 1150)),
];
const _scales = [1.0, 1.3, 1.6, 2.0];

/// What he asks in the picture and talk items (his bubble).
const _questions = {
  'p_kaffee': 'Wo ist der Kaffee?',
  'p_drei': 'Zeig mir die Drei!',
  'p_hund': 'Wo ist der Hund?',
  'p_banane': 'Wo ist die Banane?',
  'p_schluessel': 'Wo ist der Schlüssel?',
  'p_zug': 'Wo ist der Zug?',
  't_hallo': "Hallo! Wie geht's dir?",
  't_woher': 'Woher kommst du?',
  't_trinken': 'Was möchtest du trinken?',
  't_wochenende': 'Was hast du am Wochenende gemacht?',
  't_helfen': 'Kannst du mir kurz helfen?',
  't_warum': 'Warum lernst du eigentlich Deutsch?',
  't_lust': 'Hättest du Lust, am Samstag wandern zu gehen?',
  't_ausgefallen': 'Was hättest du gemacht, wenn dein Zug ausgefallen wäre?',
};

/// What a layout is checked against, and what it is made of.
typedef _Laid = ({
  CardLayout layout,
  StageGeometry stage,
  Size prompt,
  List<Size> cards,
});

_Laid _lay(
  BuildContext context,
  Size safe,
  double scale,
  PlacementItem item,
  int seed,
) {
  final text = Theme.of(context).textTheme;
  final scaler = TextScaler.linear(scale);
  final stage = StageGeometry.of(safe, TutorStage.bandExtent(context));
  final prompt = switch (item.kind) {
    PlacementKind.gap || PlacementKind.build => PlacementMetrics.sentence(
      item,
      text: text,
      scaler: scaler,
      screenWidth: safe.width,
    ),
    _ => PlacementMetrics.bubble(
      _questions[item.id]!,
      text: text,
      scaler: scaler,
      screenWidth: safe.width,
    ),
  };
  final cards = [
    for (final o in item.options)
      PlacementMetrics.card(
        o,
        item.kind,
        text: text,
        scaler: scaler,
        screenWidth: safe.width,
      ),
  ];
  final layout = CardField.layout(
    stage: stage,
    kind: item.kind,
    prompt: prompt,
    cards: cards,
    unsure: PlacementMetrics.unsure(text: text, scaler: scaler),
    seed: seed,
  );
  return (layout: layout, stage: stage, prompt: prompt, cards: cards);
}

void main() {
  for (final scale in _scales) {
    testWidgets('every item fits every screen at text ×$scale: on the page, '
        'clear of Nico, of his question and of each other', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const SizedBox(key: Key('ctx')),
          ),
        ),
      );
      final context = tester.element(find.byKey(const Key('ctx')));
      for (final screen in _screens) {
        for (final item in PlacementItems.all) {
          for (final seed in [1, 2, 3]) {
            final laid = _lay(context, screen.size, scale, item, seed);
            final where =
                '${screen.name} ${item.id} seed $seed '
                '(${laid.layout.template})';
            final rects = [for (final s in laid.layout.all) s.rect];
            final shrunk = laid.layout.scale < 1;
            final up = laid.layout.template.endsWith('+up');
            for (final (i, r) in rects.indexed) {
              expect(r.left, greaterThanOrEqualTo(0), reason: where);
              expect(
                r.right,
                lessThanOrEqualTo(screen.size.width),
                reason: where,
              );
              if (up && i == rects.length - 1) {
                // "Weiß nicht" up in the top bar, left of the progress dots.
                expect(r.top, greaterThanOrEqualTo(0), reason: where);
                expect(r.bottom, lessThanOrEqualTo(48), reason: where);
                expect(
                  r.right,
                  lessThan(screen.size.width / 2 - 45),
                  reason: '$where: over the dots',
                );
                continue;
              }
              expect(r.top, greaterThanOrEqualTo(44), reason: where);
              expect(
                r.bottom,
                lessThanOrEqualTo(screen.size.height),
                reason: where,
              );
              expect(
                NicoOutline.clear(r, laid.stage),
                isTrue,
                reason: '$where: card $i over Nico',
              );
              expect(
                r.overlaps(laid.layout.prompt),
                isFalse,
                reason: '$where: card $i over the prompt',
              );
              for (final other in rects.sublist(0, i)) {
                expect(
                  r.overlaps(other),
                  isFalse,
                  reason: '$where: cards overlap',
                );
              }
            }
            // Only large text, small phones or long replies may need the
            // cards shrunk, and replies never below two thirds.
            final roomy = screen.name != 'small Android' && screen.name != 'SE';
            if (scale <= 1.3 && roomy) {
              // Long replies and a build's sentence of slots may shrink a
              // little; picture and gap cards never.
              if (item.kind == PlacementKind.talk ||
                  item.kind == PlacementKind.build) {
                expect(
                  laid.layout.scale,
                  greaterThanOrEqualTo(0.65),
                  reason: where,
                );
              } else {
                expect(shrunk, isFalse, reason: '$where shrank');
              }
            }
          }
        }
      }
    });
  }

  testWidgets('on common phones the cards spread out beside him, not in a '
      'grid under him', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(key: Key('ctx')),
      ),
    );
    final context = tester.element(find.byKey(const Key('ctx')));
    for (final screen in _screens.where(
      (s) => s.name == '390' || s.name == 'Pro Max',
    )) {
      var beside = 0, layouts = 0;
      for (final item in PlacementItems.all.where(
        (i) => i.kind == PlacementKind.picture,
      )) {
        for (final seed in [1, 2, 3, 4, 5, 6]) {
          final laid = _lay(context, screen.size, 1, item, seed);
          layouts++;
          if (laid.layout.template.startsWith('diamond')) {
            beside++;
            // A pair: one on each side of him, above the band, level with
            // each other; never one alone.
            final pockets = [
              for (final s in laid.layout.cards)
                if (s.rect.bottom < laid.stage.bandTop) s.rect,
            ];
            expect(pockets, hasLength(2), reason: '${item.id} seed $seed');
            final middle = screen.size.width / 2;
            expect(
              pockets.where((r) => r.center.dx < middle),
              hasLength(1),
              reason: 'one on each side',
            );
            expect(
              (pockets[0].top - pockets[1].top).abs(),
              lessThan(24),
              reason: 'level with each other',
            );
          }
        }
      }
      expect(
        beside,
        layouts,
        reason:
            '${screen.name}: every picture layout '
            'puts cards beside him',
      );
    }
  });

  testWidgets('a sentence\'s words are together under it, and "Weiß nicht" '
      'lies level, centred under the cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(key: Key('ctx')),
      ),
    );
    final context = tester.element(find.byKey(const Key('ctx')));
    for (final screen in _screens) {
      for (final item in PlacementItems.all) {
        for (final seed in [1, 2, 3, 4, 5, 6]) {
          final laid = _lay(context, screen.size, 1, item, seed);
          final where =
              '${screen.name} ${item.id} seed $seed '
              '(${laid.layout.template})';
          expect(laid.layout.unsure.angle, 0, reason: where);
          if (!laid.layout.template.endsWith('+up')) {
            expect(
              laid.layout.unsure.rect.center.dx,
              closeTo(screen.size.width / 2, 0.5),
              reason: where,
            );
            for (final card in laid.layout.cards) {
              expect(
                laid.layout.unsure.rect.top,
                greaterThanOrEqualTo(card.rect.top),
                reason: '$where: under the cards',
              );
            }
          }
          if (item.kind == PlacementKind.gap ||
              item.kind == PlacementKind.build) {
            for (final card in laid.layout.cards) {
              expect(
                card.rect.top,
                greaterThanOrEqualTo(laid.layout.prompt.bottom),
                reason: '$where: a word beside him',
              );
            }
          }
        }
      }
    }
  });

  testWidgets('his growth moves only the cards beside him: the same '
      'constellation, and everything under him where it was', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(key: Key('ctx')),
      ),
    );
    final context = tester.element(find.byKey(const Key('ctx')));
    for (final screen in [
      ..._screens,
      // Where a card only just fits beside him.
      (name: '17 Pro', size: const Size(402, 778)),
      (name: 'tall Android', size: const Size(360, 752)),
    ]) {
      for (final item in PlacementItems.all) {
        for (final seed in [1, 2, 3, 4]) {
          final laid = _lay(context, screen.size, 1, item, seed);
          final before = CardField.layout(
            stage: laid.stage.ungrown,
            kind: item.kind,
            prompt: laid.prompt,
            cards: laid.cards,
            unsure: laid.layout.unsure.rect.size / laid.layout.scale,
            seed: seed,
          );
          final where = '${screen.name} ${item.id} seed $seed';
          expect(laid.layout.template, before.template, reason: where);
          expect(laid.layout.prompt, before.prompt, reason: where);
          for (final (i, slot) in laid.layout.all.indexed) {
            final was = before.all[i].rect;
            if (was.bottom < laid.stage.bandTop && was.top > 48) {
              expect(
                (slot.rect.center - was.center).distance,
                lessThan(16),
                reason: '$where: card $i beside him',
              );
            } else {
              expect(
                slot.rect,
                rectMoreOrLessEquals(was),
                reason: '$where: card $i',
              );
            }
          }
        }
      }
    }
  });

  testWidgets('the same sizes and seed give the same layout; another seed, '
      'another constellation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(key: Key('ctx')),
      ),
    );
    final context = tester.element(find.byKey(const Key('ctx')));
    final item = PlacementItems.byId('p_hund');
    final a = _lay(context, const Size(440, 863), 1, item, 7).layout;
    final b = _lay(context, const Size(440, 863), 1, item, 7).layout;
    expect([for (final s in a.all) s.rect], [for (final s in b.all) s.rect]);
    final others = {
      for (final seed in [1, 2, 3, 4, 5, 6, 8, 9])
        [
          for (final s in _lay(
            context,
            const Size(440, 863),
            1,
            item,
            seed,
          ).layout.all)
            s.rect.topLeft,
        ].join(),
    };
    expect(others.length, greaterThan(4), reason: 'layouts vary by seed');
  });
}
