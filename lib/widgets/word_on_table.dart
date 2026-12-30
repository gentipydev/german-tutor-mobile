import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../live/gpt_live_client.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'answer_chip.dart';
import 'notebook/notebook_parts.dart';
import 'one_after_other.dart';
import 'topics/word_drawings.dart';

/// The words a call teaches, each on a card for a moment ([hold]): its
/// drawing, if the topics have one, the word with its article, and what it
/// means. One at a time, each once a call, and nothing to tap: the
/// conversation goes on over it.
///
/// It lies in the learner's place under the tutor, over what stands there
/// otherwise, its [child]; the two take turns, one after the other. While the
/// place is [taken] the child has it: no card comes, and one that lies there
/// goes, to come back if nobody can have read it yet ([readIn]).
///
/// It keeps to the room it is given, at its lower left: the card is drawn a
/// little smaller ([cardLeast]) if that is enough; where it isn't, on a small
/// phone, the word stands on one line ([WordCard.slim]), and where not even
/// that could be read ([slimLeast]), none is shown.
class WordOnTable extends StatefulWidget {
  const WordOnTable({
    super.key,
    required this.words,
    this.taken = false,
    required this.child,
  });

  final Stream<LiveWord> words;

  /// The learner is saying something, or the page is; or the call is over.
  final bool taken;
  final Widget child;

  static const hold = Duration(seconds: 5);
  static const readIn = Duration(seconds: 2);

  /// How many words may wait for the one on the table. Of more, the oldest
  /// go: by their turn the conversation would be somewhere else.
  static const waiting = 2;

  static const cardLeast = 0.85, slimLeast = 0.7;

  @override
  State<WordOnTable> createState() => _WordOnTableState();
}

class _WordOnTableState extends State<WordOnTable> {
  late final StreamSubscription<LiveWord> _words;
  final _waiting = Queue<LiveWord>();
  final _shown = <String>{};
  LiveWord? _now;
  Timer? _next, _reading;

  @override
  void initState() {
    super.initState();
    _words = widget.words.listen(_onWord);
  }

  @override
  void didUpdateWidget(WordOnTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.taken == oldWidget.taken) return;
    final word = _now;
    if (widget.taken && word != null) {
      if (_reading?.isActive ?? false) {
        _shown.remove(word.full);
        _waiting.addFirst(word);
      }
      _clear();
    } else if (!widget.taken) {
      _turn();
    }
  }

  @override
  void dispose() {
    _words.cancel();
    _clear();
    super.dispose();
  }

  void _clear() {
    _next?.cancel();
    _reading?.cancel();
    _now = null;
  }

  void _onWord(LiveWord word) {
    if (_shown.contains(word.full) ||
        _waiting.any((w) => w.full == word.full)) {
      return;
    }
    _waiting.add(word);
    if (_waiting.length > WordOnTable.waiting) _waiting.removeFirst();
    if (_now == null) _show();
  }

  void _show() => setState(_turn);

  /// The next word's turn, once there is room for it; with none waiting, the
  /// table is cleared.
  void _turn() {
    _clear();
    if (widget.taken || _waiting.isEmpty) return;
    final word = _now = _waiting.removeFirst();
    _shown.add(word.full);
    _next = Timer(WordOnTable.hold, _show);
    _reading = Timer(WordOnTable.readIn, () {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final word = _now;
      final card = word == null ? null : _cardIn(context, room, word);
      return OneAfterOther(
        child: card == null
            ? KeyedSubtree(key: const ValueKey('no word'), child: widget.child)
            : Align(
                key: ValueKey(word!.full),
                alignment: Alignment.bottomLeft,
                child: card,
              ),
      );
    },
  );

  /// The [word]'s card as the [room] allows it; null: not at all.
  Widget? _cardIn(BuildContext context, BoxConstraints room, LiveWord word) {
    for (final (slim, least) in const [
      (false, WordOnTable.cardLeast),
      (true, WordOnTable.slimLeast),
    ]) {
      final height = WordCard.heightOf(context, slim: slim);
      final scale = math.min(1.0, room.maxHeight / height);
      if (scale < least) continue;
      return SizedBox(
        height: height * scale,
        child: FittedBox(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.maxWidth / scale),
            child: SizedBox(
              height: height,
              child: WordCard(word: word, slim: slim),
            ),
          ),
        ),
      );
    }
    return null;
  }
}

/// One word on the table: the topics' glass, its drawing drawing itself, the
/// word and its article, and its meaning under them. [slim], it is one line:
/// the word and its meaning beside each other, without the drawing.
class WordCard extends StatefulWidget {
  const WordCard({super.key, required this.word, this.slim = false});

  final LiveWord word;
  final bool slim;

  static const drawingSide = 52.0;
  static const radius = 20.0;
  static const _padding = EdgeInsets.symmetric(
    horizontal: Space.md,
    vertical: Space.sm + 2,
  );
  static const _slimPadding = EdgeInsets.symmetric(
    horizontal: Space.sm + 4,
    vertical: 6,
  );

  /// How tall it is, at the learner's text size.
  static double heightOf(BuildContext context, {bool slim = false}) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle? style) =>
        (scaler.scale(style!.fontSize!) * style.height!).ceilToDouble();
    if (slim) return _slimPadding.vertical + line(context.text.titleMedium);
    return _padding.vertical +
        math.max(
          drawingSide,
          line(context.text.titleLarge) + line(context.text.bodyMedium),
        );
  }

  @override
  State<WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<WordCard>
    with SingleTickerProviderStateMixin {
  late final _drawing = WordDrawings.of(widget.word.lemma);
  late final _draw = AnimationController(
    vsync: this,
    duration: WordDrawings.drawTime(_drawing),
  );
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    if (context.reduceMotion) {
      _draw.value = 1;
    } else {
      _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Container(
      padding: widget.slim ? WordCard._slimPadding : WordCard._padding,
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: BorderRadius.circular(WordCard.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(WordCard.radius),
        border: Border.all(color: glass.edge, width: glass.edgeWidth),
      ),
      child: widget.slim
          // (Longer than the line, it is drawn smaller, never cut.)
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                spacing: Space.sm + 4,
                children: [_word(context.text.titleMedium), ?_meaning],
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: Space.md,
              children: [
                if (_drawing case final drawing?)
                  SizedBox.square(
                    dimension: WordCard.drawingSide,
                    child: WordDrawingView(drawing: drawing, progress: _draw),
                  ),
                Flexible(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A long word is drawn smaller, never cut.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _word(context.text.titleLarge),
                        ),
                      ),
                      ?_meaning,
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _word(TextStyle? style) => Row(
    spacing: Space.sm,
    children: [
      if (widget.word.article case final article?) ArticleChip(article),
      GermanText(widget.word.lemma, style: style),
    ],
  );

  Widget? get _meaning => switch (widget.word.gloss) {
    final gloss? => Text(
      gloss,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.text.bodyMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
    null => null,
  };
}
