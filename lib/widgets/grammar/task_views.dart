import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../grammar/form_row.dart';
import '../../grammar/rule_task.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_flow.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/form_strip.dart';
import '../exercise/in_hand.dart';
import '../exercise/said_sentence.dart';
import '../exercise/set_sentence.dart';
import '../exercise/turning_word.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'stage/answered_sentence.dart';
import 'stage/stage_change.dart';
import 'stage/stage_painter.dart';
import 'stage/stage_timing.dart';

/// Schreiben (2026-12-21): a rule's word or sentence written by the learner,
/// after they have picked it and built it. The sentence with its gap on its
/// paper, the word's plain form beside the gap, what it means, and the place to
/// write in; right over the keyboard, ä ö ü ß for one that hides them, and
/// "Prüfen". The paper comes down to the keyboard as that comes up.
///
/// Right: the finished sentence shows its rule and the page goes on by itself.
/// A slip, or a word that isn't known to be wrong, gets a second try with a
/// first letter. Capital letters don't count.
///
/// Wrong: it is told why, then it becomes right (2026-12-23). A form of the
/// right word stands in the sentence and turns into it, over the row of its
/// forms; a sentence in the wrong order stands on the paper, and what stands
/// wrong is carried to its place. Anything else is struck through under the
/// paper, and what is right comes in.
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

  static const check = PageFoot.checks;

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

  /// What helps with the second try comes in under the paper; and the paper
  /// becomes the answered one.
  late final _looks = AnimationController(
    vsync: this,
    duration: ExerciseTiming.words,
  );
  late final _ends = AnimationController(
    vsync: this,
    duration: ExerciseTiming.way,
  );
  final _scroll = ScrollController();
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _help = GlobalKey();
  bool _begun = false, _ruled = false;

  /// What was tried first, where that isn't known to be right or wrong, and what
  /// helps with the second try.
  String? _tried;
  Written? _first;
  RuleReason? _look;

  /// How it went; null while open.
  Recall? _result;
  RuleReason? _why;
  bool _told = false;

  /// Something wrong as it was written, and as it stands in its sentence, or
  /// on the paper; the forms of the word that is asked for.
  String? _mine;
  FormRow? _forms;

  /// That word is a form of the right one, and turns into it.
  bool _turns = false;

  /// That sentence is the right one but for its order or a word, and becomes
  /// it: on the sheet it was set for.
  (TaskSheet, MendingSheet?)? _set;
  late final _becomes = AnimationController(vsync: this);

  /// What is right has begun to come in the place of what was wrong; and by
  /// now stands there.
  bool _mended = false, _stands = false;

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
    if (context.reduceMotion || widget.cues.stands) {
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
    for (final c in [_in, _ring, _sign, _looks, _ends, _becomes]) {
      c.dispose();
    }
    _scroll.dispose();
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
        if (context.reduceMotion) {
          _looks.value = 1;
        } else {
          unawaited(_looks.forward());
          // (Again once the page has made room for it.)
          after(ExerciseTiming.words, _showHelp);
        }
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
    final typed = _text.text.trim();
    final wrong = result == Recall.notYet && typed.isNotEmpty;
    setState(() {
      _result = result;
      _why = why;
      _unclear = unclear;
      if (wrong) {
        final mine = _mine = _task.placed(typed);
        _turns = _task.turns(mine, rule: widget.rule) && _sheet.takes(mine);
      }
      if (result == Recall.notYet) {
        _forms = _task.formsOf(_mine, rule: widget.rule);
      }
      _mended = _stands = !wrong;
    });
    widget.onAnswer(result);
    final reduce = context.reduceMotion;
    final right = result != Recall.notYet && unclear == null;
    if (reduce) {
      _ends.value = 1;
    } else {
      unawaited(_ends.forward());
    }
    if (wrong) {
      after(
        context.motion(ExerciseTiming.why),
        () => setState(() => _told = true),
      );
      after(
        context.motion(ExerciseTiming.takeIn) +
            (_why == null && _forms == null
                ? ExerciseTiming.seesWrong
                : ExerciseTiming.readsWhy),
        _mend,
      );
      return;
    }
    if (right) {
      InHand.right();
      if (!reduce) unawaited(_ring.forward(from: 0));
    }
    final at = reduce
        ? Duration.zero
        : right
        ? ExerciseTiming.rule
        : ExerciseTiming.ruleAfterWrong;
    _rule(at);
    if (right) {
      final show = _task.show;
      goOnAfter(
        at +
            TopicTiming.reading(
              show?.de ?? '',
              widget.help ? show?.en ?? '' : '',
            ),
        widget.cues.onNext,
      );
    }
  }

  /// In a while the rule shows itself in the finished sentence.
  void _rule(Duration at) => after(at, () {
    setState(() => _ruled = true);
    if (context.reduceMotion) {
      _sign.value = 1;
    } else {
      unawaited(_sign.forward());
    }
  });

  /// What was wrong becomes right: where it stands, or what is right comes in.
  void _mend() {
    setState(() => _mended = true);
    if (context.reduceMotion) {
      _becomes.value = 1;
      setState(() => _stands = true);
      return _rule(Duration.zero);
    }
    final change = _mending?.change;
    if (change != null) {
      _becomes.duration = change.duration;
      unawaited(_becomes.forward());
    }
    final at = _turns
        ? TurningWord.reads
        : change != null
        ? StageTiming.change * change.stands
        : Duration.zero;
    after(at, () => setState(() => _stands = true));
    _rule(at == Duration.zero ? ExerciseTiming.ruleAfterWrong : at);
  }

  /// How the learner's sentence becomes the right one; null: it is another.
  MendingSheet? get _mending {
    final mine = _mine;
    if (mine == null || _task.kind == TaskKind.word) return null;
    if (!identical(_set?.$1, _sheet)) _set = (_sheet, _sheet.mending(mine));
    return _set!.$2;
  }

  /// What the learner wrote stands on the paper itself, not struck under it.
  bool get _onPaper => _turns || _mending != null;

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

  // ---- The page -------------------------------------------------------------

  /// What a keyboard without suggestions takes: the paper is set for the room
  /// there is with it from the start, so it doesn't change as that comes. (For
  /// a taller one it does.)
  static double _keyboardOn(double height) => height < 700 ? 216 : 291;

  // The sentence on its paper, by width, text scale, and the room it has.
  final _sheets = <(double, TextScaler, int, bool), TaskSheet>{};
  late TaskSheet _sheet;
  (double, TextScaler)? _answeredFor;

  /// What can be heard of it once it is answered; null: nothing.
  late final String? _says = SaidSentence.of(_task.full);

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    final text = context.text;
    final width =
        room.width - 2 * ExerciseMetrics.side - 2 * ExerciseMetrics.inset;
    // (The keyboard's place is taken off the page already: a page is told
    // nothing of it.)
    final view = View.of(context), dots = view.devicePixelRatio;
    final up = view.viewInsets.bottom / dots;
    final spare = math.max(
      0.0,
      _keyboardOn(view.physicalSize.height / dots) -
          up -
          view.padding.bottom / dots,
    );
    // (Answered, it stays as it is while the keyboard goes.)
    if (_result == null || _answeredFor != (width, scaler)) {
      final most =
          room.height - spare - (room.last ? 0 : ExerciseMetrics.overKeys);
      _answeredFor = (width, scaler);
      if (_sheets.length > 24) _sheets.clear();
      _sheet = _sheets[(width, scaler, (most / 4).floor(), room.last)] ??=
          TaskSheet.of(
            _task,
            text: text,
            scaler: scaler,
            width: width,
            seed: widget.seed,
            speaks: _says != null,
            writes: true,
            most: most,
            last: room.last,
          );
    }
    final open = _result == null;
    double tall(String s, TextStyle? style) =>
        ExerciseMetrics.heightOf(s, style, scaler: scaler, width: width);
    final ends = AppMotion.settle.transform(_ends.value);
    final look = _look, answered = _mending?.tall ?? _sheet.answered;
    // (What was struck, or the word that was meant, is a line or two.)
    final says =
        (_mine != null && _onPaper ? 0 : 2 * ExerciseMetrics.touch) +
        FormStrip.roomOf(
          _forms,
          text: text,
          scaler: scaler,
          width: room.width - 2 * ExerciseMetrics.side,
        );
    return PageZones.of(
      room,
      whole: open,
      spare: spare,
      over: (_mending?.over ?? 0) * ends,
      paper: _sheet.open + (answered - _sheet.open) * ends,
      reason: open
          ? look == null
                ? 0
                : AppMotion.settle.transform(_looks.value) *
                      (tall(look.de, ExerciseMetrics.reasonStyle(text)) +
                          (widget.help ? tall(look.en, text.bodySmall) : 0))
          : ends *
                (says +
                    PageReason.heightOf(
                      show: _task.show,
                      why: _why,
                      help: widget.help,
                      text: text,
                      scaler: scaler,
                      width: width,
                    )),
      keyboard: (up / 240).clamp(0.0, 1.0),
    );
  }

  bool get _right =>
      _result != null && _result != Recall.notYet && _unclear == null;

  @override
  Widget build(BuildContext context) {
    final change = _task.kind == TaskKind.change;
    final open = _result == null;
    // (A line to write on needs one, wherever the page stands.)
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: Listenable.merge([_looks, _ends]),
        builder: (context, _) => ExercisePage(
          task: change ? _task.asksDe : _task.kind.de,
          taskEn: change ? _task.asksEn : _task.kind.en,
          help: widget.help,
          answered: !open || _look != null,
          zones: _lay,
          scroll: _scroll,
          // (A finger that corrects a word keeps nothing back.)
          onStay: open ? null : stay,
          paper: (context, zones) => RiseIn(
            progress: _in,
            index: 0,
            count: 2,
            child: TaskPaper(
              task: _task,
              sheet: _sheet,
              height: zones.paper.height,
              done: !open,
              right: _right ? _ring : null,
              known: _right,
              sign: _sign,
              place: _place(context),
              waits: !open && !_mended && !_onPaper,
              mine: _turns && !_mended ? _mine : null,
              mending: _mending,
              becomes: _becomes,
              stands: _stands,
              // (Of two orders that may both be right none is.)
              sage: _right || _stands && _result == Recall.notYet,
              says: _says,
            ),
          ),
          said: SaidSentence.maybe(
            _says,
            stands: _ruled,
            active: widget.cues.active,
          ),
          forms: switch (_forms) {
            final row? => FormStrip(
              row,
              shown: _mine != null || _ruled,
              mended: _mended,
            ),
            null => null,
          },
          reason: open ? _looking(context) : _written(context),
          foot: open
              ? RiseIn(progress: _in, index: 1, count: 2, child: _foot())
              : PageFoot(step: FootStep.next, onNext: widget.cues.onNext),
        ),
      ),
    );
  }

  /// Where the learner writes.
  Widget _place(BuildContext context) {
    final color = context.colors.primary;
    OutlineInputBorder line(double alpha) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(TaskSheet.round),
      borderSide: BorderSide(
        color: color.withValues(alpha: alpha),
        width: Hairline.state,
      ),
    );
    return Semantics(
      attributedLabel: german(
        _task.kind == TaskKind.word ? 'Das fehlende Wort' : 'Der Satz',
      ),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        // (No help from the keyboard: it would write the answer.)
        autocorrect: false,
        enableSuggestions: false,
        smartQuotesType: SmartQuotesType.disabled,
        smartDashesType: SmartDashesType.disabled,
        textCapitalization: _task.kind == TaskKind.word
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        minLines: _sheet.lines,
        maxLines: _sheet.lines,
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
        style: _sheet.bold.copyWith(color: context.colors.onSurface),
        decoration: InputDecoration(
          filled: true,
          fillColor: color.withValues(alpha: 0.06),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: TaskSheet.beside,
            vertical: _sheet.around,
          ),
          border: line(EmptyPlace.edge),
          enabledBorder: line(EmptyPlace.edge),
          focusedBorder: line(1),
        ),
      ),
    );
  }

  /// What helps with the second try, right under the paper.
  Widget? _looking(BuildContext context) => switch (_look) {
    final look? => FadeTransition(
      key: _help,
      opacity: _looks,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: GermanText(
              look.de,
              style: ExerciseMetrics.reasonStyle(context.text)
                  .copyWith(color: context.colors.onSurface),
            ),
          ),
          if (widget.help) HelpLine(look.en),
        ],
      ),
    ),
    null => null,
  };

  /// Right over the keyboard: its missing letters, and one button: the way out
  /// while nothing is written, "Prüfen" from the first letter on.
  Widget _foot() {
    // (A small phone has no room for two rows over its keyboard.)
    final small = MediaQuery.sizeOf(context).width < 360;
    final side = small ? Space.sm : Space.md;
    final row = ValueListenableBuilder(
      valueListenable: _text,
      builder: (context, value, _) {
        final typed = value.text.trim();
        return OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.center,
          children: [
            _LetterKeys(onLetter: _put),
            // (One place, as wide as the wider one.)
            Stack(
              alignment: Alignment.center,
              children: [
                _Quiet(
                  quiet: typed.isNotEmpty,
                  gone: true,
                  child: UnsureButton(onPressed: () => _end(Recall.notYet)),
                ),
                _Quiet(
                  quiet: typed.isEmpty || typed == _tried,
                  gone: typed.isEmpty,
                  child: ContinueButton(
                    onPressed: _check,
                    text: WriteTaskView.check,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 0, side, side),
      child: small
          ? MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: row)
          : row,
    );
  }

  /// Under the sentence: what was written, struck through, where it is another
  /// than the right one; then why. Where that isn't known, only the word that
  /// was meant, or that orders differ.
  Widget? _written(BuildContext context) {
    final word = _task.kind == TaskKind.word;
    final style = ExerciseMetrics.reasonStyle(context.text);
    final (String, String)? unclear = switch (_unclear) {
      Written.unsure when word => (WriteTaskView.meant, WriteTaskView.meantEn),
      Written.other => (WriteTaskView.orders, WriteTaskView.ordersEn),
      _ => null,
    };
    final parts = [
      if (unclear case (final de, final en))
        Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GermanText(
                de,
                style: style.copyWith(color: context.colors.onSurface),
              ),
              if (widget.help) HelpLine(en),
              if (word) ...[
                const SizedBox(height: Space.sm),
                _Right(text: _task.answer),
              ],
            ],
          ),
        ),
      if (_mine != null && !_onPaper)
        Semantics(
          liveRegion: true,
          child: GermanText(
            _text.text.trim(),
            style: style.copyWith(
              color: context.colors.onSurfaceVariant,
              decoration: TextDecoration.lineThrough,
              decorationColor: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      if (PageReason.says(_task.show, _why))
        PageReason(
          shown: _ruled,
          told: _told,
          help: widget.help,
          show: _task.show,
          why: _why,
        ),
    ];
    return parts.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, part) in parts.indexed) ...[
                if (i > 0) const SizedBox(height: Space.sm),
                part,
              ],
            ],
          );
  }
}

