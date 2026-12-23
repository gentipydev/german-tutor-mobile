// Where everything of a rule's showcase stands (2026-12-23): on every phone
// and with every text size its words are inside of what holds them, and the
// keys are there to be pressed.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/showcase.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_layout.dart';

import 'fake_grammar.dart';

/// The room the paper and its keys have on a phone, by its text size: under
/// the heading and over "Üben", which grow with it.
final phones = {
  '320×568': (
    width: 272.0,
    height: {1.0: 412.0, 1.3: 391.0, 1.6: 384.0, 2.0: 360.0},
  ),
  '360×640': (
    width: 312.0,
    height: {1.0: 484.0, 1.3: 463.0, 1.6: 456.0, 2.0: 432.0},
  ),
  '390×844': (
    width: 342.0,
    height: {1.0: 624.0, 1.3: 600.0, 1.6: 585.0, 2.0: 560.0},
  ),
  '411×914': (
    width: 363.0,
    height: {1.0: 680.0, 1.3: 660.0, 1.6: 645.0, 2.0: 620.0},
  ),
};

void main() {
  final cards = fixtureStages().cards;

  ShowcaseLayout lay(
    RuleScene scene,
    String rule, {
    required double width,
    required double? height,
    required double scale,
    bool help = true,
  }) => ShowcaseLayout.of(
    scene,
    RuleCast.of(rule, scene),
    width: width,
    height: height,
    text: AppTheme.light.textTheme,
    scaler: TextScaler.linear(scale),
    help: help,
  );

  for (final MapEntry(key: phone, value: room) in phones.entries) {
    for (final MapEntry(key: scale, value: height) in room.height.entries) {
      test('$phone, text ×$scale: every word is inside what holds it', () {
        final wrong = <String>[];
        var least = 99.0, rows = 99.0;
        var smallest = '', fewest = '';
        for (final card in cards) {
          final l = lay(
            card.scene!,
            card.key,
            width: room.width,
            height: height,
            scale: scale,
          );
          void check(bool right, String what) {
            if (!right) wrong.add('${card.key}: $what');
          }

          // The words of the sentence, in the paper.
          for (final s in l.sentence.states) {
            for (final w in s.words) {
              final box = w.box.shift(l.sentenceAt);
              check(
                box.left >= 0 &&
                    box.right <= l.paper.right &&
                    box.top >= 0 &&
                    box.bottom <= l.reason.top,
                'the word ${w.text} at $box',
              );
            }
            for (final t in s.tiles) {
              final box = t.box.shift(l.sentenceAt);
              check(
                box.left >= 4 && box.right <= l.paper.right - 4 && box.top >= 1,
                'a tile at $box',
              );
            }
          }
          check(
            l.reason.bottom <= l.paper.bottom,
            'the reason ${l.reason} under the paper ${l.paper}',
          );
          if (l.picture case final picture?) {
            check(
              picture.top >= 0 && picture.bottom <= l.sentenceAt.dy,
              'the picture $picture',
            );
          }

          // The words of the keys, in their keys: apart from each other.
          final keys = l.keys;
          for (final f in keys.faces) {
            final box = Offset.zero & f.box.size;
            final long = f.words.last.left + f.words.last.width;
            for (final (at, size) in [
              (f.labelAt, f.labelScale),
              (f.labelSeenAt, f.seenScale),
            ]) {
              check(
                at.dx >= 5 && at.dx + long * size <= box.right - 5,
                'the label ${f.chip} from ${at.dx} to '
                '${at.dx + long * size} of ${box.right}',
              );
            }
            check(
              f.formAt.dx >= 5 && f.formAt.dx + f.form.width <= box.right - 5,
              'the form of ${f.chip} from ${f.formAt.dx} to '
              '${f.formAt.dx + f.form.width} of ${box.right}',
            );
            final form = Rect.fromLTWH(
              f.formAt.dx,
              f.formAt.dy - keys.form.height / 2,
              f.form.width,
              keys.form.height,
            );
            final label = Rect.fromLTWH(
              f.labelSeenAt.dx,
              f.labelSeenAt.dy - keys.label.height * f.seenScale / 2,
              long * f.seenScale,
              keys.label.height * f.seenScale,
            );
            check(
              form.top >= 0 && form.bottom <= box.bottom,
              'the form of ${f.chip}: $form in ${box.size}',
            );
            check(
              f.same || label.top >= 0 && !label.deflate(0.5).overlaps(form),
              'the label of ${f.chip}: $label, its form: $form',
            );
          }
          for (final (i, a) in keys.faces.indexed) {
            for (final b in keys.faces.skip(i + 1)) {
              check(!a.box.overlaps(b.box), '${a.chip} over ${b.chip}');
            }
          }
          final size = keys.form.scaler.scale(keys.form.style.fontSize!);
          if (size < least) (least, smallest) = (size, card.key);
          final seen = l.keysBox.height / keys.faces.first.box.height;
          if (seen < rows && l.keysScroll) (rows, fewest) = (seen, card.key);

          // Up to 1.6 the page stands still: only its keys may scroll, and
          // then more than one row of them is there.
          if (scale <= 1.6) {
            check(l.size.height <= height + 0.01, 'all of it scrolls');
          }
          if (scale == 1) {
            check(!l.keysScroll, 'its keys scroll');
          }
        }
        // ignore: avoid_print
        print(
          '$phone ×$scale: the smallest form ${least.toStringAsFixed(1)} '
          '($smallest); fewest rows ${rows == 99 ? 'all' : '${rows.toStringAsFixed(1)} ($fewest)'}',
        );
        expect(wrong, isEmpty);
        // (With larger text its forms are larger too.)
        expect(least, greaterThan(scale == 1 ? 11.5 : 14));
        expect(rows, greaterThan(1.25));
      });
    }
  }
}
