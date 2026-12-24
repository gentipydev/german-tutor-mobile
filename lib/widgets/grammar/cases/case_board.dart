import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../grammar/case_board.dart';
import '../../../grammar/forms.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../exercise/form_cells.dart';
import '../../notebook/notebook_parts.dart';
import '../../speech_bubble.dart';
import '../../spoken_language.dart';
import '../stage/stage_change.dart';
import '../stage/stage_painter.dart';
import 'case_board_layout.dart';

/// The board of the three cases (2026-12-24): what a noun does in its
/// sentence, for a der-, a die- and a das-word at once.
///
/// - **Colour says which noun it is, and never changes:** "dem Hund" is as
///   blue as "der Hund". The cases have no colours.
/// - **The line says what the noun does:** none comes to a nominative, it ends
///   in an arrow at an accusative, in a point at a dative.
/// - **Only what changes is marked:** four of the nine forms differ from the
///   nominative; they are bold, with a line under the letters that changed.
/// - **The table is the control:** every cell is a button. Tapped, the marker
///   glides to it, the article and its noun travel to their places in the new
///   sentence, the verb changes and the line draws itself, all within [takes].
///   Of several quick taps the last one counts.
///
/// Opened for the first time in a visit it shows its idea once, by itself,
/// with one noun: der, den, dem ([shows]). The first touch ends that.
class CaseBoard extends StatefulWidget {
  const CaseBoard({
    super.key,
    required this.help,
    this.at,
    this.shows = false,
    this.onShown,
  });

  /// What the sentence means, in English (A0–A1).
  final bool help;

  /// The cell it opens at; null: "der Hund".
  final CaseCell? at;

  /// It shows its idea by itself, once this is true for the first time.
  final bool shows;

  /// It has begun to: once in a visit is enough.
  final VoidCallback? onShown;

  static const takes = Duration(milliseconds: 900);

  /// While it shows itself: how long the first sentence stands, and the second.
  static const holds = [
    Duration(milliseconds: 600),
    Duration(milliseconds: 1700),
  ];

  static const title = 'Fälle', titleEn = 'Cases';

  /// What a screen reader says of what opens it.
  static const opens = 'Alle Fälle zeigen', opensEn = 'Show all the cases';

  /// The board on a sheet from below, at the cell an exercise was about.
  static Future<void> open(
    BuildContext context, {
    required CaseCell at,
    required bool help,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.xs,
          Space.lg,
          Space.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeading(title, help: help ? titleEn : null),
            const SizedBox(height: Space.xs),
            CaseBoard(help: help, at: at),
          ],
        ),
      ),
    ),
  );

  @override
  State<CaseBoard> createState() => _CaseBoardState();
}

class _CaseBoardState extends State<CaseBoard> with TickerProviderStateMixin {
  /// The change to the cell that is shown.
  late final _run = AnimationController(
    vsync: this,
    duration: CaseBoard.takes,
    value: 1,
  );

