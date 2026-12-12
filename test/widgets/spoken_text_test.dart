import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';

const _text = 'Perfekt… dann starten wir ganz entspannt von Grund auf.';

Future<void> _show(
  WidgetTester tester, {
  ValueNotifier<int>? said,
  bool reduceMotion = false,
  double width = 300,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: said == null
              ? const Text(_text, textAlign: TextAlign.center)
              : SpokenText(_text, said: said, textAlign: TextAlign.center),
        ),
      ),
    ),
  ),
);

/// Each word's ink alpha, in order (the spaces between them left out).
List<double> _alphas(WidgetTester tester) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.byType(RichText).first,
  );
  final alphas = <double>[];
  paragraph.text.visitChildren((span) {
    if (span is TextSpan &&
        span.text != null &&
        span.text!.trim().isNotEmpty &&
        span.text!.replaceAll(' ', '').isNotEmpty) {
      alphas.add(span.style!.color!.a);
    }
    return true;
  });
  return alphas;
}

void main() {
  test('its words: split at spaces and no-break spaces', () {
    expect(SpokenText.words(_text), [
      'Perfekt…',
      'dann',
      'starten',
      'wir',
      'ganz',
      'entspannt',
      'von',
      'Grund',
      'auf.',
    ]);
    expect(SpokenText.words('loslegen – ganz'), ['loslegen', '–', 'ganz']);
  });

  testWidgets('its text is the line unchanged, laid out exactly as plain '
      'text', (tester) async {
    await _show(tester);
    final plain = tester.getSize(find.byType(RichText));
    final said = ValueNotifier(0);
    addTearDown(said.dispose);
    await _show(tester, said: said);
    expect(find.text(_text), findsOneWidget);
    expect(tester.getSize(find.byType(RichText)), plain);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    expect(paragraph.text.toPlainText(), _text);
  });

  testWidgets('unsaid words wait faint; each lights up as it is said', (
    tester,
  ) async {
    final said = ValueNotifier(0);
    addTearDown(said.dispose);
    await _show(tester, said: said);
    final ink = AppTheme.light.colorScheme.onSurface.a;
    expect(
      _alphas(tester),
      everyElement(closeTo(ink * SpokenText.waiting, 0.01)),
    );

    said.value = 2;
    await tester.pump(); // (its first frame starts the light)
    await tester.pump(const Duration(milliseconds: 60));
    // On its way: brighter than waiting, not yet lit.
    final midway = _alphas(tester);
    expect(midway[0], greaterThan(ink * SpokenText.waiting + 0.05));
    expect(midway[2], closeTo(ink * SpokenText.waiting, 0.01));
    await tester.pump(const Duration(milliseconds: 400));
    final lit = _alphas(tester);
    expect(lit[0], closeTo(ink, 0.01));
    expect(lit[1], closeTo(ink, 0.01));
    expect(lit.skip(2), everyElement(closeTo(ink * SpokenText.waiting, 0.01)));

    // Cut short: the rest sweeps in.
    said.value = SpokenText.words(_text).length;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(_alphas(tester), everyElement(closeTo(ink, 0.01)));

    // Said afresh: unlit at once.
    said.value = 0;
    await tester.pump();
    expect(
      _alphas(tester),
      everyElement(closeTo(ink * SpokenText.waiting, 0.01)),
    );
  });

  testWidgets('with reduce motion each word lights at once', (tester) async {
    final said = ValueNotifier(0);
    addTearDown(said.dispose);
    await _show(tester, said: said, reduceMotion: true);
    said.value = 3;
    await tester.pump();
    final ink = AppTheme.light.colorScheme.onSurface.a;
    final alphas = _alphas(tester);
    expect(alphas.take(3), everyElement(closeTo(ink, 0.01)));
    expect(alphas[3], closeTo(ink * SpokenText.waiting, 0.01));
  });
}
