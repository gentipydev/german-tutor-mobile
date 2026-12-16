import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../warmup/warm_up_items.dart';
import '../answer_chip.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/word_drawings.dart';
import 'warm_up_drawings.dart';

/// One thing of the warm-up, as a tile (2026-12-16): soft glass with a
/// hairline edge, as the topics' and the notebook's cards; its kind's small
/// line mark, drawing itself as the tile lands ([drawn]), and its name; then
/// what it gives, in German, with its English as the plan has it
/// ([WarmUpEnglish]).
///
/// A tap turns it about its upright axis, on the one settling curve, to its
/// meaning or an example, with a light haptic; another tap turns it back.
/// With reduce motion it changes at once. Two kinds answer in place instead:
/// a first sentence with several to pick from (the picked one takes the
/// accent's tint, and is the learner's), and a Probe whose answer is picked
/// from three cards (as in the topics' dialogue: the right one turns sage
/// and sends a ring of light; a wrong one fades and the right one shows).
///
/// A tile turned or answered once keeps a quiet "seen" edge ([seen]); when
/// all are seen, the page sends one ring of light over them ([ring]).
///
/// In the compact row it is [slim]: smaller words, and short lines that run
/// on one after another, so the row stays low.
class WarmUpTile extends StatefulWidget {
  const WarmUpTile({
    super.key,
    required this.item,
    required this.english,
    required this.tutorName,
    this.roomy = false,
    this.slim = false,
    this.seen = false,
    this.drawn = kAlwaysCompleteAnimation,
    this.ring,
    this.onTouched,
    this.onSeen,
    this.onPicked,
  });

  final WarmUpItem item;
  final WarmUpEnglish english;

  /// Whose question a Probe rehearses.
  final String tutorName;

  /// More room and larger words (A0).
  final bool roomy;

  /// The compact row's: low, to glance at.
  final bool slim;

  /// It was turned or answered before: its quiet edge.
  final bool seen;

  /// Its mark (and a word's drawing), drawing itself.
  final Animation<double> drawn;

  /// The ring of light that leaves it once, when every tile is seen.
  final Animation<double>? ring;

  /// Any tap on it: the tutor glances at it.
  final VoidCallback? onTouched;

  /// It was turned or answered (each time; the page keeps the first).
  final VoidCallback? onSeen;

  /// The learner picked their first sentence.
  final ValueChanged<int>? onPicked;

  static const radius = 16.0;
  static const turn = Duration(milliseconds: 520);

  /// Over the words that win a moment to think (B1's lifelines).
  static const gainTime = 'Zeit gewinnen';

  /// How strong the "seen" edge is, in the accent.
  static const seenEdge = 0.38;

  /// The name of [item]'s kind on its tile, and in English; null: none (a
  /// warm line needs no name).
  static (String, String?)? labelOf(WarmUpItem item) => switch (item) {
    CourageItem() => null,
    HowToItem() => ("So geht's", 'How it works'),
    FirstLineItem() => ('Erster Satz', 'First sentence'),
    RehearsalItem() => ('Probe', 'Practice run'),
    LifelinesItem() => ('Rettungssätze', 'Lifelines'),
    WordItem() => ('Wort', 'Word'),
    PhraseItem() => ('Satz', 'Phrase'),
    PatternItem() => ('Muster', 'Pattern'),
    StartersItem() => ('Satzanfänge', 'Sentence starters'),
    ExpressionItem() => ('Redemittel', null),
  };

  /// Whether a tap turns [item]'s tile (the others answer in place).
  static bool turns(WarmUpItem item) => switch (item) {
    FirstLineItem(:final choosing) => !choosing,
    RehearsalItem(:final mode) => mode != RehearsalMode.pick,
    _ => true,
  };

  @override
  State<WarmUpTile> createState() => _WarmUpTileState();
}