/// Laut sagen (2026-12-21): the last way a rule is asked. The learner says the
/// whole sentence aloud from its gap, or changes one in speaking; "Zeigen"
/// brings the finished sentence with its rule, and they say themselves how it
/// went, as on a recall card: where the thumb is. Nothing listens.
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
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(1));
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );

  /// The three answers come in.
  late final _asks = AnimationController(
    vsync: this,
    duration: RiseIn.total(SayTaskView.answers.length),
  );
  final _scroll = ScrollController();
  bool _begun = false, _shown = false, _answered = false;

  /// What can be heard of it, once the learner has said it; null: nothing.
  late final String? _says = SaidSentence.of(widget.task.full);

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler, bool)? _laidFor;
  late TaskSheet _sheet;
  late PillRows _rows;
  late PageZones _zones;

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
    if (context.reduceMotion || widget.cues.stands) {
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
    _asks.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _show() {
    if (_shown) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _shown = true);
    if (context.reduceMotion) {
      _sign.value = _asks.value = 1;
    } else {
      unawaited(_sign.forward());
      unawaited(_asks.forward());
    }
  }

  void _answer(Recall recall) {
    if (_answered) return;
    setState(() => _answered = true);
    widget.onRecall(recall);
    widget.cues.onNext();
  }

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler, _shown)) return _zones;
    _laidFor = (room, scaler, _shown);
    final text = context.text;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    _sheet = TaskSheet.of(
      widget.task,
      text: text,
      scaler: scaler,
      width: inner,
      seed: widget.seed,
      speaks: _says != null,
    );
    _rows = PillRows.of(
      [for (final (_, de, _) in SayTaskView.answers) de],
      english: widget.help
          ? [for (final (_, _, en) in SayTaskView.answers) en]
          : null,
      text: text,
      scaler: scaler,
      width: width,
      most: math.max(room.height / 3, room.height - _sheet.open - 28),
    );
    return _zones = PageZones.of(
      room,
      paper: _sheet.open,
      answers: _rows.height,
      stay: true,
      coming: !_shown,
      whole: true,
      reason: PageReason.heightOf(
        show: widget.task.show,
        help: widget.help,
        text: text,
        scaler: scaler,
        width: inner,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final (de, en) = SayTaskView.headingOf(task);
    return ExercisePage(
      task: de,
      taskEn: en,
      help: widget.help,
      answered: _shown,
      zones: _lay,
      scroll: _scroll,
      paper: (context, zones) => RiseIn(
        progress: _in,
        index: 0,
        count: 1,
        child: TaskPaper(
          task: task,
          sheet: _sheet,
          height: zones.paper.height,
          done: _shown,
          sign: _sign,
          says: _says,
        ),
      ),
      said: SaidSentence.maybe(
        _says,
        stands: _shown,
        active: widget.cues.active,
      ),
      reason: PageReason.says(task.show, null)
          ? PageReason(shown: _shown, help: widget.help, show: task.show)
          : null,
      over: (context, zones) => [
        if (_shown)
          for (final (i, (recall, de, en)) in SayTaskView.answers.indexed)
            Positioned.fromRect(
              rect: _rows.pills[i].shift(zones.answers.topLeft),
              child: RiseIn(
                progress: _asks,
                index: i,
                count: SayTaskView.answers.length,
                child: AnswerPill(
                  text: de,
                  english: widget.help ? en : null,
                  style: ExerciseMetrics.answerStyle(context.text, _rows.size),
                  onTap: _answered ? null : () => _answer(recall),
                ),
              ),
            ),
      ],
      // (The three answers are the way on.)
      foot: PageFoot(
        step: _shown ? FootStep.none : FootStep.check,
        check: SayTaskView.show,
        onCheck: _show,
        onNext: widget.cues.onNext,
      ),
    );
  }
}

