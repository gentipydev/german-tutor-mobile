import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notebook/notebook_models.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../widgets/hint_button.dart';
import '../widgets/notebook/marked_text.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/speech_bubble.dart';
import '../widgets/spoken_language.dart';
import 'chat_desk.dart';
import 'chat_words.dart';

/// A quiet line of the page's own, with its English for A0–A1.
class ChatNote extends StatelessWidget {
  const ChatNote(
    this.text, {
    super.key,
    required this.help,
    this.centred = false,
    this.live = false,
  });

  final Both text;
  final bool help, centred;

  /// Said by a screen reader as it comes.
  final bool live;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: live,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centred
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          GermanText(
            text.de,
            textAlign: centred ? TextAlign.center : null,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (help)
            HelpLine(text.en, textAlign: centred ? TextAlign.center : null),
        ],
      ),
    ),
  );
}

/// How wide a bubble may be, of the page.
const _share = 0.82;
const _corner = Radius.circular(18), _foot = Radius.circular(6);
const _inside = EdgeInsets.symmetric(horizontal: 14, vertical: 9);

/// What the learner wrote, on the right. Corrections come a moment later:
/// their words underlined, and small under the message how it is right. A tap on either says what it is about.
class LearnerBubble extends StatefulWidget {
  const LearnerBubble({
    super.key,
    required this.text,
    required this.tutor,
    this.marks = const [],
    this.help = false,
    this.room = 10,
    this.foot,
  });

  final String text;
  final List<CorrectionMark> marks;
  final Tutor tutor;
  final bool help;

  /// Above and under how it is right: a finger needs more than the words, which
  /// are 22 high.
  final double room;

  /// Under it: that it wasn't sent, and what now.
  final Widget? foot;

  @override
  State<LearnerBubble> createState() => _LearnerBubbleState();
}

class _LearnerBubbleState extends State<LearnerBubble> {
  /// The correction that is open, by its place among [LearnerBubble.marks].
  int? _open;

  void _toggle(CorrectionMark mark) {
    unawaited(HapticFeedback.selectionClick());
    final i = widget.marks.indexWhere(
      (m) => m.start == mark.start && m.key == mark.key && m.said == mark.said,
    );
    setState(() => _open = _open == i ? null : i);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final marks = MarkedText.split(widget.text, widget.marks);
    final open = switch (_open) {
      final i? when i >= 0 && i < widget.marks.length => widget.marks[i],
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FractionallySizedBox(
            widthFactor: _share,
            alignment: Alignment.centerRight,
            child: Align(
              alignment: Alignment.centerRight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: const BorderRadius.only(
                    topLeft: _corner,
                    topRight: _corner,
                    bottomLeft: _corner,
                    bottomRight: _foot,
                  ),
                ),
                child: Padding(
                  padding: _inside,
                  child: MarkedText(
                    text: widget.text,
                    marks: marks.inside,
                    onTap: _toggle,
                    quiet: true,
                    style: context.text.bodyMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.marks.isNotEmpty)
            FractionallySizedBox(
              widthFactor: _share,
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: Space.xs,
                children: [
                  for (final m in [...marks.inside, ...marks.under])
                    _Better(
                      mark: m,
                      room: widget.room,
                      onTap: () => _toggle(m),
                    ),
                ],
              ),
            ),
          if (open != null)
            FractionallySizedBox(
              widthFactor: _share,
              alignment: Alignment.centerRight,
              child: MarkCard(
                mark: open,
                tutor: widget.tutor,
                help: widget.help,
                why: true,
              ),
            ),
          ?widget.foot,
        ],
      ),
    );
  }
}

/// How it is right, small under the message; a tap says why.
class _Better extends StatelessWidget {
  const _Better({required this.mark, required this.room, required this.onTap});

  final CorrectionMark mark;
  final double room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    attributedLabel: german(ChatWords.better(mark.correct)),
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radii.sm),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: room),
        child: CorrectForm(mark.correct, small: true),
      ),
    ),
  );
}

/// What the tutor wrote, on the left, with "Antwort melden" beside it. While
/// it is still [coming], it grows as he writes; before its first word, three
/// dots.
class TutorBubble extends StatefulWidget {
  const TutorBubble({
    super.key,
    required this.text,
    required this.tutor,
    this.help = false,
    this.coming = false,
    this.reported = false,
    this.onReport,
  });

  final String text;
  final Tutor tutor;
  final bool help, coming, reported;

  /// Reports the answer; whether that worked. Null: it can't be (his first
  /// line is ours).
  final Future<bool> Function(ReportReason reason)? onReport;

  @override
  State<TutorBubble> createState() => _TutorBubbleState();
}

class _TutorBubbleState extends State<TutorBubble> {
  bool _asking = false, _busy = false, _failed = false;

  Future<void> _report(ReportReason reason) async {
    if (_busy) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _busy = true;
      _failed = false;
    });
    final kept = await widget.onReport!(reason);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !kept;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final words = widget.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * _share,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: SpeechBubble.fillFor(colors),
                      boxShadow: SpeechBubble.shadowsFor(colors),
                      borderRadius: const BorderRadius.only(
                        topLeft: _corner,
                        topRight: _corner,
                        bottomLeft: _foot,
                        bottomRight: _corner,
                      ),
                    ),
                    child: Padding(
                      padding: _inside,
                      child: words.isEmpty
                          ? const _Dots()
                          : Semantics(
                              attributedLabel: german(words),
                              excludeSemantics: true,
                              // (Selectable: a word can be looked up.)
                              child: SelectableText(
                                words,
                                textWidthBasis: TextWidthBasis.longestLine,
                                style: context.text.bodyMedium?.copyWith(
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              if (widget.onReport != null)
                Semantics(
                  button: true,
                  attributedLabel: german(ChatWords.report),
                  onTap: _ask,
                  excludeSemantics: true,
                  child: IconButton(
                    onPressed: _ask,
                    tooltip: ChatWords.report,
                    iconSize: 16,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                    icon: Icon(
                      widget.reported
                          ? Icons.flag_rounded
                          : Icons.outlined_flag_rounded,
                    ),
                  ),
                ),
            ],
          ),
          if (_asking) _question(context),
        ],
      ),
    );
  }

  void _ask() => setState(() {
    _asking = !_asking;
    _failed = false;
  });

  Widget _question(BuildContext context) {
    final help = widget.help;
    if (widget.reported) {
      return ChatNote(ChatWords.reported, help: help, live: true);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChatNote(
          _failed ? ChatWords.notReported : ChatWords.why,
          help: help,
          live: true,
        ),
        Wrap(
          children: [
            for (final (reason, words) in const [
              (ReportReason.wrong, ChatWords.wrong),
              (ReportReason.offensive, ChatWords.offensive),
              (ReportReason.other, ChatWords.other),
            ])
              HintButton(
                text: words.de,
                hint: help ? words.en : null,
                onPressed: () => unawaited(_report(reason)),
              ),
          ],
        ),
      ],
    );
  }
}

/// He is writing: three dots that breathe one after the other (still with
/// reduce motion).
class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      unawaited(_breath.repeat());
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 20,
      child: AnimatedBuilder(
        animation: _breath,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.colors.onSurfaceVariant.withValues(
                    alpha: _strength(_breath.value - i * 0.18),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  static double _strength(double at) {
    final t = at % 1;
    final up = t < 0.5 ? t * 2 : (1 - t) * 2;
    return 0.3 + 0.5 * Curves.easeInOut.transform(up);
  }
}