class _WarmUpTileState extends State<WarmUpTile> with TickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: WarmUpTile.turn,
  );

  /// The right answer's own ring of light (a Probe to pick).
  late final _right = AnimationController(
    vsync: this,
    duration: AppMotion.ring,
  );
  bool _back = false, _down = false;

  /// The card picked in a Probe; null: none yet.
  int? _answered;
  Timer? _ringTimer;

  WarmUpItem get _item => widget.item;
  WarmUpEnglish get _english => widget.english;

  @override
  void dispose() {
    _ringTimer?.cancel();
    _turn.dispose();
    _right.dispose();
    super.dispose();
  }

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  void _flip() {
    widget.onTouched?.call();
    if (!WarmUpTile.turns(_item)) return;
    unawaited(HapticFeedback.lightImpact());
    setState(() => _back = !_back);
    widget.onSeen?.call();
    if (context.reduceMotion) {
      _turn.value = _back ? 1 : 0;
    } else {
      unawaited(
        _turn.animateTo(
          _back ? 1 : 0,
          duration: WarmUpTile.turn,
          curve: AppMotion.settle,
        ),
      );
    }
  }

  void _choose(int index) {
    widget.onTouched?.call();
    unawaited(HapticFeedback.selectionClick());
    widget.onPicked?.call(index);
    widget.onSeen?.call();
  }

  void _answer(int index) {
    widget.onTouched?.call();
    if (_answered != null) return;
    final right = index == (_item as RehearsalItem).right;
    setState(() => _answered = index);
    widget.onSeen?.call();
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      if (!context.reduceMotion) {
        // The ring leaves once the card has turned sage.
        _ringTimer = Timer(const Duration(milliseconds: 170), () {
          if (mounted) unawaited(_right.forward(from: 0));
        });
      }
    } else {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  // ---- Words ------------------------------------------------------------------

  bool get _slim => widget.slim;

  TextStyle get _main => context.text.bodyMedium!.copyWith(
    color: context.colors.onSurface,
    fontSize: _slim ? 15 : null,
    height: _slim ? 1.35 : null,
  );

  TextStyle get _strong => context.text.titleMedium!.copyWith(
    color: context.colors.onSurface,
    fontSize: widget.roomy
        ? 17
        : _slim
        ? 15
        : 16,
    height: _slim ? 1.35 : null,
  );

  TextStyle get _name => context.text.labelMedium!.copyWith(
    color: context.colors.onSurfaceVariant,
  );

  TextStyle get _quiet => context.text.bodySmall!.copyWith(
    color: context.colors.onSurfaceVariant,
    fontSize: _english == WarmUpEnglish.small ? 12 : 14,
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
      if (said.en case final en?)
        Semantics(
          attributedLabel: english(en),
          excludeSemantics: true,
          child: Text(en, style: _quiet.copyWith(fontSize: 14)),
        ),
    ],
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

  Widget _gap([double? height]) =>
      SizedBox(height: height ?? (_slim ? 3 : Space.xs + 2));

  List<Widget> _spaced(Iterable<Widget> rows, [double? gap]) => [
    for (final (i, row) in rows.indexed) ...[if (i > 0) _gap(gap), row],
  ];

  /// "Emma:" over what the tutor asks; in a slim tile before it, on its
  /// line.
  Widget _asks(Said ask) => _slim
      ? Semantics(
          attributedLabel: german('${widget.tutorName}: ${ask.de}'),
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${widget.tutorName}:  ', style: _name),
                TextSpan(text: ask.de),
              ],
            ),
            style: _main,
          ),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GermanText('${widget.tutorName}:', style: _name),
            const SizedBox(height: 2),
            _said(ask),
          ],
        );

  /// A slim tile's short lines, one after another on a line (after
  /// [lead], a quiet word for what they are), wrapping as they must.
  Widget _run(Iterable<Said> lines, {String? lead, TextStyle? style}) => Wrap(
    spacing: Space.sm + 4,
    runSpacing: 2,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (lead != null) GermanText('$lead:', style: _name),
      for (final line in lines) GermanText(line.de, style: style ?? _main),
    ],
  );

  /// A ready answer, set in from a thin line in the accent: the learner's.
  Widget _answerTo(Said answer) => Container(
    margin: const EdgeInsets.only(top: Space.xs + 2),
    padding: const EdgeInsets.only(left: Space.sm + 2),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: context.colors.primary.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
    ),
    child: _said(answer, style: _strong),
  );

  // ---- The two sides ------------------------------------------------------------

  List<Widget> _front() {
    final item = _item;
    return switch (item) {
      CourageItem(:final line, :final more) => _spaced([
        _said(line, style: _strong),
        if (more != null) _said(more),
      ]),
      HowToItem(:final steps) => _spaced([
        for (final step in steps)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, right: Space.sm),
                child: SizedBox.square(
                  dimension: 20,
                  child: WarmUpDrawingView(
                    drawing: WarmUpDrawing.step(step.glyph),
                    progress: widget.drawn,
                    stroke: 1.3,
                  ),
                ),
              ),
              Expanded(child: _said(step.text)),
            ],
          ),
      ], Space.sm),
      FirstLineItem(:final choosing, :final variants, :final picked) =>
        choosing
            ? _spaced([
                for (final (i, variant) in variants.indexed)
                  _Variant(
                    said: variant,
                    picked: picked == i,
                    // On tap, a pick also shows what it means.
                    english: _english.onFront || picked == i
                        ? variant.en
                        : null,
                    small: _english == WarmUpEnglish.small,
                    style: _main,
                    onTap: () => _choose(i),
                  ),
              ], Space.sm)
            : [_said(item.line, style: _strong)],
      RehearsalItem(mode: RehearsalMode.shown, :final exchanges) => _spaced([
        for (final exchange in exchanges)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [_asks(exchange.ask), _answerTo(exchange.answer)],
          ),
      ], Space.sm + 2),
      RehearsalItem(mode: RehearsalMode.pick) => [
        _asks(item.question!),
        _gap(Space.sm),
        ..._spaced([
          for (final (i, answer) in item.answers.indexed)
            _PickCard(
              text: answer.de,
              look: _lookOf(i, item),
              ring: i == item.right && _answered == i ? _right : null,
              style: _main,
              onTap: _answered == null ? () => _answer(i) : null,
            ),
        ], Space.xs + 2),
        // Answered: what the right one means.
        if (_answered != null && item.answers[item.right].en != null) ...[
          _gap(),
          Semantics(
            attributedLabel: english(item.answers[item.right].en!),
            excludeSemantics: true,
            child: Text(
              item.answers[item.right].en!,
              style: _quiet.copyWith(fontSize: 14),
            ),
          ),
        ],
      ],
      RehearsalItem() => [
        _asks(item.question!),
        _gap(_slim ? Space.xs + 2 : Space.sm),
        ..._spaced([
          for (final starter in item.answers) _said(starter, style: _strong),
        ]),
      ],
      LifelinesItem(:final lines, :final gainTime) => [
        ..._spaced([for (final line in lines) _said(line, style: _strong)]),
        if (gainTime.isNotEmpty && _slim) ...[
          _gap(Space.xs + 2),
          _run(gainTime, lead: WarmUpTile.gainTime),
        ] else if (gainTime.isNotEmpty) ...[
          _gap(Space.sm),
          GermanText(WarmUpTile.gainTime, style: _name),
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
      StartersItem(:final starters) =>
        _slim
            ? [_run(starters, style: _strong)]
            : _spaced([
                for (final starter in starters) _said(starter, style: _strong),
              ]),
      ExpressionItem(:final expression) => [
        GermanText(expression.de, style: _strong),
      ],
    };
  }

  List<Widget> _backSide() {
    final item = _item;
    final shown = _english.onFront;
    return switch (item) {
      CourageItem(:final back) => [_pair(back)],
      HowToItem(:final back) => [_pair(back)],
      FirstLineItem(:final back, :final line) => _spaced([
        if (!shown && line.en != null) _meaning(line),
        _pair(back),
      ], Space.sm),
      RehearsalItem(mode: RehearsalMode.starters) => _spaced([
        _meaning(item.question!),
        for (final starter in item.answers) _meaning(starter),
      ]),
      RehearsalItem(:final back) => [if (back != null) _pair(back)],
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
    };
  }

  CardLook _lookOf(int i, RehearsalItem item) {
    final answered = _answered;
    if (answered == null) return CardLook.idle;
    if (i == item.right) {
      return answered == i ? CardLook.right : CardLook.reveal;
    }
    return CardLook.dimmed;
  }

  /// [child] with the topics' drawing of the word beside it, if there is
  /// one: small, drawing itself as the tile lands.
  Widget _withDrawing(String? drawing, Widget child) {
    if (!WordDrawings.knows(drawing)) return child;
    final size = widget.roomy ? 44.0 : 38.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: child),
        const SizedBox(width: Space.sm),
        SizedBox.square(
          dimension: size,
          child: WordDrawingView(
            drawing: drawing,
            progress: widget.drawn,
            stroke: 1.2,
          ),
        ),
      ],
    );
  }

  /// The mark and the kind's name over a side.
  Widget _side(List<Widget> rows) {
    final label = WarmUpTile.labelOf(_item);
    final mark = SizedBox.square(
      dimension: 18,
      child: WarmUpDrawingView(
        drawing: WarmUpDrawing.of(_item.mark),
        progress: widget.drawn,
        stroke: 1.25,
      ),
    );
    final head = label == null
        ? null
        : Row(
            children: [
              mark,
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
                            fontSize: _english == WarmUpEnglish.small ? 12 : 13,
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
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
    if (head == null) {
      // A warm line: its mark beside it, no name.
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 3), child: mark),
          const SizedBox(width: Space.sm),
          Expanded(child: body),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        SizedBox(height: _slim ? Space.xs : Space.sm - 2),
        body,
      ],
    );
  }

  AttributedString get _label {
    final german_ = german(_item.german.join(' '));
    final name = WarmUpTile.labelOf(_item)?.$1;
    return name == null ? german_ : german('$name: ') + german_;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final glass = AnswerChip.colorsFor(selected: false, scheme: scheme);
    final padding = EdgeInsets.symmetric(
      horizontal: widget.roomy ? Space.md : Space.md - 2,
      vertical: widget.roomy
          ? Space.sm + 6
          : _slim
          ? Space.sm + 2
          : Space.sm + 4,
    );
    final turns = WarmUpTile.turns(_item);
    final face = AnimatedContainer(
      duration: context.motion(AppMotion.standard),
      curve: AppMotion.settle,
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: BorderRadius.circular(WarmUpTile.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(WarmUpTile.radius),
        border: Border.all(
          color: widget.seen
              ? scheme.primary.withValues(alpha: WarmUpTile.seenEdge)
              : glass.edge,
          width: widget.seen ? Hairline.state : glass.edgeWidth,
        ),
      ),
    );
    Widget side(List<Widget> rows) => Padding(
      padding: padding,
      child: SizedBox(width: double.infinity, child: _side(rows)),
    );
    final Widget sides;
    if (!turns) {
      sides = Stack(
        children: [
          Positioned.fill(child: face),
          side(_front()),
        ],
      );
    } else {
      sides = AnimatedBuilder(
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
    }
    final tile = LightRing(
      progress: widget.ring ?? kAlwaysDismissedAnimation,
      color: context.tutorColors.success,
      radius: WarmUpTile.radius,
      reach: 10,
      child: sides,
    );
    if (!turns) {
      // Its own cards take the taps; a tap beside them still has the
      // tutor's eye.
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTap: widget.onTouched,
        child: tile,
      );
    }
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
            child: tile,
          ),
        ),
      ),
    );
  }
}

