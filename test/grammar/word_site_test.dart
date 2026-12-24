// Where a word of "Wortbau" is built (2026-12-23): its stem, large, and the
// places for its parts. Whatever is on it and wherever a tile is, its letters
// stand side by side and keep to the page; with all of its parts on it, it is the
// finished word to the last pixel; and so is a letter that got two dots.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/in_hand.dart';
import 'package:german_tutor_mobile/widgets/grammar/site_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_layout.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_site.dart';

import '../elsewhere.dart';
import 'word_ask.dart';

/// Short and long, with a part at every place there is, a small vowel and a
/// capital one, one letter and two.
final _asks = [
  wordOf('plural.noun', 'Ich lese zwei ___.', 'B[ü]ch[er]', [
    'Buchs',
    'Bucher',
  ])!,
  wordOf('plural.noun', 'Ich kaufe drei ___.', '[Ä]pfel', [
    'Apfels',
    'Apfeln',
  ])!,
  wordOf('plural.noun', 'Wir haben zwei ___.', 'Kind[er]', [
    'Kinds',
    'Kinden',
  ])!,
  wordOf('tense.participle', 'Wir haben schon Brot ___.', 'ein[ge]kauf[t]', [
    'geeinkauft',
    'einkauft',
  ])!,
  wordOf('tense.participle', 'Er hat bis zehn ___.', '[ge]schlaf[en]', [
    'schlafen',
    'geschlaft',
  ])!,
  wordOf('tense.participle', 'Wir haben gut ___.', 'zusammen[ge]arbeit[et]', [
    'zusammengearbeiten',
    'gezusammenarbeitet',
  ])!,
  wordOf('conjugation.stem_change', '___ du gut Deutsch?', 'Spr[i]chst', [
    'Sprechst',
    'Spricht',
  ])!,
  wordOf('conjugation.stem_change', 'Er ___ ein Buch.', 'l[ie]st', [
    'lest',
    'lese',
  ])!,
  wordOf('comparison.form', 'Heute ist es am ___.', 'k[ä]lt[esten]', [
    'kälter',
    'kalt',
  ])!,
];

TextStyle _bold(double size) =>
    ExerciseMetrics.answerStyle(AppTheme.light.textTheme, size);

WordSite _site(
  WordParts ask, {
  double width = 342,
  double least = 26,
  double most = double.infinity,
}) => WordSite.of(ask, style: _bold, width: width, least: least, most: most);

/// Every one of them, in the width of the smallest phone and of a large one, in
/// much height and in little.
Iterable<(WordSite, String)> get _sites sync* {
  for (final ask in _asks) {
    for (final width in [272.0, 327.0, 342.0, 382.0]) {
      for (final (most, least) in [
        (double.infinity, 26.0),
        (54.0, 26.0),
        (0.0, 38.0),
      ]) {
        yield (
          _site(ask, width: width, most: most, least: least),
          '${ask.word}, $width wide, $most high',
        );
      }
    }
  }
}

/// Every way it can stand: some of its parts on it, some places open, a tile
/// near one of those.
Iterable<SiteState> _states(WordParts ask) sync* {
  final parts = ask.parts.entries.toList();
  for (var some = 0; some < 1 << parts.length; some++) {
    final on = {
      for (final (i, MapEntry(:key, :value)) in parts.indexed)
        if (some & 1 << i != 0) key: value,
    };
    final free = {
      for (final tile in ask.tiles)
        for (final place in tile.places)
          if (!on.containsKey(place)) place,
    };
    yield SiteState(on: on);
    yield SiteState(on: on, open: free);
    for (final tile in ask.tiles) {
      for (final place in tile.places) {
        if (!free.contains(place)) continue;
        yield SiteState(on: on, open: free, near: {place: tile.text});
      }
    }
  }
}

/// What [paint] puts on a picture of [size], three times as large.
Future<Uint8List> _picture(
  WidgetTester tester,
  Size size,
  void Function(Canvas canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder)..scale(3));
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(
      (3 * size.width).ceil(),
      (3 * size.height).ceil(),
    );
    final data = await image.toByteData();
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  return bytes!;
}

/// How far apart two pictures are where they differ most (0–255).
int _apart(Uint8List a, Uint8List b) {
  expect(a.length, b.length);
  var most = 0;
  for (var i = 0; i < a.length; i++) {
    final d = (a[i] - b[i]).abs();
    if (d > most) most = d;
  }
  return most;
}

