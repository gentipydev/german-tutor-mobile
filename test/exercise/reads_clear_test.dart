// No text is read through another as an answer lands (2026-12-29): what stood in its
// place has left when the next one comes. On a small phone with large text the paper goes
// on where the answers were; it used to do that in the frame it was answered in, under
// them. And the answers to a sentence that was said came while it still stood there.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/edge_fade.dart';
import 'package:german_tutor_mobile/widgets/exercise/with_paper.dart';

import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

void main() {
  for (final kind in kinds) {
    testWidgets(kind.name, (tester) async {
      for (final (size, scale) in const [
        (Size(390, 844), 1.0),
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
      ]) {
        for (final how in LabAnswer.values.skip(1)) {
          await openKind(tester, kind, size: size, scale: scale);
          final stage = tester.element(find.byType(RoundFrame));
          var answers = true, after = 0;
          final done = LabHand(() => stage).answer(how)
            ..whenComplete(() => answers = false);
          final stood = <RenderObject, Offset>{};
          // How often that was seen, one look after the other.
          final through = <String, int>{};
          int? leaves;
          for (var t = 0; after < 2000; t += 32) {
            await tester.pump(const Duration(milliseconds: 32));
            if (!answers) after += 32;
            if (kind.write && find.byType(EditableText).evaluate().isEmpty) {
              final gone = ((t - (leaves ??= t)) / 250).clamp(0.0, 1.0);
              final up = Kind.keyboardOn(size);
              keyboard(tester, up * (1 - Curves.easeOut.transform(gone)));
            }
            final all = _texts(tester, stood);
            for (final (i, (text, its)) in all.indexed) {
              for (final (other, where) in all.skip(i + 1)) {
                final both = its.intersect(where);
                if (text == other || both.width <= 1 || both.height <= 1) {
                  continue;
                }
                final what = '"$text" through "$other"';
                through[what] = (through[what] ?? 0) + 1;
              }
            }
          }
          await done;
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
          through.removeWhere((_, looks) => looks < 2);
          expect(through, isEmpty, reason: '$size at $scale, ${how.name}');
        }
      }
    });
  }
}

/// Every line of text there is to read and that stands still, with where it is seen; and
/// where each of them [stood] at the last look.
List<(String, Rect)> _texts(
  WidgetTester tester,
  Map<RenderObject, Offset> stood,
) {
  final all = <(String, Rect)>[];
  for (final words in find.byType(RichText).evaluate()) {
    final box = words.renderObject! as RenderParagraph;
    final text = box.text.toPlainText();
    if (!box.hasSize || text.trim().isEmpty) continue;
    final at = box.localToGlobal(Offset.zero), was = stood[box];
    stood[box] = at;
    if (was == null || (at - was).distance > 0.6 || _shows(box) < 0.2) continue;
    final to = box.getTransformTo(null);
    for (final line in box.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: text.length),
    )) {
      // (Letters don't fill their line.)
      final letters = MatrixUtils.transformRect(to, line.toRect()).deflate(3);
      final seen = _inWindow(words, letters);
      if (seen.width > 0 && seen.height > 0) all.add((text, seen));
    }
  }
  return all;
}

/// How much of [box] shows, by everything it lies in.
double _shows(RenderObject box) {
  var shows = 1.0;
  for (RenderObject? r = box; r != null; r = r.parent) {
    shows *= switch (r) {
      RenderOpacity(:final opacity) => opacity,
      RenderAnimatedOpacity(:final opacity) => opacity.value,
      RenderOffstage(offstage: true) => 0,
      _ => 1,
    };
  }
  return shows;
}

/// The part of [its] that the windows show which [words] scroll in, as far as they are
/// open by now; or that shows them where they lie over the paper.
Rect _inWindow(Element words, Rect its) {
  var seen = its;
  words.visitAncestorElements((around) {
    final window = switch (around.widget) {
      final EdgeFade fade => () {
        final size = around.size!;
        return Offset.zero & Size(size.width, fade.edge(size.height));
      }(),
      WithPaper(:final window) => window,
      _ => null,
    };
    if (window != null) {
      final box = around.renderObject! as RenderBox;
      seen = seen.intersect(window.shift(box.localToGlobal(Offset.zero)));
    }
    return true;
  });
  return seen;
}