  /// The marker's own way, as in the row of forms.
  late final _way = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );

  late CaseCell _cell =
      widget.at ?? const CaseCell(BoardNoun.dog, Case.nominative);
  CaseBoardLayout? _layout;
  Object? _laidFor;
  StageChange? _change;
  Rect? _from;
  Timer? _next;
  bool _shown = false, _touched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void didUpdateWidget(CaseBoard old) {
    super.didUpdateWidget(old);
    _show();
  }

  @override
  void dispose() {
    _next?.cancel();
    _run.dispose();
    _way.dispose();
    super.dispose();
  }

  /// der, den, dem: once, by itself.
  void _show() {
    if (!widget.shows || _shown || _touched) return;
    _shown = true;
    final tell = widget.onShown;
    if (tell != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tell());
    }
    if (context.reduceMotion) return;
    void to(Case kase, Duration after, [VoidCallback? then]) {
      _next = Timer(after, () {
        if (!mounted || _touched) return;
        _go(CaseCell(BoardNoun.dog, kase));
        then?.call();
      });
    }

    to(
      Case.accusative,
      CaseBoard.holds[0],
      () => to(Case.dative, CaseBoard.holds[1]),
    );
  }

  /// A finger is on it: from now on it is the learner's.
  void _touch() {
    _touched = true;
    _next?.cancel();
  }

  void _tap(CaseCell cell) {
    _touch();
    HapticFeedback.selectionClick();
    _go(cell);
  }

  void _go(CaseCell cell) {
    final layout = _layout;
    if (layout == null) return;
    final to = layout.frameOf(cell);
    // (Shown already: its line draws itself once more. Else from wherever the
    // sentence and the marker are by now.)
    final change = cell == _cell
        ? StageChange(null, to, layout.measure)
        : StageChange(_change!.caughtAt(_run.value), to, layout.measure);
    final from = Rect.lerp(
      _from ?? layout.rectOf(_cell),
      layout.rectOf(_cell),
      AppMotion.settle.transform(_way.value),
    );
    setState(() {
      _from = from;
      _cell = cell;
      _change = change;
    });
    if (context.reduceMotion) {
      _run.value = _way.value = 1;
      return;
    }
    unawaited(_run.forward(from: 0));
    unawaited(_way.forward(from: 0));
  }

  CaseBoardLayout _lay(BuildContext context, double width) {
    final text = context.text, scaler = MediaQuery.textScalerOf(context);
    final key = (width, text, scaler, widget.help);
    if (_layout == null || _laidFor != key) {
      _laidFor = key;
      final layout = _layout = CaseBoardLayout.of(
        width: width,
        text: text,
        scaler: scaler,
        help: widget.help,
      );
      _change = StageChange(null, layout.frameOf(_cell), layout.measure);
      _from = layout.rectOf(_cell);
    }
    return _layout!;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final layout = _lay(context, constraints.maxWidth);
      final scheme = context.colors, styles = layout.styles;
      Widget at(Rect box, Widget child) =>
          Positioned.fromRect(rect: box, child: child);
      Widget word(String word, TextStyle style, Color color) => Text(
        word,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: style.copyWith(color: color),
      );
      return Listener(
        onPointerDown: (_) => _touch(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.05),
              SpeechBubble.fillFor(scheme),
            ),
            borderRadius: BorderRadius.circular(CaseBoardLayout.radius),
          ),
          child: SizedBox.fromSize(
            size: layout.size,
            child: Stack(
              children: [
                at(layout.sentence, _sentence(context, layout)),
                at(
                  layout.reason,
                  ExcludeSemantics(child: _reason(context, layout)),
                ),
                for (final (i, kase) in Case.values.indexed)
                  at(
                    layout.asks[i],
                    ExcludeSemantics(
                      child: Column(
                        children: [
                          word(
                            CaseCell.asks[kase]!,
                            styles.ask,
                            scheme.onSurface,
                          ),
                          word(kase.de, styles.kase, scheme.onSurfaceVariant),
                        ],
                      ),
                    ),
                  ),
                for (final (i, noun) in BoardNoun.values.indexed)
                  at(
                    layout.nouns[i],
                    ExcludeSemantics(
                      child: word(noun.de, styles.noun, scheme.onSurface),
                    ),
                  ),
                for (final cell in CaseCell.all)
                  at(layout.rectOf(cell), _cellOf(cell, styles)),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: FormMarker(
                        from: [_from!],
                        to: layout.rectOf(_cell),
                        way: _way,
                        come: kAlwaysCompleteAnimation,
                        color: scheme.primary,
                        fills: false,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  /// The new sentence is read after a tap, with why its article is so.
  Widget _sentence(BuildContext context, CaseBoardLayout layout) {
    final de = german('${_cell.sentence} ${_cell.reason}');
    return Semantics(
      container: true,
      liveRegion: true,
      attributedLabel: widget.help ? de + english(' ${_cell.en}') : de,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _run,
          builder: (context, _) => CustomPaint(
            painter: StagePainter(
              pose: _change!.poseAt(_run.value),
              measure: layout.measure,
              colors: StageColors.of(context),
              tag: layout.styles.noun,
            ),
          ),
        ),
      ),
    );
  }

  Widget _reason(BuildContext context, CaseBoardLayout layout) => Align(
    alignment: Alignment.topLeft,
    child: AnimatedSwitcher(
      duration: context.motion(AppMotion.standard),
      // (One goes before the other comes: never two at once.)
      switchInCurve: const Interval(0.5, 1),
      switchOutCurve: const Interval(0.5, 1),
      layoutBuilder: (now, before) => Stack(children: [...before, ?now]),
      child: Column(
        key: ValueKey(_cell),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _cell.reason,
            style: layout.styles.reason.copyWith(color: context.colors.primary),
          ),
          if (widget.help)
            Text(
              _cell.en,
              style: layout.styles.english.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    ),
  );

  Widget _cellOf(CaseCell cell, CaseBoardStyles styles) => Semantics(
    container: true,
    button: true,
    selected: cell == _cell,
    attributedLabel: german(cell.spoken),
    onTap: () => _tap(cell),
    excludeSemantics: true,
    child: GestureDetector(
      key: ValueKey('case-${cell.noun.name}-${cell.kase.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _tap(cell),
      child: FormCellView(
        form: cell.article,
        article: cell.base,
        // (In the dark the articles' fills are deep already.)
        soft: context.theme.brightness == Brightness.dark ? 0.65 : 0.38,
        changed: cell.changed,
        style: styles.form.copyWith(
          fontWeight: cell.changed == null ? FontWeight.w400 : FontWeight.w700,
        ),
      ),
    ),
  );
}