/// One of the first sentences to pick from: a quiet row of glass; picked,
/// it takes the accent's tint and ink and a thin accent edge (no badge), and
/// is the learner's.
class _Variant extends StatelessWidget {
  const _Variant({
    required this.said,
    required this.picked,
    required this.english,
    required this.small,
    required this.style,
    required this.onTap,
  });

  final Said said;
  final bool picked;

  /// The English under it; null: none shown.
  final String? english;
  final bool small;
  final TextStyle style;
  final VoidCallback onTap;

  static const radius = 12.0;

  @override
  Widget build(BuildContext context) {
    final colors = AnswerChip.colorsFor(
      selected: picked,
      scheme: context.colors,
    );
    final change = context.motion(AppMotion.standard);
    return Semantics(
      button: true,
      selected: picked,
      inMutuallyExclusiveGroup: true,
      attributedLabel: german(said.de),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: AnimatedContainer(
          duration: change,
          curve: AppMotion.settle,
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm + 4,
            vertical: Space.sm - 2,
          ),
          decoration: BoxDecoration(
            color: colors.fill,
            borderRadius: BorderRadius.circular(radius),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: colors.edge, width: colors.edgeWidth),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedDefaultTextStyle(
                duration: change,
                curve: AppMotion.settle,
                style: style.copyWith(color: colors.ink),
                child: Text(said.de),
              ),
              if (english case final en?)
                Text(
                  en,
                  style: context.text.bodySmall?.copyWith(
                    color: picked
                        ? colors.ink
                        : context.colors.onSurfaceVariant,
                    fontSize: small ? 12 : 14,
                    height: 1.3,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of a Probe's three answers: the topics' reply card (its colours for
/// each [CardLook], its hairline, its ring of light), as wide as the tile,
/// its words wrapping.
class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.text,
    required this.look,
    required this.style,
    this.ring,
    this.onTap,
  });

  final String text;
  final CardLook look;
  final TextStyle style;
  final Animation<double>? ring;
  final VoidCallback? onTap;

  static const radius = 12.0;
  static const _dimmed = 0.42;

  @override
  Widget build(BuildContext context) {
    final colors = PlacementCard.colorsFor(
      look,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    final change = context.motion(AppMotion.standard);
    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      attributedLabel: german(text),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: look == CardLook.dimmed ? _dimmed : 1,
          duration: change,
          curve: AppMotion.settle,
          child: LightRing(
            progress: ring ?? kAlwaysDismissedAnimation,
            color: context.tutorColors.success,
            radius: radius,
            reach: 8,
            child: AnimatedContainer(
              duration: change,
              curve: AppMotion.settle,
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.sm + 4,
                vertical: Space.sm,
              ),
              decoration: BoxDecoration(
                color: colors.fill,
                borderRadius: BorderRadius.circular(radius),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: colors.edge, width: colors.edgeWidth),
              ),
              child: AnimatedDefaultTextStyle(
                duration: change,
                curve: AppMotion.settle,
                style: style.copyWith(color: colors.ink),
                child: Text(text),
              ),
            ),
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
