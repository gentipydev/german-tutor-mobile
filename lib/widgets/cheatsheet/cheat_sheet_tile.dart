import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../cheatsheet/cheat_sheet_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import '../topics/word_drawings.dart';
import 'cheat_sheet_drawings.dart';

/// One thing of the Spickzettel, as a tile (2026-12-16): soft glass with a
/// hairline edge, as the topics' and the notebook's cards; its kind's small
/// line mark and its name; then what it gives, in German, with its English
/// as the plan has it ([SheetEnglish]).
///
/// A tap turns it about its upright axis, on the one settling curve, to its
/// meaning or an example, with a light haptic; another tap turns it back.
/// With reduce motion it changes at once.
///
/// (Until 2026-12-17 it was also the tile of the warm-up's page before a
/// call, with what only that page used: a slim and a roomy shape, a "seen"
/// edge and its ring of light, sentences and answers picked in place.)
class CheatSheetTile extends StatefulWidget {
  const CheatSheetTile({super.key, required this.item, required this.english});

  final CheatSheetItem item;
  final SheetEnglish english;

  static const radius = 16.0;
  static const turn = Duration(milliseconds: 520);

  /// Over the words that win a moment to think (B1's lifelines).
  static const gainTime = 'Zeit gewinnen';

  /// The name of [item]'s kind on its tile, and in English.
  static (String, String?) labelOf(CheatSheetItem item) => switch (item) {
    FirstLineItem() => ('Erster Satz', 'First sentence'),
    LifelinesItem() => ('Rettungssätze', 'Lifelines'),
    WordItem() => ('Wort', 'Word'),
    PhraseItem() => ('Satz', 'Phrase'),
    PatternItem() => ('Muster', 'Pattern'),
    StartersItem() => ('Satzanfänge', 'Sentence starters'),
    ExpressionItem() => ('Redemittel', null),
    SentencesItem(:final name) || PartItem(:final name) => (name.de, name.en),
  };

  @override
  State<CheatSheetTile> createState() => _CheatSheetTileState();
}