/// The [wrong] sentence of a learner as it becomes the right one on its sheet:
/// how, how tall its words are, and the paper with them; and how far [over] its
/// edge a word goes that is carried.
typedef MendingSheet = ({
  StageChange change,
  String wrong,
  double words,
  double tall,
  double over,
});

/// How a task's sentence stands on its paper: as large as it can be at two
/// lines, both with its gap and finished, and the room for all that stands
/// there with it.
class TaskSheet {
  factory TaskSheet.of(
    RuleTask task, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    required int seed,
    bool speaks = false,
    bool writes = false,
    double most = double.infinity,
    bool last = false,
  }) {
    TaskSheet at(double size, {bool tight = false}) => TaskSheet._(
      task,
      text: text,
      scaler: scaler,
      width: width,
      size: size,
      seed: seed,
      speaks: speaks,
      writes: writes,
      tight: tight,
    );
    const sizes = ExerciseMetrics.sentence;
    for (final size in sizes) {
      final sheet = at(size);
      if (!sheet._fits || sheet.open > most) continue;
      if (size == sizes.last || sheet._lines <= ExerciseMetrics.lines) {
        return sheet;
      }
    }
    // Over a keyboard: without the room its finished sentence will need; and
    // where there is no more to be had, a little smaller.
    for (final size in [
      ...sizes,
      if (last) ...ExerciseMetrics.belowLeast(scaler),
    ]) {
      final sheet = at(size, tight: true);
      if (sheet._fits && sheet.open <= most) return sheet;
    }
    late TaskSheet sheet;
    final least = last ? ExerciseMetrics.belowLeast(scaler) : const <double>[];
    for (final size in [
      least.isEmpty ? sizes.last : least.last,
      18.0,
      16.0,
      14.0,
      12.0,
    ]) {
      sheet = at(size, tight: most.isFinite);
      if (sheet._fits) break;
    }
    return sheet;
  }

  TaskSheet._(
    this.task, {
    required TextTheme text,
    required TextScaler scaler,
    required this.width,
    required double size,
    required int seed,
    required bool speaks,
    required bool writes,
    required bool tight,
  }) : edge = tight ? Space.sm : SentencePaper.top,
       gapOver = tight ? Space.xs : Space.sm,
       around = tight ? 5 : 8,
       bold = ExerciseMetrics.answerStyle(text, size),
       mixed = task.words.isEmpty ? '' : task.mixed(seed).join('  ·  ') {
    TextStyle given(double size) => ExerciseMetrics.givenStyle(text, size);
    // (What the learner makes themselves stands in bold: a word on its pill,
    // else the sentence.)
    final gap = task.kind == TaskKind.word;
    if (gap) {
      flow = ExerciseFlow.of(
        task.shown,
        [task.answer],
        plain: given,
        bold: (size) => ExerciseMetrics.answerStyle(text, size),
        scaler: scaler,
        width: width,
        sizes: [size],
        hangs: hangsUnder(task.show),
      );
      whole = null;
    } else {
      flow = null;
      whole = _setAll([task.full], text, scaler, size).single;
    }
    _withWrong = (wrong) => _setAll([task.full, wrong], text, scaler, size);
    this.given = given(size);
    final painter = TextPainter(
      text: span(line: const Color(0xFF000000), ink: const Color(0xFF000000)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: width);
    final lines = painter.computeLineMetrics();
    _fits =
        painter.minIntrinsicWidth <= width + 0.5 &&
        (flow == null || flow!.size == size) &&
        (whole == null || whole!.size == size);
    _lines = math.max(lines.length, flow?.lines ?? whole!.lines);
    final set = painter.height;
    painter.dispose();
    final done = flow?.height ?? whole!.height;
    // (Its room is kept from the start, so what it means doesn't move.)
    sentence = tight ? set + 4 : math.max(set, done);
    speaker = SentenceSpeaker.roomOn(
      speaks: speaks,
      meaning: task.en,
      last:
          (flow?.layout([task.answer]).runs.last.rect ??
                  whole!.frame.words.last.rect)
              .right,
      width: width,
    );
    final meaning = Meaning.heightOf(
      task.en,
      text: text,
      scaler: scaler,
      width: width,
      beside: speaker.beside,
    );
    final words = mixed.isEmpty
        ? 0.0
        : gapOver +
              ExerciseMetrics.heightOf(
                mixed,
                text.bodyMedium,
                scaler: scaler,
                width: width,
              );
    final frame = 2 * edge;
    final answer = TextPainter(
      text: TextSpan(text: task.answer, style: bold),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: width - 2 * beside - 4);
    this.lines = gap ? 1 : answer.computeLineMetrics().length.clamp(1, 3);
    final line = answer.preferredLineHeight;
    answer.dispose();
    _around = frame + meaning + speaker.under;
    // (While it is written the paper has other things to hold.)
    open =
        (frame +
                sentence +
                meaning +
                words +
                (writes
                    ? gapOver + this.lines * line + 2 * around
                    : speaker.under))
            .ceilToDouble();
    answered = (_around + math.max(done, tight ? 0 : sentence)).ceilToDouble();
  }

  /// Whole sentences, set as the finished one is.
  List<SetSentence> _setAll(
    List<String> texts,
    TextTheme text,
    TextScaler scaler,
    double size,
  ) => SetSentence.all(
    texts,
    show: task.show,
    style: (size) => ExerciseMetrics.answerStyle(text, size),
    scaler: scaler,
    width: width,
    sizes: [size],
    mends: true,
    head: edge,
  );
  late final List<SetSentence> Function(String wrong) _withWrong;

  /// The [wrong] sentence as it becomes the finished one; null: it is another,
  /// or needs more room than that.
  MendingSheet? mending(String wrong) {
    final whole = this.whole;
    if (whole == null) return null;
    final [right, mine] = _withWrong(wrong);
    if (!mine.mends || mine.lines > right.lines || right.size != whole.size) {
      return null;
    }
    final words = math.max(right.height, mine.height);
    return (
      change: mine.into(right),
      wrong: wrong,
      words: words,
      tall: math.max(answered, (_around + words).ceilToDouble()),
      over: mine.over,
    );
  }

  /// Whether [word] has room in the gap of its line.
  bool takes(String word) =>
      flow!.layout([word]).runs.every((run) => run.rect.right <= width + 0.5);

  /// Around what is written in its place, and that place's corners.
  static const beside = 12.0, round = 14.0;

  final RuleTask task;

  /// A line's room; and what stands around the finished sentence, the room for
  /// its speaker with it.
  final double width;
  late final double _around;
  late final SpeakerRoom speaker;

  /// The paper's edge over and under what stands on it; over the words to use
  /// and the place to write in; and over and under what is written there.
  final double edge, gapOver, around;
  final TextStyle bold;
  late final TextStyle given;
  final String mixed;

  /// The finished sentence: with the missing word on its pill, or whole.
  late final ExerciseFlow? flow;
  late final SetSentence? whole;
  late final bool _fits;
  late final int _lines;

  /// The room of the sentence; of the paper while the task is open, and then.
  late final double sentence, open, answered;

  /// How many the place to write in has.
  late final int lines;

  /// The sentence with its gap and the word's plain form after it, as a
  /// textbook has them ("Ich habe ______ (ein) Bruder.").
  TextSpan span({required Color line, required Color ink}) {
    final parts = task.shown.split('___');
    return TextSpan(
      style: given,
      children: parts.length == 1
          ? [TextSpan(text: task.shown)]
          : [
              TextSpan(text: parts.first),
              // (A thin line; right up to the mark that ends the sentence.)
              TextSpan(
                text: RegExp('^[.,!?]').hasMatch(parts.last) && task.cue == null
                    ? '______'
                    : '______\u2005',
                style: TextStyle(
                  color: line,
                  letterSpacing: -0.5,
                  fontWeight: FontWeight.w300,
                ),
              ),
              if (task.cue case final cue?)
                TextSpan(
                  text: '($cue)',
                  style: TextStyle(
                    fontSize: given.fontSize! * 0.78,
                    color: ink,
                  ),
                ),
              TextSpan(text: parts.sublist(1).join()),
            ],
    );
  }
}

