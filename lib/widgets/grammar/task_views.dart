import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../grammar/rule_task.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'rule_words.dart';
import 'stage/rule_scene_view.dart';
import 'stage/signed_sentence.dart';
import 'stage/stage_timing.dart';

/// Schreiben (2026-12-21): a rule's word or sentence written by the learner,
/// after they have picked it and built it. The sentence with its gap on its
/// paper, the word's plain form beside the gap, and what it means; a line to
/// write on, and ä ö ü ß for a keyboard that hides them.
///
/// Right: the finished sentence shows its rule and the page goes on by itself.
/// A slip, or a word that isn't known to be wrong, gets a second try with a
/// first letter; a form that is wrong is told why. Capital letters don't count.
class WriteTaskView extends StatefulWidget {
  const WriteTaskView({
    super.key,
    required this.task,
    required this.rule,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final RuleTask task;

  /// The rule it tests: for why a wrong form is wrong.
  final String rule;

  /// English under the German (A0–A1). What the sentence means is in English at
  /// every level: without it more than one word would fit.
  final bool help;

  /// The order the words to use stand in.
  final int seed;
  final StepCues cues;

  /// Known; nearly (a slip first, or never sure whether it was right); or not.
  final ValueChanged<Recall> onAnswer;

  static const check = 'Prüfen';

  /// After two tries of which neither is known to be right or wrong: the word
  /// that was meant; the same words in another order.
  static const meant = 'Gesucht war';
  static const meantEn = 'The word we were looking for';
  static const orders =
      'Manchmal geht auch eine andere Reihenfolge. Hier üben wir diese.';
  static const ordersEn =
      'Sometimes another order works, too. Here we practise this one.';

  @override
  State<WriteTaskView> createState() => _WriteTaskViewState();
}

class _WriteTaskViewState extends State<WriteTaskView>
    with TickerProviderStateMixin, StepTimers {
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(3));
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _help = GlobalKey();
  bool _begun = false, _waiting = false;

  /// What was tried first, where that isn't known to be right or wrong, and what
  /// helps with the second try.
  String? _tried;
  Written? _first;
  RuleReason? _look;

  /// How it went; null while open.
  Recall? _result;
  RuleReason? _why;

  /// What the second try was where that isn't known either: it ends without a
  /// word on whether it was right.
  Written? _unclear;

  RuleTask get _task => widget.task;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(WriteTaskView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    } else if (!widget.cues.active && old.cues.active) {
      _focus.unfocus();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    // The keyboard comes once the page stands. (Not for a screen reader, which
    // reads what to do first.)
    if (!MediaQuery.accessibleNavigationOf(context)) {
      after(context.motion(TopicTiming.cardIn), () {
        if (_result == null) _focus.requestFocus();
      });
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _in.dispose();
    _ring.dispose();
    _sign.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _check() {
    final typed = _text.text.trim();
    if (_result != null || typed.isEmpty) return;
    if (typed == _tried) {
      // (Tapped twice, or nothing changed: the help is there to be read.)
      _focus.requestFocus();
      _showHelp();
      return;
    }
    final (:how, :why) = _task.judge(typed, rule: widget.rule);
    switch (how) {
      case Written.right:
        // (Another order first may have been right as well.)
        _end(_first == Written.unsure ? Recall.nearly : Recall.knew);
      case Written.wrong:
        _end(Recall.notYet, why: why);
      case Written.other || Written.unsure when _first == null:
        unawaited(HapticFeedback.selectionClick());
        setState(() {
          _tried = typed;
          _first = how;
          _look = _task.look(typed);
        });
        _focus.requestFocus();
        _showHelp();
      case Written.other || Written.unsure:
        _end(Recall.nearly, unclear: how);
    }
  }

  /// The help in sight, above the keyboard.
  void _showHelp() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_help.currentContext case final help? when help.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          help,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: context.motion(AppMotion.ring),
        ),
      );
    }
  });

  /// It is answered ("Weiß nicht" is, too).
  void _end(Recall result, {RuleReason? why, Written? unclear}) {
    if (_result != null) return;
    _focus.unfocus();
    setState(() {
      _result = result;
      _why = why;
      _unclear = unclear;
    });
    widget.onAnswer(result);
    final reduce = context.reduceMotion;
    final right = result != Recall.notYet && unclear == null;
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      if (!reduce) unawaited(_ring.forward(from: 0));
    }
    final at = reduce ? Duration.zero : TopicTiming.ruleAfter;
    after(at, () {
      setState(() => _waiting = true);
      if (reduce) {
        _sign.value = 1;
      } else {
        unawaited(_sign.forward());
      }
    });
    if (right) {
      final show = _task.show;
      afterIfStill(
        at +
            TopicTiming.reading(
              show?.de ?? '',
              widget.help ? show?.en ?? '' : '',
            ),
        widget.cues.onNext,
      );
    }
  }

  /// One of ä ö ü ß, where the learner is writing.
  void _put(String letter) {
    final value = _text.value;
    final at = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    _text.value = TextEditingValue(
      text: value.text.replaceRange(at.start, at.end, letter),
      selection: TextSelection.collapsed(offset: at.start + letter.length),
    );
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final change = _task.kind == TaskKind.change;
    final open = _result == null;
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StepHeading(
                  change ? _task.asksDe : _task.kind.de,
                  english: change ? _task.asksEn : _task.kind.en,
                  help: widget.help,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.sm,
                    Space.lg,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RiseIn(
                        progress: _in,
                        index: 0,
                        count: 3,
                        child: TaskPaper(
                          task: _task,
                          done: !open,
                          right:
                              !open &&
                                  _result != Recall.notYet &&
                                  _unclear == null
                              ? _ring
                              : null,
                          sign: _sign,
                          seed: widget.seed,
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      if (open) ..._writing(context) else ..._written(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
          child: Center(
            child: open
                ? ValueListenableBuilder(
                    valueListenable: _text,
                    builder: (context, value, _) => _Quiet(
                      quiet: switch (value.text.trim()) {
                        final typed => typed.isEmpty || typed == _tried,
                      },
                      child: ContinueButton(
                        onPressed: _check,
                        text: WriteTaskView.check,
                      ),
                    ),
                  )
                : _Quiet(
                    quiet: !_waiting,
                    gone: true,
                    child: ContinueButton(onPressed: widget.cues.onNext),
                  ),
          ),
        ),
      ],
    );
    // (A line to write on needs one, wherever the page stands.)
    return Material(type: MaterialType.transparency, child: page);
  }

  List<Widget> _writing(BuildContext context) {
    final scheme = context.colors;
    final line = UnderlineInputBorder(
      borderSide: BorderSide(
        color: scheme.primary.withValues(alpha: 0.45),
        width: Hairline.state,
      ),
    );
    return [
      RiseIn(
        progress: _in,
        index: 1,
        count: 3,
        child: Semantics(
          attributedLabel: german(
            _task.kind == TaskKind.word ? 'Das fehlende Wort' : 'Der Satz',
          ),
          child: TextField(
            controller: _text,
            focusNode: _focus,
            textAlign: TextAlign.center,
            // (No help from the keyboard: it would write the answer.)
            autocorrect: false,
            enableSuggestions: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            textCapitalization: _task.kind == TaskKind.word
                ? TextCapitalization.none
                : TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            maxLines: _task.kind == TaskKind.word ? 1 : null,
            maxLength: 120,
            buildCounter: (
              _, {
              required currentLength,
              required isFocused,
              maxLength,
            }) => null,
            keyboardType: TextInputType.text,
            onSubmitted: (_) => _check(),
            // (The keyboard stays until it is right or answered.)
            onEditingComplete: () {},
            style: TaskPaper.styleOf(context.text)
                .copyWith(color: scheme.onSurface),
            decoration: InputDecoration(
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: Space.sm),
              border: line,
              enabledBorder: line,
              focusedBorder: line.copyWith(
                borderSide: BorderSide(
                  color: scheme.primary,
                  width: Hairline.state,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: Space.sm),
      RiseIn(
        progress: _in,
        index: 2,
        count: 3,
        child: Column(
          children: [
            // (Right under the line: with a keyboard up, a small phone shows
            // little more.)
            if (_look case final look?)
              Padding(
                key: _help,
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Column(
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: GermanText(
                        look.de,
                        textAlign: TextAlign.center,
                        style: context.text.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (widget.help)
                      HelpLine(look.en, textAlign: TextAlign.center),
                  ],
                ),
              ),
            _LetterKeys(onLetter: _put),
            UnsureButton(shown: true, onPressed: () => _end(Recall.notYet)),
          ],
        ),
      ),
    ];
  }

  /// Under the finished sentence: what was written, struck through, where it
  /// wasn't right (a word with the right one beside it); then why. Where that
  /// isn't known, only the word that was meant, or that orders differ.
  List<Widget> _written(BuildContext context) {
    final wrong = _result == Recall.notYet;
    final typed = _text.text.trim(), word = _task.kind == TaskKind.word;
    final style = TaskPaper.styleOf(context.text);
    final (String, String)? unclear = switch (_unclear) {
      Written.unsure when word => (WriteTaskView.meant, WriteTaskView.meantEn),
      Written.other => (WriteTaskView.orders, WriteTaskView.ordersEn),
      _ => null,
    };
    return [
      if (unclear case (final de, final en))
        Semantics(
          liveRegion: true,
          child: Column(
            children: [
              GermanText(
                de,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
              if (widget.help) HelpLine(en, textAlign: TextAlign.center),
              const SizedBox(height: Space.sm),
              if (word) _Right(text: _task.answer, style: style),
            ],
          ),
        ),
      if (wrong && (word || typed.isNotEmpty))
        Semantics(
          liveRegion: true,
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.sm,
            runSpacing: Space.xs,
            children: [
              if (typed.isNotEmpty)
                GermanText(
                  typed,
                  textAlign: TextAlign.center,
                  style: style.copyWith(
                    color: context.colors.onSurfaceVariant.withValues(
                      alpha: 0.8,
                    ),
                    decoration: TextDecoration.lineThrough,
                    fontSize: 16,
                  ),
                ),
              if (word) _Right(text: _task.answer, style: style),
            ],
          ),
        ),
      if (AnswerReason.says(_task.show, _why))
        Padding(
          padding: EdgeInsets.only(
            top: wrong || unclear != null ? Space.md : Space.xs,
          ),
          child: AnswerWords(
            shown: _waiting,
            child: AnswerReason(show: _task.show, why: _why, help: widget.help),
          ),
        ),
    ];
  }
}

/// Laut sagen (2026-12-21): the last way a rule is asked. The learner says the
/// whole sentence aloud from its gap, or changes one in speaking; "Zeigen"
/// brings the finished sentence with its rule, and they say themselves how it
/// went, as on a recall card. Nothing listens.
class SayTaskView extends StatefulWidget {
  const SayTaskView({
    super.key,
    required this.task,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onRecall,
  });

  final RuleTask task;

  /// English under the German (A0–A1); what it means, at every level.
  final bool help;
  final int seed;
  final StepCues cues;
  final ValueChanged<Recall> onRecall;

  static const show = 'Zeigen';
  static const answers = [
    (Recall.notYet, 'Noch nicht', 'Not yet'),
    (Recall.nearly, 'Fast', 'Nearly'),
    (Recall.knew, 'Richtig', 'Right'),
  ];

  /// What it asks, in German and English.
  static (String, String) headingOf(RuleTask task) => switch (task.kind) {
    TaskKind.word || TaskKind.words => (
      'Den ganzen Satz laut sagen',
      'Say the whole sentence aloud, then check.',
    ),
    TaskKind.change => (
      'Laut sagen: ${task.asksDe}',
      'Say it aloud, then check: ${task.asksEn}',
    ),
    TaskKind.fix => (
      'Den Satz laut und richtig sagen',
      'Something is wrong here. Say it right, then check.',
    ),
  };

  @override
  State<SayTaskView> createState() => _SayTaskViewState();
}

class _SayTaskViewState extends State<SayTaskView>
    with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(2));
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );
  bool _begun = false, _shown = false, _answered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(SayTaskView old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _in.dispose();
    _sign.dispose();
    super.dispose();
  }

  void _show() {
    if (_shown) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _shown = true);
    if (context.reduceMotion) {
      _sign.value = 1;
    } else {
      unawaited(_sign.forward());
    }
  }

  void _answer(Recall recall) {
    if (_answered) return;
    setState(() => _answered = true);
    widget.onRecall(recall);
    widget.cues.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final (de, en) = SayTaskView.headingOf(task);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(de, english: en, help: widget.help),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.sm,
              Space.lg,
              Space.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RiseIn(
                  progress: _in,
                  index: 0,
                  count: 2,
                  child: TaskPaper(
                    task: task,
                    done: _shown,
                    sign: _sign,
                    seed: widget.seed,
                  ),
                ),
                if (AnswerReason.says(task.show, null))
                  Padding(
                    padding: const EdgeInsets.only(top: Space.md),
                    child: AnswerWords(
                      shown: _shown,
                      child: AnswerReason(show: task.show, help: widget.help),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.xs,
            Space.md,
            Space.md,
          ),
          child: AnimatedSwitcher(
            duration: context.motion(AppMotion.standard),
            child: _shown
                ? Wrap(
                    key: const ValueKey('answers'),
                    alignment: WrapAlignment.center,
                    children: [
                      for (final (recall, de, en) in SayTaskView.answers)
                        AnswerChip(
                          text: de,
                          hint: widget.help ? en : null,
                          selected: false,
                          onPressed: _answered ? null : () => _answer(recall),
                        ),
                    ],
                  )
                : Center(
                    key: const ValueKey('show'),
                    child: ContinueButton(
                      text: SayTaskView.show,
                      onPressed: _show,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// A task's sentence on its paper: with its gap and the word's plain form as a
/// textbook has them ("Ich habe ______ (ein) Bruder."), the words to use under
/// it, and what it means; [done], the finished sentence with its rule.
class TaskPaper extends StatelessWidget {
  const TaskPaper({
    super.key,
    required this.task,
    required this.done,
    required this.sign,
    required this.seed,
    this.right,
  });

  final RuleTask task;
  final bool done;
  final Animation<double> sign;
  final int seed;

  /// The learner wrote it right: the paper turns sage, and light leaves it as
  /// this runs.
  final Animation<double>? right;

  static TextStyle styleOf(TextTheme text) =>
      RuleSceneView.styleOf(text).copyWith(fontSize: 19);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final style = styleOf(context.text).copyWith(color: scheme.onSurface);
    final said = task.shown.replaceFirst('___', '…');
    final right = this.right, sage = context.tutorColors.success;
    final paper = SpeechBubble.fillFor(scheme);
    return LightRing(
      progress: right ?? kAlwaysDismissedAnimation,
      color: sage,
      radius: 20,
      child: AnimatedContainer(
        duration: context.motion(AppMotion.standard),
        decoration: BoxDecoration(
          color: right == null
              ? paper
              : Color.alphaBlend(sage.withValues(alpha: 0.10), paper),
          borderRadius: BorderRadius.circular(20),
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: right == null
                ? sage.withValues(alpha: 0)
                : sage.withValues(alpha: 0.8),
            width: Hairline.state,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md + 2,
            Space.md + 2,
            Space.md + 2,
            Space.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: context.motion(AppMotion.standard),
                layoutBuilder: (current, before) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...before, ?current],
                ),
                child: done
                    ? SignedSentence(
                        key: const ValueKey('done'),
                        text: task.full,
                        show: task.show,
                        sign: sign,
                        style: style,
                      )
                    : Semantics(
                        key: const ValueKey('open'),
                        attributedLabel: german(
                          task.cue == null ? said : '$said (${task.cue})',
                        ),
                        excludeSemantics: true,
                        child: Text.rich(_open(context, scheme), style: style),
                      ),
              ),
              if (task.words.isNotEmpty && !done) ...[
                const SizedBox(height: Space.sm),
                GermanText(
                  task.mixed(seed).join('  ·  '),
                  style: context.text.bodyMedium?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ],
              if (task.en.isNotEmpty) ...[
                const SizedBox(height: Space.sm),
                HelpLine('“${task.en}”'),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The sentence with its gap, the plain form after it.
  TextSpan _open(BuildContext context, ColorScheme scheme) {
    final parts = task.shown.split('___');
    if (parts.length == 1) return TextSpan(text: task.shown);
    return TextSpan(
      children: [
        TextSpan(text: parts.first),
        // (A thin line; right up to the mark that ends the sentence.)
        TextSpan(
          text: RegExp('^[.,!?]').hasMatch(parts.last) && task.cue == null
              ? '______'
              : '______\u2005',
          style: TextStyle(
            color: scheme.primary,
            letterSpacing: -0.5,
            fontWeight: FontWeight.w300,
          ),
        ),
        if (task.cue case final cue?)
          TextSpan(
            text: '($cue)',
            style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
          ),
        TextSpan(text: parts.sublist(1).join()),
      ],
    );
  }
}

/// The right answer, in sage, as a right card has it.
class _Right extends StatelessWidget {
  const _Right({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final sage = context.tutorColors.success;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: sage.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: sage.withValues(alpha: 0.8),
          width: Hairline.state,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: GermanText(
          text,
          textAlign: TextAlign.center,
          style: style.copyWith(color: context.colors.onSurface),
        ),
      ),
    );
  }
}

/// ä ö ü ß, for a keyboard that hides them.
class _LetterKeys extends StatelessWidget {
  const _LetterKeys({required this.onLetter});

  final ValueChanged<String> onLetter;

  static const letters = ['ä', 'ö', 'ü', 'ß'];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final letter in letters)
        Semantics(
          button: true,
          attributedLabel: german(letter),
          onTap: () => onLetter(letter),
          excludeSemantics: true,
          child: Pressable(
            onTap: () => onLetter(letter),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              child: Container(
                width: 38,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: context.colors.onSurface.withValues(alpha: 0.14),
                    width: Hairline.shape,
                  ),
                ),
                child: Text(
                  letter,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.4),
                  style: context.text.bodyLarge?.copyWith(
                    color: context.colors.onSurface,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// A button that isn't of use yet: pale, or ([gone]) not there.
class _Quiet extends StatelessWidget {
  const _Quiet({required this.quiet, required this.child, this.gone = false});

  final bool quiet, gone;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: !quiet
        ? 1
        : gone
        ? 0
        : 0.45,
    duration: context.motion(AppMotion.standard),
    child: IgnorePointer(
      ignoring: quiet,
      child: ExcludeSemantics(excluding: quiet, child: child),
    ),
  );
}
