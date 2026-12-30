// A rule's example as its row shows it (2026-12-24): one quiet sentence on as
// many lines as it needs, the letters the rule is about bold.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/example_line.dart';

import 'fake_grammar.dart';

void main() {
  final cards = fixtureStages().cards;

  ExampleLine line(RuleExample example, double room, [double scale = 1]) =>
      ExampleLine.of(
        example,
        room: room,
        text: AppTheme.light.textTheme,
        scaler: TextScaler.linear(scale),
      );
  RuleExample of(String rule) =>
      RuleExample.of(rule, cards.firstWhere((c) => c.key == rule).scene)!;

  test('only the letters the rule is about are bold', () {
    expect(
      [
        for (final word in line(of('conjugation.ending'), 400).words)
          for (final run in word.runs) (run.text, run.lit),
      ],
      [
        ('Du', false),
        ('wohn', false),
        ('st', true),
        ('in', false),
        ('Köln.', false),
      ],
    );
  });

  // (The room beside the ring on the narrowest phone and on a usual one.)
  for (final (room, scale) in [(278.0, 1.0), (208.0, 1.0), (208.0, 2.0)]) {
    test('in $room at $scale: every example says its sentence, each word '
        'after the one before, on the next line where it has no room', () {
      for (final card in cards) {
        final example = RuleExample.of(card.key, card.scene)!;
        final laid = line(example, room, scale);
        expect(laid.words, hasLength(example.words.length), reason: card.key);
        expect(laid.letters, closeTo(laid.words.isEmpty ? 0 : 16 * scale, 0.1));
        Rect? before;
        for (final (i, word) in laid.words.indexed) {
          final why = '${card.key}: ${word.word.text}';
          expect(word.word, example.words[i], reason: why);
          expect(word.runs.map((r) => r.text).join(), word.word.text);
          final box = word.at & Size(word.width, laid.bold.height);
          expect(box.right, lessThanOrEqualTo(room + 0.01), reason: why);
          expect(box.right, lessThanOrEqualTo(laid.size.width + 0.01));
          expect(box.bottom, lessThanOrEqualTo(laid.size.height + 0.01));
          if (before != null && box.top == before.top) {
            expect(box.left, greaterThan(before.right + 2), reason: why);
          } else if (before != null) {
            expect(box.top, before.bottom, reason: why);
            expect(box.left, 0, reason: why);
          }
          before = box;
        }
      }
    });
  }
}