/// A task's sentence on its paper: with its gap and the word's plain form,
/// what it means, the words to use, and the [place] to write in; [done], the
/// finished sentence with its rule, or what the learner wrote on its way there
/// ([mine], [mending]).
class TaskPaper extends StatelessWidget {
  const TaskPaper({
    super.key,
    required this.task,
    required this.sheet,
    required this.height,
    required this.done,
    required this.sign,
    this.right,
    this.known = false,
    this.place,
    this.waits = false,
    this.mine,
    this.mending,
    this.becomes = kAlwaysDismissedAnimation,
    this.stands = true,
    this.sage = false,
    this.says,
  });

  final RuleTask task;
  final TaskSheet sheet;
  final double height;
  final bool done;
  final Animation<double> sign;

  /// The learner wrote it right: light leaves the paper as this runs.
  final Animation<double>? right;
  final bool known;
  final Widget? place;

  /// Done, but what is right is still to come: the sentence stands as it was
  /// asked.
  final bool waits;

  /// The learner's wrong word in the gap, before it turns into the right one.
  final String? mine;

  /// Their wrong sentence, which [becomes] the right one.
  final MendingSheet? mending;
  final Animation<double> becomes;

  /// What is right stands there by now; [sage]: and is shown to be right, a
  /// whole sentence by its paper.
  final bool stands, sage;

