import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../grammar/rule_groups.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../speech_bubble.dart';
import '../../spoken_language.dart';
import '../stage/stage_timing.dart';
import 'cases_layout.dart';
import 'cases_view.dart';
import 'glimpse_line.dart';
import 'rule_tile.dart';
import 'rules_layout.dart';

/// A rule's tile was tapped: the rule, and how its tile is laid out.
typedef OpenRule = void Function(RuleEntry rule, RuleTileLayout tile);

/// Rules as tiles, each where [layout] has it. A tile is found by
/// `grammar-<key>`.
class RuleTiles extends StatelessWidget {
  const RuleTiles({
    super.key,
    required this.rules,
    required this.layout,
    required this.help,
    required this.onOpen,
    this.anchorOf,
    this.words = true,
    this.away,
  });

  final List<RuleEntry> rules;
  final TilesLayout layout;
  final bool help;
  final OpenRule onOpen;

  /// The key of a rule's [RuleTile], by which the page finds where it is.
  final GlobalKey Function(String rule)? anchorOf;

  /// False: the words are drawn by the group they stand in.
  final bool words;

  /// The rule whose words are on their way to its sentence, or back.
  final String? away;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: layout.size,
    child: Stack(
      children: [
        for (final (i, rule) in rules.indexed)
          Positioned.fromRect(
            rect: layout.boxes[i],
            child: KeyedSubtree(
              key: ValueKey('grammar-${rule.card.key}'),
              child: RuleTile(
                key: anchorOf?.call(rule.card.key),
                rule: rule,
                layout: layout.tiles[i],
                help: help,
                words: words && rule.card.key != away,
                onTap: () => onOpen(rule, layout.tiles[i]),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A group of rules on the page of the rules (2026-12-24).
///
/// Closed, it shows its name, a dot for each rule, and the words of all its
/// rules on a line or two. Open, a tile for each rule. It opens in place: the
/// words fly from the line into their tiles while the card grows and the tiles
/// come in under them, and back as it closes ([takes], the settle curve). What
/// flies stands above everything and catches no touch; a tap while something
/// moves counts. With reduce motion each state is there at once.
///
/// A screen reader hears "Verben, 1 von 5 sitzen", open or closed.
class RuleGroupCard extends StatefulWidget {
  const RuleGroupCard({
    super.key,
    required this.group,
    required this.rules,
    required this.open,
    required this.help,
    required this.onToggle,
    required this.onOpen,
    this.anchorOf,
    this.onOpened,
    this.away,
    this.board,
  });

  final RuleGroup group;
  final List<RuleEntry> rules;
  final bool open;

  /// English for a screen reader too (A0–A1).
  final bool help;
  final VoidCallback onToggle;
  final OpenRule onOpen;
  final GlobalKey Function(String rule)? anchorOf;

  /// It has opened, and stands.
  final VoidCallback? onOpened;

  /// The rule whose words are on their way to its sentence, or back.
  final String? away;

  /// The group opens with the board of the cases ("Fälle"); null: tiles alone.
  final CasesPage? board;

  static const takes = Duration(milliseconds: 520);

  /// What a screen reader says of a group: how many of its rules sit.
  static AttributedString labelOf(
    RuleGroup group,
    List<RuleEntry> rules, {
    required bool help,
  }) {
    final sit = rules.where((r) => r.standing.sits).length;
    final de = german('${group.de}, $sit von ${rules.length} sitzen');
    return help
        ? de + english(', ${group.en}, $sit of ${rules.length} mastered')
        : de;
  }

  @override
  State<RuleGroupCard> createState() => _RuleGroupCardState();
}

class _RuleGroupCardState extends State<RuleGroupCard>
    with SingleTickerProviderStateMixin {
  /// 0 closed, 1 open; on its way it is eased already.
  late final _way = AnimationController(
    vsync: this,
    duration: RuleGroupCard.takes,
    value: widget.open ? 1 : 0,
  );
  GroupLayout? _layout;
  CasesLayout? _cases;
  Object? _laidFor;

  /// It is open, and its words have landed.
  bool _stands = false;

  @override
  void didUpdateWidget(RuleGroupCard old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) _go();
  }

  @override
  void dispose() {
    _way.dispose();
    super.dispose();
  }

  void _go() {
    final to = widget.open ? 1.0 : 0.0;
    if (context.reduceMotion) {
      _way.value = to;
      _stands = widget.open;
      if (widget.open) widget.onOpened?.call();
      return;
    }
    _stands = false;
    unawaited(
      _way.animateTo(to, curve: AppMotion.settle).then((_) {
        if (!mounted || !widget.open || _way.value != 1) return;
        setState(() => _stands = true);
        widget.onOpened?.call();
      }),
    );
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    widget.onToggle();
  }

  GroupLayout _lay(BuildContext context, double width) {
    final text = context.text, scaler = MediaQuery.textScalerOf(context);
    final board = widget.board;
    final key = (width, text, scaler, widget.rules, board != null, board?.who);
    if (_layout == null || _laidFor != key) {
      _laidFor = key;
      _cases = null;
      _layout = GroupLayout.of(
        widget.group.de,
        widget.rules,
        width: width,
        text: text,
        scaler: scaler,
        place: board == null
            ? null
            : (width) => (_cases = CasesLayout.of(
                widget.rules,
                width: width,
                text: text,
                scaler: scaler,
                help: widget.help,
                who: board.who,
              )).tiles,
      );
    }
    return _layout!;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final layout = _lay(context, constraints.maxWidth);
      final scheme = context.colors;
      const corners = BorderRadius.all(Radius.circular(GroupLayout.radius));
      final header = _header(context, layout);
      final ruleTiles = RuleTiles(
        rules: widget.rules,
        layout: layout.tiles,
        help: widget.help,
        onOpen: widget.onOpen,
        anchorOf: widget.anchorOf,
        words: false,
      );
      final tiles = switch ((_cases, widget.board)) {
        (final layout?, final board?) => CasesView(
          layout: layout,
          help: widget.help,
          shows: _stands && board.shows,
          onShown: board.onShown,
          tiles: ruleTiles,
        ),
        _ => ruleTiles,
      };
      final words = IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: GroupWordsPainter(
              layout: layout,
              way: _way,
              ink: GlimpseInk.of(context),
              away: switch (widget.away) {
                final key? => widget.rules.indexWhere((r) => r.card.key == key),
                null => -1,
              },
            ),
          ),
        ),
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          color: SpeechBubble.fillFor(scheme),
          borderRadius: corners,
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
        // (Its own Material: the light of a tap stays in the card.)
        child: Material(
          type: MaterialType.transparency,
          borderRadius: corners,
          clipBehavior: Clip.antiAlias,
          child: AnimatedBuilder(
            animation: _way,
            builder: (context, _) {
              final t = _way.value;
              return SizedBox(
                width: layout.width,
                height: lerpDouble(layout.closed, layout.open, t),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      right: 0,
                      height: layout.header,
                      child: header,
                    ),
                    // Closed, a tap on its words opens it too.
                    if (!widget.open)
                      Positioned(
                        left: 0,
                        top: layout.header,
                        right: 0,
                        bottom: 0,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: _toggle,
                        ),
                      ),
                    if (t > 0)
                      Positioned(
                        left: layout.tilesAt.dx,
                        top: layout.tilesAt.dy,
                        child: Opacity(
                          opacity: GroupWordsPainter.tilesAt(t),
                          child: tiles,
                        ),
                      ),
                    Positioned(
                      left: 0,
                      top: 0,
                      width: layout.width,
                      height: layout.open,
                      child: ExcludeSemantics(child: words),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );

  Widget _header(BuildContext context, GroupLayout layout) => Semantics(
    container: true,
    button: true,
    expanded: widget.open,
    attributedLabel: RuleGroupCard.labelOf(
      widget.group,
      widget.rules,
      help: widget.help,
    ),
    onTap: _toggle,
    excludeSemantics: true,
    // (Its words fly, and the hand feels it: no light on it besides.)
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          GroupLayout.side,
          14,
          GroupLayout.side,
          4,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.group.de,
                style: GroupLayout.nameStyle(context.text)
                    .copyWith(color: context.colors.onSurface),
              ),
            ),
            const SizedBox(width: 12),
            RuleDots([for (final rule in widget.rules) rule.standing]),
          ],
        ),
      ),
    ),
  );
}

