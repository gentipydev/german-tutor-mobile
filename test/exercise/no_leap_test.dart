// Nothing leaps as an answer lands (2026-12-29): what stood still sets off on the
// app's one spring. Two tiles of a built sentence fell by the way their paper had been
// scrolled (161 pt on a small phone with large text), what a written sentence means was
// 89 pt further down from one frame to the next, and a chosen sentence 95 pt higher as
// its card became the paper.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/in_hand.dart';

import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

/// In its first frame the spring does a fiftieth of its way, and no way on a phone is
/// longer than 650 pt.
const _most = 14.0;

void main() {
  for (final kind in kinds) {
    testWidgets(kind.name, (tester) async {
      for (final (size, scale) in const [
        (Size(390, 844), 1.0),
        (Size(390, 844), 1.6),
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
      ]) {
        for (final how in LabAnswer.values.skip(1)) {
          await openKind(tester, kind, size: size, scale: scale);
          final stage = tester.element(find.byType(RoundFrame));
          var answers = true, after = 0;
          final done = LabHand(() => stage).answer(how)
            ..whenComplete(() => answers = false);
          final leaps = <String>[];
          // Where each of the words on the page is, and how far it went to get there;
          // and, of what is said only once there, whoever draws it: where something
          // becomes something else (a card the paper), that stands in its place.
          var at = <RenderObject, (Offset, double)>{};
          var said = <String, (Offset, double)>{};
          int? leaves;
          for (var t = 0; after < 2500; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            if (!answers) after += 16;
            if (kind.write && find.byType(EditableText).evaluate().isEmpty) {
              final gone = ((t - (leaves ??= t)) / 250).clamp(0.0, 1.0);
              final up = Kind.keyboardOn(size);
              keyboard(tester, up * (1 - Curves.easeOut.transform(gone)));
            }
            final now = <RenderObject, (Offset, double)>{};
            final says = <String, List<Offset>>{};
            for (final words in find.byType(RichText).evaluate()) {
              final box = words.renderObject! as RenderParagraph;
              if (!box.hasSize || _onKeyboard(words)) continue;
              final place = box.localToGlobal(Offset.zero);
              final (was, went) = at[box] ?? (place, double.infinity);
              final goes = (place - was).distance;
              if (went < 0.5 && goes > _most && _seen(box) > 0.15) {
                leaps.add(
                  '"${box.text.toPlainText()}" by ${place - was} after $t ms',
                );
              }
              // (What only just came may be on its way.)
              now[box] = (place, went.isInfinite ? 0.5 : goes);
              if (_seen(box) > 0.15) {
                (says[box.text.toPlainText()] ??= []).add(place);
              }
            }
            final once = <String, (Offset, double)>{};
            for (final MapEntry(key: text, value: places) in says.entries) {
              if (places.length > 1) continue;
              final (was, went) = said[text] ?? (places.first, double.infinity);
              final goes = (places.first - was).distance;
              if (went < 0.5 && goes > _most) {
                leaps.add('"$text", drawn anew, by ${places.first - was}');
              }
              once[text] = (places.first, went.isInfinite ? 0.5 : goes);
            }
            at = now;
            said = once;
          }
          await done;
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
          expect(leaps, isEmpty, reason: '$size at $scale, ${how.name}');
        }
      }
    });
  }

  // (On a paper that was scrolled the word that was tapped last sank by 54 pt as it
  // faded, over what the sentence means.)
  for (final name in ['build', 'hear_build']) {
    testWidgets("$name: a word that can't fly leaves where it stands", (
      tester,
    ) async {
      final kind = kinds.firstWhere((kind) => kind.name == name);
      var left = 0;
      for (final (size, scale) in const [
        (Size(390, 844), 1.6),
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
      ]) {
        await openKind(tester, kind, size: size, scale: scale);
        final stage = tester.element(find.byType(RoundFrame));
        final done = LabHand(() => stage).answer(LabAnswer.wrong);
        final from = <Key, Offset>{}, off = <String>[];
        for (var t = 0; t < 4000; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          for (final tile in find.byType(CarriedTile).evaluate()) {
            Finder inIt(Type type) => find.descendant(
              of: find.byWidget(tile.widget),
              matching: find.byType(type),
            );
            final key = tile.widget.key!;
            final fades = tester.widget<AnimatedOpacity>(
              inIt(AnimatedOpacity).first,
            );
            final pill = tester.renderObject<RenderBox>(inIt(AnswerPill));
            if (fades.opacity > 0 || _seen(pill) < 0.15) {
              from.remove(key);
              continue;
            }
            if (!from.containsKey(key)) left++;
            // (On the paper: that may still be on its way.)
            final paper = (tile.widget as CarriedTile).scroll!.offset;
            final at = pill.localToGlobal(Offset(0, paper));
            if ((at - (from[key] ??= at)).distance > 1) {
              off.add('$key by ${at - from[key]!} after $t ms');
            }
          }
        }
        await done;
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
        expect(off, isEmpty, reason: '$size at $scale');
      }
      expect(left, greaterThan(2), reason: 'it looked at some that leave');
    });
  }
}

/// The foot stands on the keyboard, and goes as fast as that; the one that leaves, too.
bool _onKeyboard(Element words) =>
    words.findAncestorWidgetOfExactType<PageFoot>() != null ||
    words.findAncestorWidgetOfExactType<FootTurn>() != null;

/// How much of [box] shows, by everything it lies in.
double _seen(RenderObject box) {
  var seen = 1.0;
  for (RenderObject? r = box; r != null; r = r.parent) {
    seen *= switch (r) {
      RenderOpacity(:final opacity) => opacity,
      RenderAnimatedOpacity(:final opacity) => opacity.value,
      _ => 1,
    };
  }
  return seen;
}