const _ink = Color(0xFF20242E);
const _colors = StageColors(
  ink: _ink,
  line: Color(0xFF3547C2),
  mark: Color(0xFFDDE0FF),
  onMark: Color(0xFF0A1060),
  paper: Color(0xFFFFFFFF),
  articles: {},
  shadows: [],
);
const ExerciseLook _look = (
  fill: Color(0xFFDDEBE4),
  edge: Color(0xFF4B8F77),
  ink: Color(0xFF0B2A20),
);

void main() {
  group('its letters', () {
    test('stand side by side, in the middle of its width, and never reach '
        'over it', () {
      for (final (site, why) in _sites) {
        for (final state in _states(site.ask)) {
          final frame = site.rest(state);
          for (var i = 1; i < frame.length; i++) {
            expect(
              frame[i].box.left,
              moreOrLessEquals(frame[i - 1].box.right, epsilon: 0.01),
              reason: why,
            );
          }
          final left = frame.first.box.left, right = frame.last.box.right;
          expect(left, greaterThanOrEqualTo(-0.01), reason: why);
          expect(left + right, moreOrLessEquals(site.width, epsilon: 0.01));
          expect(
            [for (final one in frame) one.text].join(),
            site.ask.made(state.on),
          );
        }
      }
    });

    test('are the finished word\'s, each exactly where it is in it, once all '
        'of its parts are on it', () {
      for (final (site, why) in _sites) {
        final WordParts(:word, :parts) = site.ask;
        final frame = site.rest(SiteState(on: parts));
        final left = (site.width - site.measure.width(word)) / 2;
        var n = 0;
        for (final one in frame) {
          expect(
            one.letters,
            moreOrLessEquals(
              left + site.measure.placeOf(word, n),
              epsilon: 0.01,
            ),
            reason: why,
          );
          n += one.text.length;
          expect(one.shown, 0);
        }
        expect(n, word.length);
      }
    });

    test('are as large as there is room for, and never smaller than the '
        'sentence they go into', () {
      final book = _asks.first;
      expect(_site(book).size, WordSite.largest);
      final low = _site(book, most: 54);
      expect(low.size, lessThan(WordSite.largest));
      expect(low.height, lessThanOrEqualTo(54));
      expect(_site(book, most: 0, least: 38).size, 38);
      // (Only a word that is too long for the page itself is.)
      for (final ask in _asks) {
        for (final width in [272.0, 342.0]) {
          final site = _site(ask, width: width, most: 0, least: 41);
          if (site.size >= 41) continue;
          final larger = _site(ask, width: width, least: site.size + 2);
          expect(larger.size, lessThanOrEqualTo(site.size + 1));
        }
      }
    });
  });

  group('its places', () {
    /// The places of [site] with nothing on it, all of them open.
    List<PlacedPiece> open(WordSite site, [Map<PartPlace, String>? near]) =>
        site
            .rest(
              SiteState(
                open: {for (final tile in site.ask.tiles) ...tile.places},
                near: near ?? const {},
              ),
            )
            .where((one) => one.piece.place != null)
            .toList();

    test('are beside the letters, or around the one that changes', () {
      for (final (site, why) in _sites) {
        final all = site.rest(
          SiteState(open: {for (final tile in site.ask.tiles) ...tile.places}),
        );
        for (final (i, one) in all.indexed) {
          final place = one.piece.place;
          if (place == null || site.hasDots && place == PartPlace.vowel) {
            continue;
          }
          final slot = site.slotOf(one).outerRect;
          expect(slot.height, moreOrLessEquals(0.9 * site.size, epsilon: 0.01));
          if (place == PartPlace.vowel) {
            expect(slot.left, lessThan(one.letters), reason: why);
            expect(slot.right, greaterThan(one.letters + one.wide));
          }
          for (final other in [
            if (i > 0) all[i - 1],
            if (i + 1 < all.length) all[i + 1],
          ]) {
            final letters = Rect.fromLTWH(
              other.letters,
              0,
              other.wide,
              site.height,
            );
            expect(slot.overlaps(letters), isFalse, reason: why);
          }
        }
      }
    });

    test('for two dots it is over the letter, and as narrow as they are', () {
      for (final (site, why) in _sites.where((s) => s.$1.hasDots)) {
        final one = WordSite.at(open(site), PartPlace.vowel);
        final slot = site.slotOf(one).outerRect;
        expect(slot.center.dx, moreOrLessEquals(one.box.center.dx));
        expect(slot.width, lessThanOrEqualTo(one.wide + 0.01), reason: why);
        expect(
          slot.width,
          greaterThan(Dots.size.width * site.size),
          reason: why,
        );
        // Over the letter's head, and within the line.
        final capital = one.text != one.text.toLowerCase();
        final head = site.baseline - (capital ? 0.68 : 0.5) * site.size;
        expect(slot.bottom, lessThanOrEqualTo(head), reason: why);
        expect(slot.top, greaterThan(-0.05 * site.size), reason: why);
      }
    });

    test('open for what comes near them, wide enough for it, and close '
        'again', () {
      for (final (site, why) in _sites) {
        for (final tile in site.ask.tiles) {
          for (final place in tile.places) {
            if (site.hasDots && place == PartPlace.vowel) continue;
            final shut = site.slotOf(WordSite.at(open(site), place));
            final wide = site.slotOf(
              WordSite.at(open(site, {place: tile.text}), place),
            );
            expect(wide.width, greaterThanOrEqualTo(shut.width - 0.01));
            expect(
              wide.width,
              greaterThan(site.measure.width(tile.text)),
              reason: why,
            );
          }
        }
      }
    });

    test('a tile sits in the middle of its place; one with two dots, on the '
        'letter\'s head', () {
      for (final (site, why) in _sites) {
        for (final tile in site.ask.tiles) {
          for (final place in tile.places) {
            final state = SiteState(
              open: {for (final tile in site.ask.tiles) ...tile.places},
              near: {place: tile.text},
            );
            final one = WordSite.at(site.rest(state), place);
            final seat = site.seatOf(place, state, tall: 52);
            final slot = site.slotOf(one);
            expect(seat.dx, moreOrLessEquals(slot.center.dx), reason: why);
            if (site.hasDots && place == PartPlace.vowel) {
              expect(seat.dy + 26, greaterThan(slot.center.dy), reason: why);
              expect(seat.dy, lessThan(slot.center.dy), reason: why);
            } else {
              expect(seat.dy, moreOrLessEquals(slot.center.dy), reason: why);
            }
          }
        }
      }
    });
  });

  group('two dots', () {
    test('make no letter wider', () {
      final measure = _site(_asks.first).measure;
      for (final (plain, dotted) in [
        ('a', 'ä'), ('o', 'ö'), ('u', 'ü'), //
        ('A', 'Ä'), ('O', 'Ö'), ('U', 'Ü'),
      ]) {
        expect(measure.width(dotted), moreOrLessEquals(measure.width(plain)));
      }
    });

    testWidgets('and their letter are the font\'s own, to the last pixel: '
        'there is nothing between them', (tester) async {
      final site = _site(_asks.first);
      final style = site.measure.style.copyWith(color: _ink);
      void write(Canvas canvas, String text, Offset at) =>
          TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: TextDirection.ltr,
            )
            ..layout()
            ..paint(canvas, at);
      const from = Offset(10, 10);
      for (final (plain, dotted) in [
        ('a', 'ä'), ('o', 'ö'), ('u', 'ü'), //
        ('A', 'Ä'), ('O', 'Ö'), ('U', 'Ü'),
      ]) {
        final wide = site.measure.width(dotted);
        final size = Size(wide + 20, site.height + 20);
        final whole = await _picture(
          tester,
          size,
          (canvas) => write(canvas, dotted, from),
        );
        final both = await _picture(tester, size, (canvas) {
          write(canvas, plain, from);
          SitePainter.paintDots(
            canvas,
            dotted,
            from +
                Offset(
                  wide / 2,
                  site.baseline - Dots.overOf(dotted) * site.size,
                ),
            site,
            _ink,
          );
        });
        // (Drawn on Linux their edges differ: it was 23 there.)
        expect(
          _apart(whole, both),
          lessThanOrEqualTo(madeHere ? 2 : 60),
          reason: dotted,
        );
        final letter = await _picture(
          tester,
          size,
          (canvas) => write(canvas, plain, from),
        );
        expect(_apart(whole, letter), greaterThan(200), reason: dotted);
      }
    });
  });

  group('what is drawn', () {
    /// [site] as it is in [state], everything at rest.
    SitePainter painter(
      WidgetTester tester,
      WordSite site,
      SiteState state, {
      double lights = 0,
      double flies = 0,
      SiteGoal? goal,
    }) {
      final row = SprungRow(tester)..stand(site.goals(state));
      addTearDown(row.dispose);
      return SitePainter(
        site: site,
        on: state.on,
        row: row,
        bodies: {
          for (final place in state.on.keys)
            place: () {
              final body = TileBody(tester);
              addTearDown(body.dispose);
              return body;
            }(),
        },
        origin: Offset.zero,
        small: 0.4,
        falls: const AlwaysStoppedAnimation(1),
        lights: AlwaysStoppedAnimation(lights),
        flies: AlwaysStoppedAnimation(flies),
        goal: () => goal!,
        colors: _colors,
        tile: _colors.line,
        look: _look,
      );
    }

    /// [word] in one piece where [site] has it.
    void whole(Canvas canvas, WordSite site, String word, Color ink) =>
        TextPainter(
            text: TextSpan(
              text: word,
              style: site.measure.style.copyWith(color: ink),
            ),
            textDirection: TextDirection.ltr,
          )
          ..layout()
          ..paint(
            canvas,
            Offset((site.width - site.measure.width(word)) / 2, 0),
          );

    testWidgets('of the finished word nothing shows that it had parts', (
      tester,
    ) async {
      for (final ask in _asks) {
        final site = _site(ask), size = Size(site.width, site.height);
        final built = await _picture(
          tester,
          size,
          (canvas) => painter(
            tester,
            site,
            SiteState(on: ask.parts),
          ).paint(canvas, size),
        );
        final word = await _picture(
          tester,
          size,
          (canvas) => whole(canvas, site, ask.word, _ink),
        );
        // (Letters are painted at quarters of a pixel.)
        expect(
          _apart(built, word),
          lessThanOrEqualTo(madeHere ? 90 : 150),
          reason: ask.word,
        );
      }
    });

    testWidgets('its light lies behind its parts only, all of their letters '
        'on it', (tester) async {
      for (final ask in _asks) {
        final site = _site(ask);
        final frame = site.rest(SiteState(on: ask.parts));
        for (final one in frame) {
          if (!ask.parts.containsKey(one.piece.place)) continue;
          final light = site.lightOf(one);
          expect(light.left, moreOrLessEquals(one.letters));
          expect(light.width, moreOrLessEquals(one.wide));
          // (As far down as the g of "ge" goes, and over the dots of "Ä".)
          expect(light.bottom, greaterThan(site.baseline + 0.2 * site.size));
          expect(
            light.top,
            lessThan(
              site.baseline -
                  (one.text == one.text.toLowerCase() ? 0.74 : 0.87) *
                      site.size,
            ),
          );
        }
        final around = site.around(frame);
        for (final one in frame) {
          final light = site.lightOf(one);
          expect(around.top, lessThan(light.top));
          expect(around.bottom, greaterThan(light.bottom));
          expect(around.left, lessThan(light.left));
          expect(around.right, greaterThan(light.right));
        }
      }
    });

    testWidgets('as it lands it is the word on its pill', (tester) async {
      for (final ask in _asks) {
        final site = _site(ask);
        final small = _bold(24);
        final word = TextPainter(
          text: TextSpan(
            text: ask.word,
            style: small.copyWith(color: _look.ink),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final pill = Rect.fromLTWH(20, 20, word.width + 28, 42);
        final at = pill.center - Offset(word.width, word.height) / 2;
        final scale = word.width / site.measure.width(ask.word);
        final StageMeasure(:baseline) = StageMeasure(style: small);
        final size = Size(pill.right + 20, 82);
        final landed = await _picture(
          tester,
          size,
          (canvas) => painter(
            tester,
            site,
            SiteState(on: ask.parts),
            flies: 1,
            goal: (
              pill: pill,
              at: at + Offset(0, baseline - scale * site.baseline),
              scale: scale,
            ),
          ).paint(canvas, Size(site.width, site.height)),
        );
        Future<Uint8List> stands([double aside = 0]) => _picture(tester, size, (
          canvas,
        ) {
          final box = RRect.fromRectAndRadius(pill, const Radius.circular(21));
          canvas
            ..drawRRect(box, Paint()..color = _look.fill)
            ..drawRRect(
              box.deflate(Hairline.state / 2),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = Hairline.state
                ..color = _look.edge,
            );
          word.paint(canvas, at + Offset(aside, 0));
        });
        double unlike(Uint8List a, Uint8List b) {
          var sum = 0;
          for (var i = 0; i < a.length; i++) {
            sum += (a[i] - b[i]).abs();
          }
          return sum / a.length;
        }

        // (Shrunk letters have softer edges than those set small: far less than
        // half a point's shift would make.)
        final there = await stands();
        expect(
          unlike(landed, there),
          lessThan(unlike(await stands(0.5), there) / 1.5),
          reason: ask.word,
        );
      }
    });
  });
}