/// The words of a group's rules, wherever they are between the line (closed)
/// and their tiles (open): each word goes from its place in the one to its
/// place in the other and grows on the way, and its look turns from the
/// line's into the tile's.
class GroupWordsPainter extends CustomPainter {
  GroupWordsPainter({
    required this.layout,
    required this.way,
    required this.ink,
    this.away = -1,
  }) : super(repaint: way);

  final GroupLayout layout;

  /// 0: in the line; 1: on the tiles.
  final Animation<double> way;
  final GlimpseInk ink;

  /// The rule whose words somebody else draws just now; −1: none.
  final int away;

  /// How far the tiles have come in under the words, [t] of the way.
  static double tilesAt(double t) => StageTiming.smooth((t - 0.35) / 0.5);

  /// How far a word has the tile's look.
  static double lookAt(double t) => StageTiming.smooth(t / 0.4);

  /// Where piece [j] of rule [i] stands [t] of the way, by the line its
  /// letters stand on, and how large its letters are; null: the rule has no
  /// words on its tile.
  ({Offset base, double size})? at(int i, int j, double t) {
    final closed = layout.line[i], open = layout.tiles.tiles[i].words;
    if (open == null || j >= open.pieces.length) return null;
    final a =
        layout.lineAt[i] +
        closed.pieces[j].at +
        Offset(0, closed.bold.baseline);
    final b =
        layout.wordsAt(i) + open.pieces[j].at + Offset(0, open.bold.baseline);
    return (
      base: Offset.lerp(a, b, t)!,
      size: lerpDouble(closed.size, open.size, t)!,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = way.value, look = lookAt(t);
    for (final (i, closed) in layout.line.indexed) {
      if (i == away) continue;
      final open = layout.tiles.tiles[i].words;
      if (open == null) {
        // (Only a title: it is on the tile already, so here it just goes.)
        for (final piece in closed.pieces) {
          ink.paint(
            canvas,
            closed,
            piece,
            layout.lineAt[i] + piece.at,
            opacity: 1 - look,
          );
        }
        continue;
      }
      for (final (j, piece) in closed.pieces.indexed) {
        final now = at(i, j, t);
        if (now == null) continue;
        for (final (line, part, seen) in [
          (closed, piece, 1 - look),
          (open, open.pieces[j], look),
        ]) {
          final scale = now.size / line.size;
          ink.paint(
            canvas,
            line,
            part,
            now.base - Offset(0, line.bold.baseline * scale),
            scale: scale,
            opacity: seen,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(GroupWordsPainter old) =>
      !identical(old.layout, layout) ||
      old.way != way ||
      old.ink != ink ||
      old.away != away;
}
