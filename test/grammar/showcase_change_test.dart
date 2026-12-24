// What happens in the sentence as a rule's key is pressed (2026-12-23): in
// every one of the 556 changes between the states of the 42 live scenes, on
// four phones, no word runs into another, no two in the air cover each other,
// and old and new letters of one place are never both to be read.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/showcase.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/press_change.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_layout.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';

import 'fake_grammar.dart';
import 'ink.dart';

final _text = AppTheme.light.textTheme;
final _cards = fixtureStages().cards;

/// The paper and its keys on screens 320, 360, 390 and 411 wide.
const _rooms = {
  320: Size(272, 412),
  360: Size(312, 484),
  390: Size(342, 624),
  411: Size(363, 680),
};

/// Every change of [cards], laid out for [room].
Iterable<(String, PressChange, ShowcaseLayout)> _changes(
  Size room, {
  double scale = 1,
}) sync* {
  for (final card in _cards) {
    final scene = card.scene!, cast = RuleCast.of(card.key, scene);
    final layout = ShowcaseLayout.of(
      scene,
      cast,
      width: room.width,
      height: room.height,
      text: _text,
      scaler: TextScaler.linear(scale),
      help: true,
    );
    for (var a = 0; a < scene.frames.length; a++) {
      for (var b = 0; b < scene.frames.length; b++) {
        if (a == b) continue;
        yield (
          '${card.key} $a>$b',
          PressChange(
            layout.sentence,
            cast,
            from: a,
            to: b,
            labels: layout.keys.labelsOf(
              b,
              cast.states[b],
              sentence: layout.sentence,
              sentenceAt: layout.sentenceAt,
              keysAt: layout.keysBox.topLeft,
              seen: 0,
            ),
          ),
          layout,
        );
      }
    }
  }
}

void main() {
  final inks = <TextStyle, TextInk>{};
  Future<Rect> inkOf(TextStyle style, String text) async {
    final ink = inks.putIfAbsent(style, () => TextInk(style));
    return ink[text] ?? await ink.look(text);
  }

  for (final MapEntry(key: screen, value: room) in _rooms.entries) {
    test('no word runs into another on a screen $screen wide', () async {
      var n = 0, most = 0.0, both = 0.0;
      var who = '', whoBoth = '';
      final problems = <String>[];
      for (final (name, change, _) in _changes(room)) {
        n++;
        final style = change.layout.measure.style;
        for (var i = 0; i <= 50; i++) {
          final p = i / 50, pose = change.poseAt(p);
          // What stands: word by word, the boxes of its ink.
          final words = <String, Rect>{};
          final runs = <(PosedLetters, Rect)>[];
          Future<void> add(Iterable<PosedLetters> letters) async {
            for (final l in letters) {
              final box = (await inkOf(style, l.text)).shift(l.at);
              runs.add((l, box));
              if (l.opacity <= 0.4) continue;
              words[l.word] = words[l.word]?.expandToInclude(box) ?? box;
            }
          }

          await add(pose.letters);
          for (final f in pose.lifted) {
            if (f.solid <= 0.5) await add(f.letters);
          }
          final all = words.entries.toList();
          for (var x = 1; x < all.length; x++) {
            for (var y = 0; y < x; y++) {
              final part = covers(all[x].value, all[y].value);
              if (part > most) {
                most = part;
                who = '$name at $p: ${all[y].key} and ${all[x].key}';
              }
              if (part >= 0.1) {
                problems.add(
                  '$name at $p: ${all[y].key} and ${all[x].key} ${part.toStringAsFixed(2)}',
                );
              }
            }
          }
          // Two letters at one place, both to be read.
          for (var x = 1; x < runs.length; x++) {
            for (var y = 0; y < x; y++) {
              final (a, boxA) = runs[x];
              final (b, boxB) = runs[y];
              if (covers(boxA, boxB) < 0.12) continue;
              final part = math.min(a.opacity, b.opacity);
              if (part > both) {
                both = part;
                whoBoth = '$name at $p: ${a.text} over ${b.text}';
              }
              if (part >= 0.3) {
                problems.add(
                  'both $name at $p: ${a.text} over ${b.text} ${part.toStringAsFixed(2)}',
                );
              }
            }
          }
          // Two in the air.
          final tiles = [
            for (final f in pose.lifted)
              if (f.solid > 0.5) f.tile,
            for (final f in pose.air)
              if (f.solid > 0.5) f.tile,
          ];
          for (var x = 1; x < tiles.length; x++) {
            for (var y = 0; y < x; y++) {
              // (Their corners are round.)
              if (tiles[x].deflate(4).overlaps(tiles[y].deflate(4))) {
                problems.add('air $name at $p: ${tiles[x]} and ${tiles[y]}');
              }
            }
          }
        }
      }
      // ignore: avoid_print
      print('$screen: $n, most $most ($who), both $both ($whoBoth)');
      final kinds = <String>{};
      for (final q in problems) {
        if (kinds.add(q.split(' at ').first)) print(q); // ignore: avoid_print
      }
      expect(n, 556);
      expect(problems, isEmpty);
    });
  }
}