  /// The finished sentence, as it can be heard; null: it can't.
  final String? says;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final said = task.shown.replaceFirst('___', '…');
    // (A gap is filled where it is, the words around it stay. Of two whole
    // sentences the one leaves before the other comes.)
    final whole = sheet.whole != null;
    return PagePaper(
      height: height,
      sage: right != null || sage && whole,
      ring: right,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: ExerciseMetrics.inset,
          vertical: sheet.edge,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: sheet.sentence),
              child: AnimatedSwitcher(
                duration: context.motion(AppMotion.standard),
                switchInCurve: whole ? const Interval(0.4, 1) : Curves.linear,
                switchOutCurve: whole ? const Interval(0.6, 1) : Curves.linear,
                layoutBuilder: (current, before) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...before, ?current],
                ),
                child: done && !waits
                    ? KeyedSubtree(
                        key: const ValueKey('done'),
                        child: _finished(context),
                      )
                    : Semantics(
                        key: const ValueKey('open'),
                        attributedLabel: german(
                          task.cue == null ? said : '$said (${task.cue})',
                        ),
                        excludeSemantics: true,
                        child: SizedBox(
                          width: double.infinity,
                          child: Text.rich(
                            sheet.span(
                              line: scheme.primary,
                              ink: scheme.onSurfaceVariant,
                            ),
                            style: TextStyle(color: scheme.onSurface),
                          ),
                        ),
                      ),
              ),
            ),
            if (task.en.isNotEmpty)
              Meaning(task.en, beside: sheet.speaker.beside),
            if (!done) ...[
              if (sheet.mixed.isNotEmpty) ...[
                SizedBox(height: sheet.gapOver),
                GermanText(
                  sheet.mixed,
                  style: context.text.bodyMedium?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ],
              if (place case final place?) ...[
                SizedBox(height: sheet.gapOver),
                place,
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _finished(BuildContext context) {
    if (mending case final mending?) {
      return SizedBox(
        width: double.infinity,
        height: mending.words,
        child: Heard(
          mending.change.to,
          says: says,
          show: task.show,
          child: MendingSentence(
            mending.change,
            progress: becomes,
            says: stands ? task.full : mending.wrong,
          ),
        ),
      );
    }
    if (sheet.whole case final whole?) {
      return Heard(
        whole.frame,
        says: says,
        show: task.show,
        child: SentenceWords(whole, sign: sign),
      );
    }
    final flow = sheet.flow!, word = mine ?? task.answer;
    final move = context.motion(ExerciseTiming.way);
    final signed = switch (task.show) {
      final show? => AnsweredSentence.maybe(
        show: show,
        flow: flow,
        fills: [task.answer],
      ),
      null => null,
    };
    return FlowSentence(
      flow: flow,
      fills: [word],
      empty: const [false],
      move: move,
      pill: AnswerPill(
        text: word,
        style: sheet.bold,
        look: known
            ? CardLook.right
            : stands
            ? CardLook.reveal
            : CardLook.chosen,
        move: move,
        onTap: null,
      ),
      over: switch (says) {
        final says? => SaidMark.on(flow, [task.answer], says, show: task.show),
        null => null,
      },
      sign: signed == null || mine != null
          ? null
          : AnimatedBuilder(
              animation: sign,
              builder: (context, _) => CustomPaint(
                painter: StagePainter(
                  pose: signed.poseAt(sign.value),
                  measure: flow.plain,
                  colors: StageColors.of(context),
                  tag: context.text.labelMedium!.copyWith(height: 1.2),
                  words: false,
                ),
              ),
            ),
    );
  }
}

/// The word that was meant, in sage, as a right pill has it.
class _Right extends StatelessWidget {
  const _Right({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final look = exerciseLook(
      CardLook.right,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: look.fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: look.edge, width: Hairline.state),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: GermanText(
          text,
          style: ExerciseMetrics.ruleStyle(context.text)
              .copyWith(color: look.ink),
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
  Widget build(BuildContext context) {
    final look = exerciseLook(
      CardLook.offered,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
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
                width: 40,
                height: ExerciseMetrics.touch,
                alignment: Alignment.center,
                child: Container(
                  width: 34,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: look.fill,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: look.edge, width: Hairline.state),
                  ),
                  child: Text(
                    letter,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.4),
                    style: context.text.bodyLarge?.copyWith(
                      color: look.ink,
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
