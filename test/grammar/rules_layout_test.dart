// Where everything stands on the page of the rules (2026-12-24): a rule's
// words in its group's line and on its tile, tiles two in a row, a group
// closed and open.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/glimpse_line.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rules_layout.dart';

import 'fake_grammar.dart';

void main() {
  final text = AppTheme.light.textTheme;
  final cards = fixtureStages().cards;

  RuleEntry entry(GrammarCard card) => (
    card: card,
    glimpse: RuleGlimpse.of(card.key, card.scene),
    standing: RuleStanding.none,
  );

  /// The rules of [level], by their groups.
  Map<RuleGroup, List<RuleEntry>> groups(String level) {
    final by = <RuleGroup, List<RuleEntry>>{};
    for (final card in cards.where((c) => c.level.code == level)) {
      (by[RuleGroup.of(card.key)] ??= []).add(entry(card));
    }
    return by;
  }

  /// A group's card is this wide on a phone that wide.
  double card(double phone) => phone - 40;

  group('a rule\'s words', () {
    test('in the line 16 pt, on a tile 21 pt; each piece after the one '
        'before, a space between', () {
      for (final look in GlimpseLook.values) {
        for (final c in cards) {
          final line = GlimpseLine.of(
            RuleGlimpse.of(c.key, c.scene)!,
            look: look,
            text: text,
            scaler: TextScaler.noScaling,
          );
          expect(line.size, look == GlimpseLook.line ? 16 : 21);
          var right = 0.0;
          for (final (i, piece) in line.pieces.indexed) {
            if (i > 0) expect(piece.at.dx, greaterThan(right + 3));
            expect(piece.width, greaterThan(0));
            right = piece.at.dx + piece.width;
            // Its stretches fill it, in order, and say the word.
            expect(piece.runs.map((r) => r.text).join(), piece.text);
            expect(piece.runs.first.left, 0);
            expect(
              piece.runs.last.left + piece.runs.last.width,
              closeTo(piece.width, 0.01),
            );
          }
          expect(line.width, closeTo(right, 0.01));
        }
      }
    });

    test('what lights is a stretch of its own, and what stands between two '
        'words never lights', () {
      final ending = GlimpseLine.of(
        RuleGlimpse.of(
          'conjugation.ending',
          cards.firstWhere((c) => c.key == 'conjugation.ending').scene,
        )!,
        look: GlimpseLook.tile,
        text: text,
        scaler: TextScaler.noScaling,
      );
      expect(
        [
          for (final p in ending.pieces)
            for (final r in p.runs) (r.text, r.lit),
        ],
        [('Du', false), ('wohn', false), ('st', true)],
      );
      final prefix = GlimpseLine.of(
        RuleGlimpse.of(
          'separable.prefix',
          cards.firstWhere((c) => c.key == 'separable.prefix').scene,
        )!,
        look: GlimpseLook.line,
        text: text,
        scaler: TextScaler.noScaling,
      );
      expect(prefix.pieces.map((p) => p.text), ['rufe', '…', 'an']);
      expect(prefix.pieces[1].word, isNull);
      expect(prefix.pieces[1].runs.single.lit, isFalse);
    });

    test('on a tile smaller if they don\'t fit, in half points, never under '
        '14', () {
      final glimpse = RuleGlimpse.of(
        'case.two_way_preposition',
        cards.firstWhere((c) => c.key == 'case.two_way_preposition').scene,
      )!;
      GlimpseLine at(double room) => GlimpseLine.fitted(
        glimpse,
        room: room,
        text: text,
        scaler: TextScaler.noScaling,
      );
      final wide = at(400);
      expect(wide.size, 21);
      final snug = at(wide.width - 10);
      expect(snug.size, inExclusiveRange(14, 21));
      expect(snug.size * 2, (snug.size * 2).roundToDouble());
      expect(snug.width, lessThanOrEqualTo(wide.width - 10));
      // (Half a point larger would not fit.)
      expect(
        GlimpseLine.of(
          glimpse,
          look: GlimpseLook.tile,
          text: text,
          scaler: TextScaler.noScaling,
          size: snug.size + 0.5,
        ).width,
        greaterThan(wide.width - 10),
      );
      expect(at(40).size, 14);
    });
  });

  group('tiles', () {
    test('two in a row, an odd last one across both; a row\'s two are as '
        'high as each other, at least 104', () {
      for (final level in ['A1', 'A2']) {
        for (final MapEntry(key: group, value: rules) in groups(
          level,
        ).entries) {
          final tiles = TilesLayout.of(
            rules,
            width: card(390) - 24,
            text: text,
            scaler: TextScaler.noScaling,
          );
          final why = '$level ${group.de}';
          expect(tiles.boxes, hasLength(rules.length), reason: why);
          expect(tiles.columns, rules.length > 1 ? 2 : 1, reason: why);
          for (var i = 0; i < rules.length; i++) {
            final box = tiles.boxes[i];
            expect(box.height, greaterThanOrEqualTo(104), reason: why);
            expect(tiles.tiles[i].size, box.size, reason: why);
            expect(tiles.tiles[i].fits, isTrue, reason: rules[i].card.key);
            final last = i == rules.length - 1;
            if (last && rules.length.isOdd) {
              expect(box.width, tiles.size.width, reason: why);
            } else {
              expect(
                box.width,
                closeTo((tiles.size.width - 10) / 2, 0.01),
                reason: why,
              );
              final beside = tiles.boxes[i.isEven ? i + 1 : i - 1];
              expect(beside.top, box.top, reason: why);
              expect(beside.height, box.height, reason: why);
            }
            // None lies on another, 10 between them.
            for (var j = 0; j < i; j++) {
              expect(
                tiles.boxes[j].inflate(4.9).overlaps(box),
                isFalse,
                reason: why,
              );
            }
          }
          expect(tiles.size.height, tiles.boxes.last.bottom, reason: why);
        }
      }
    });

    for (final (phone, scale) in [
      (390.0, 1.0),
      (320.0, 1.0),
      (390.0, 1.6),
      (320.0, 1.6),
      (320.0, 2.0),
    ]) {
      test('on $phone at $scale every rule\'s words and title have room on '
          'its tile, the words between 14 and 21 pt, and stand inside it', () {
        final scaler = TextScaler.linear(scale);
        for (final level in ['A0', 'A1', 'A2']) {
          for (final MapEntry(key: group, value: rules) in groups(
            level,
          ).entries) {
            final tiles = TilesLayout.of(
              rules,
              width: card(phone) - 24,
              text: text,
              scaler: scaler,
            );
            for (final (i, tile) in tiles.tiles.indexed) {
              final why = '$level ${group.de} ${rules[i].card.key}';
              expect(tile.fits, isTrue, reason: why);
              final words = tile.words!;
              expect(
                words.size,
                inInclusiveRange(14 * scale - 0.01, 21 * scale + 0.01),
                reason: why,
              );
              final box = Offset.zero & tile.size;
              expect(
                box.contains(tile.wordsAt) &&
                    box.contains(
                      tile.wordsAt + Offset(words.width, words.height),
                    ),
                isTrue,
                reason: why,
              );
              // Words, title and marks from top to bottom, none on another.
              expect(
                tile.titleAt.dy,
                greaterThanOrEqualTo(tile.wordsAt.dy + words.height - 0.5),
                reason: why,
              );
              expect(tile.marks.top, greaterThan(tile.titleAt.dy + 14));
              expect(tile.marks.bottom, tile.size.height - 12);
            }
          }
        }
      });
    }

    test('large text on a small phone: where a rule\'s words or its title '
        'don\'t fit half the width, one in a row', () {
      final rules = groups('A1')[RuleGroup.tenses]!;
      TilesLayout at(double scale) => TilesLayout.of(
        rules,
        width: card(320) - 24,
        text: text,
        scaler: TextScaler.linear(scale),
      );
      expect(at(1).columns, 2);
      final large = at(1.6);
      expect(large.columns, 1);
      for (final box in large.boxes) {
        expect(box.left, 0);
        expect(box.width, large.size.width);
      }
      expect(large.size.height, greaterThan(at(1).size.height));
    });

    test('a rule without words has its title in their place', () {
      final plain = fixtureGrammar().cards.first;
      final tile = RuleTileLayout.of(
        (card: plain, glimpse: null, standing: RuleStanding.none),
        width: 150,
        text: text,
        scaler: TextScaler.noScaling,
      );
      expect(tile.words, isNull);
      expect(tile.titleAt, const Offset(12, 12));
      expect(tile.titleStyle.fontWeight, FontWeight.w700);
      expect(tile.size.height, greaterThanOrEqualTo(104));
    });
  });

  group('a group', () {
    for (final (phone, scale) in [(390.0, 1.0), (320.0, 1.0), (320.0, 1.6)]) {
      test('on $phone at $scale: closed, the words of all its rules stand '
          'in the card, a rule\'s together; open, each rule\'s words on its '
          'tile; open is higher', () {
        for (final level in ['A1', 'A2']) {
          for (final MapEntry(key: group, value: rules) in groups(
            level,
          ).entries) {
            final layout = GroupLayout.of(
              group.de,
              rules,
              width: card(phone),
              text: text,
              scaler: TextScaler.linear(scale),
            );
            final why = '$level ${group.de}';
            expect(layout.header, greaterThanOrEqualTo(44), reason: why);
            expect(layout.line, hasLength(rules.length), reason: why);
            Rect? before;
            for (final (i, words) in layout.line.indexed) {
              final box = layout.lineAt[i] & Size(words.width, words.height);
              expect(box.left, greaterThanOrEqualTo(18), reason: why);
              expect(
                box.right,
                lessThanOrEqualTo(card(phone) - 18 + 0.01),
                reason: why,
              );
              expect(box.top, greaterThanOrEqualTo(layout.header), reason: why);
              expect(box.bottom, lessThanOrEqualTo(layout.closed), reason: why);
              // After the one before on its line, 18 between; or a new line.
              if (before != null && box.top == before.top) {
                expect(box.left, closeTo(before.right + 18, 0.01), reason: why);
              } else if (before != null) {
                expect(box.top, greaterThan(before.bottom), reason: why);
                expect(box.left, 18, reason: why);
              }
              before = box;
              // Open, the same words stand on the rule's tile.
              final tile = layout.tilesAt & layout.tiles.size;
              expect(tile.contains(layout.wordsAt(i)), isTrue, reason: why);
              expect(
                (layout.tilesAt + layout.tiles.boxes[i].topLeft) &
                    layout.tiles.boxes[i].size,
                predicate<Rect>((r) => r.contains(layout.wordsAt(i))),
                reason: why,
              );
            }
            expect(layout.open, greaterThan(layout.closed + 40), reason: why);
            expect(
              layout.open,
              layout.tilesAt.dy + layout.tiles.size.height + 14,
              reason: why,
            );
          }
        }
      });
    }

    test('closed on 390: one line or two', () {
      for (final level in ['A1', 'A2']) {
        for (final MapEntry(key: group, value: rules) in groups(
          level,
        ).entries) {
          final layout = GroupLayout.of(
            group.de,
            rules,
            width: card(390),
            text: text,
            scaler: TextScaler.noScaling,
          );
          final lines = {for (final at in layout.lineAt) at.dy}.length;
          expect(lines, inInclusiveRange(1, 2), reason: '$level ${group.de}');
          expect(layout.closed, lessThanOrEqualTo(44 + 2 + 2 * 27 + 12));
        }
      }
    });
  });
}