class _CheatSheetTileState extends State<CheatSheetTile>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: CheatSheetTile.turn,
  );
  bool _back = false, _down = false;

  CheatSheetItem get _item => widget.item;
  SheetEnglish get _english => widget.english;

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  void _flip() {
    unawaited(HapticFeedback.lightImpact());
    setState(() => _back = !_back);
    if (context.reduceMotion) {
      _turn.value = _back ? 1 : 0;
    } else {
      unawaited(
        _turn.animateTo(
          _back ? 1 : 0,
          duration: CheatSheetTile.turn,
          curve: AppMotion.settle,
        ),
      );
    }
  }

  // ---- Words ------------------------------------------------------------------

  TextStyle get _main =>
      context.text.bodyMedium!.copyWith(color: context.colors.onSurface);

  TextStyle get _strong => context.text.titleMedium!.copyWith(
    color: context.colors.onSurface,
    fontSize: 16,
  );

  TextStyle get _name => context.text.labelMedium!.copyWith(
    color: context.colors.onSurfaceVariant,
  );

  TextStyle get _quiet => context.text.bodySmall!.copyWith(
    color: context.colors.onSurfaceVariant,
    fontSize: _english == SheetEnglish.small ? 12 : 14,
    height: 1.3,
  );

  /// The English under a German line, where the plan shows it there.
  Widget? _under(String? en) => en == null || !_english.onFront
      ? null
      : Semantics(
          attributedLabel: english(en),
          excludeSemantics: true,
          child: Text(en, style: _quiet),
        );

  /// A German line with its English, where the plan shows that on the
  /// front: beside it when both fit on one line (as a phrase book sets
  /// them), else under it.
  Widget _said(Said said, {TextStyle? style}) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.md,
      children: [
        GermanText(said.de, style: style ?? _main),
        ?_under(said.en),
      ],
    ),
  );

  /// On a back: an example or a line in German with its English, whatever
  /// the plan (a back is where a meaning goes).
  Widget _pair(Said said) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      GermanText(said.de, style: _main),
      if (said.en case final en? when _english != SheetEnglish.never)
        Semantics(
          attributedLabel: english(en),
          excludeSemantics: true,
          child: Text(en, style: _quiet.copyWith(fontSize: 14)),
        ),
    ],
  );

  /// Something they are asked for, and what it is, as a form has them.
  Widget _fact(String fact, Said what) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.md,
      children: [
        GermanText(fact, style: _strong),
        Text(
          _english.onFront && what.en != what.de
              ? '${what.de} · ${what.en}'
              : what.de,
          style: _quiet,
        ),
      ],
    ),
  );

  /// On a back: what a German line means, in the accent's ink, as the
  /// topics' cards say it.
  Widget _meaning(Said said) => Semantics(
    attributedLabel: english(said.en ?? said.de),
    excludeSemantics: true,
    child: Text(
      said.en ?? said.de,
      style: _main.copyWith(color: context.colors.primary),
    ),
  );

  Widget _gap([double? height]) => SizedBox(height: height ?? Space.xs + 2);

  List<Widget> _spaced(Iterable<Widget> rows, [double? gap]) => [
    for (final (i, row) in rows.indexed) ...[if (i > 0) _gap(gap), row],
  ];

  // ---- The two sides ------------------------------------------------------------

  List<Widget> _front() {
    final item = _item;
    return switch (item) {
      FirstLineItem(:final line) => [_said(line, style: _strong)],
      LifelinesItem(:final lines, :final gainTime) => [
        ..._spaced([for (final line in lines) _said(line, style: _strong)]),
        if (gainTime.isNotEmpty) ...[
          _gap(Space.sm),
          GermanText(CheatSheetTile.gainTime, style: _name),
          _gap(),
          ..._spaced([for (final line in gainTime) _said(line)]),
        ],
      ],
      WordItem(:final article, :final word, :final drawing) => [
        _withDrawing(
          drawing,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.sm,
                runSpacing: Space.xs,
                children: [
                  GermanText(word.de, style: _strong),
                  ArticleChip(article),
                ],
              ),
              ?_under(word.en),
            ],
          ),
        ),
      ],
      PhraseItem(:final phrase, :final drawing) => [
        _withDrawing(drawing, _said(phrase, style: _strong)),
      ],
      PatternItem(:final rule) => [_said(rule, style: _strong)],
      StartersItem(:final starters) => _spaced([
        for (final starter in starters) _said(starter, style: _strong),
      ]),
      ExpressionItem(:final expression) => [
        GermanText(expression.de, style: _strong),
      ],
      SentencesItem(:final lines) => _spaced([
        for (final line in lines) _said(line, style: _strong),
      ]),
      PartItem(:final facts) => _spaced([
        for (final (fact, what) in facts) _fact(fact, what),
      ]),
    };
  }

  List<Widget> _backSide() {
    final item = _item;
    final shown = _english.onFront;
    return switch (item) {
      FirstLineItem(:final back, :final line) => _spaced([
        if (!shown && line.en != null) _meaning(line),
        _pair(back),
      ], Space.sm),
      LifelinesItem(:final lines, :final gainTime, :final back) =>
        shown
            ? [_pair(back)]
            : _spaced([
                for (final line in [...lines, ...gainTime]) _meaning(line),
              ]),
      WordItem(:final word, :final example) => _spaced([
        if (!shown) _meaning(word),
        _pair(example),
      ], Space.sm),
      PhraseItem(:final phrase, :final example) => _spaced([
        if (!shown) _meaning(phrase),
        _pair(example),
      ], Space.sm),
      PatternItem(:final rule, :final example, :final moved) => _spaced([
        if (!shown && rule.en != null) _meaning(rule),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Moved(example.de, moved: moved, style: _main),
            if (example.en case final en?)
              Semantics(
                attributedLabel: english(en),
                excludeSemantics: true,
                child: Text(en, style: _quiet.copyWith(fontSize: 14)),
              ),
          ],
        ),
      ], Space.sm),
      StartersItem(:final starters) => _spaced([
        for (final starter in starters) _meaning(starter),
      ]),
      ExpressionItem(:final example) => [GermanText(example.de, style: _main)],
      SentencesItem(:final lines, :final back) =>
        _english == SheetEnglish.onTap
            ? _spaced([for (final line in lines) _meaning(line)])
            : [_pair(back)],
      PartItem(:final back) => [_pair(back)],
    };
  }

  /// [child] with the topics' drawing of the word beside it, if there is
  /// one: small.
  Widget _withDrawing(String? drawing, Widget child) {
    if (!WordDrawings.knows(drawing)) return child;
    const size = 38.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: child),
        const SizedBox(width: Space.sm),
        SizedBox.square(
          dimension: size,
          child: WordDrawingView(drawing: drawing, stroke: 1.2),
        ),
      ],
    );
  }

  /// The mark and the kind's name over a side.
  Widget _side(List<Widget> rows) {
    final label = CheatSheetTile.labelOf(_item);
    final head = Row(
      children: [
        SizedBox.square(
          dimension: 18,
          child: SheetDrawingView(
            drawing: SheetDrawing.of(_item.mark),
            stroke: 1.25,
          ),
        ),
        const SizedBox(width: Space.xs + 2),
        Flexible(
          child: Text.rich(
            TextSpan(
              text: label.$1,
              children: [
                if (label.$2 case final en? when _english.onFront)
                  TextSpan(
                    text: '  ·  $en',
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: _english == SheetEnglish.small ? 12 : 13,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        const SizedBox(height: Space.sm - 2),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: rows,
        ),
      ],
    );
  }

  AttributedString get _label =>
      german('${CheatSheetTile.labelOf(_item).$1}: ') +
      german(_item.german.join(' '));

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    const padding = EdgeInsets.symmetric(
      horizontal: Space.md - 2,
      vertical: Space.sm + 4,
    );
    final face = Container(
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: BorderRadius.circular(CheatSheetTile.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(CheatSheetTile.radius),
        border: Border.all(color: glass.edge, width: glass.edgeWidth),
      ),
    );
    Widget side(List<Widget> rows) => Padding(
      padding: padding,
      child: SizedBox(width: double.infinity, child: _side(rows)),
    );
    final sides = AnimatedBuilder(
      animation: _turn,
      builder: (context, _) {
        final angle = _turn.value * math.pi;
        final showsBack = angle > math.pi / 2;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..rotateY(angle),
          child: Stack(
            children: [
              Positioned.fill(child: face),
              // Both sides keep their room: the taller sets the tile's.
              Visibility(
                visible: !showsBack,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: side(_front()),
              ),
              Visibility(
                visible: showsBack,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(math.pi),
                  child: side(_backSide()),
                ),
              ),
            ],
          ),
        );
      },
    );
    return Semantics(
      button: true,
      attributedLabel: _label,
      attributedHint: german('Umdrehen'),
      excludeSemantics: true,
      onTap: _flip,
      child: Listener(
        onPointerDown: (_) => _press(true),
        onPointerUp: (_) => _press(false),
        onPointerCancel: (_) => _press(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _flip,
          child: AnimatedScale(
            scale: _down ? 0.98 : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: sides,
          ),
        ),
      ),
    );
  }
}

/// A pattern's example, the word the pattern moves in the accent's ink.
class _Moved extends StatelessWidget {
  const _Moved(this.text, {required this.moved, required this.style});

  final String text, moved;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final at = text.lastIndexOf(moved);
    return Semantics(
      attributedLabel: german(text),
      excludeSemantics: true,
      child: at < 0
          ? Text(text, style: style)
          : Text.rich(
              TextSpan(
                style: style,
                children: [
                  TextSpan(text: text.substring(0, at)),
                  TextSpan(
                    text: moved,
                    style: TextStyle(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(text: text.substring(at + moved.length)),
                ],
              ),
            ),
    );
  }
}
