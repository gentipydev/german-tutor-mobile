import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../live/gpt_live_client.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'answer_chip.dart';
import 'notebook/notebook_parts.dart';
import 'topics/word_drawings.dart';

/// The words a call teaches, each on a card for a moment ([hold]): its
/// drawing, if the topics have one, the word with its article, and what it
/// means. One at a time, each once a call, and nothing to tap: the
/// conversation goes on over it.
///
/// It keeps to the room it is given, between the tutor and the captions:
/// where that is small the card is drawn smaller, and under [leastScale]
/// it isn't shown, as nobody could read it.
class WordOnTable extends StatefulWidget {
  const WordOnTable({super.key, required this.words});

  final Stream<LiveWord> words;

  static const hold = Duration(seconds: 5);

  /// How many words may wait for the one on the table. Of more, the oldest
  /// go: by their turn the conversation would be somewhere else.
  static const waiting = 2;

  static const leastScale = 0.7;

  @override
  State<WordOnTable> createState() => _WordOnTableState();
}

class _WordOnTableState extends State<WordOnTable> {
  late final StreamSubscription<LiveWord> _words;
  final _waiting = Queue<LiveWord>();
  final _shown = <String>{};
  LiveWord? _now;
  Timer? _next;

  @override
  void initState() {
    super.initState();
    _words = widget.words.listen(_onWord);
  }

  @override
  void dispose() {
    _words.cancel();
    _next?.cancel();
    super.dispose();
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

  /// The next word's turn; with none waiting, the table is cleared.
  void _show() {
    final word = _waiting.isEmpty ? null : _waiting.removeFirst();
    if (word != null) {
      _shown.add(word.full);
      _next = Timer(WordOnTable.hold, _show);
    }
    setState(() => _now = word);
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(AppMotion.enter),
    switchInCurve: AppMotion.settle,
    switchOutCurve: AppMotion.curve,
    child: switch (_now) {
      final word? => LayoutBuilder(
        key: ValueKey(word.full),
        builder: (context, room) {
          final height = WordCard.heightOf(context);
          final scale = math.min(1.0, room.maxHeight / height);
          if (scale < WordOnTable.leastScale) return const SizedBox.shrink();
          return SizedBox(
            height: height * scale,
            child: FittedBox(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: room.maxWidth / scale),
                child: SizedBox(
                  height: height,
                  child: WordCard(word: word),
                ),
              ),
            ),
          );
        },
      ),
      null => const SizedBox.shrink(),
    },
  );
}

/// One word on the table: the topics' glass, its drawing drawing itself, the
/// word and its article, and its meaning under them.
class WordCard extends StatefulWidget {
  const WordCard({super.key, required this.word});

  final LiveWord word;

  static const drawingSide = 52.0;
  static const radius = 20.0;
  static const _padding = EdgeInsets.symmetric(
    horizontal: Space.md,
    vertical: Space.sm + 2,
  );

  /// How tall it is, at the learner's text size.
  static double heightOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle? style) =>
        (scaler.scale(style!.fontSize!) * style.height!).ceilToDouble();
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
    final word = widget.word;
    return Container(
      padding: WordCard._padding,
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: BorderRadius.circular(WordCard.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(WordCard.radius),
        border: Border.all(color: glass.edge, width: glass.edgeWidth),
      ),
      child: Row(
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
                    child: Row(
                      spacing: Space.sm,
                      children: [
                        if (word.article case final article?)
                          ArticleChip(article),
                        GermanText(word.lemma, style: context.text.titleLarge),
                      ],
                    ),
                  ),
                ),
                if (word.gloss case final gloss?)
                  Text(
                    gloss,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
