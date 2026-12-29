import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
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
import '../exercise/set_sentence.dart';
import '../exercise/turning_word.dart';
import '../exercise/verdict.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'stage/answered_sentence.dart';
import 'stage/stage_change.dart';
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
  final _help = GlobalKey(), _line = GlobalKey();
  bool _begun = false, _ruled = false;

  /// What was tried first, where that isn't known to be right or wrong, and what
  /// helps with the second try.
  String? _tried;
  Written? _first;
  RuleReason? _look;

  /// There is no room for that, all in all: the page has to scroll to it.
  bool _hides = false;

  /// It has been read, and what was tried still stands there: "Weiß nicht" is there
  /// again, in the place of a button that has nothing to check.
  bool _wayOut = false;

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
  ((TaskSheet, double), MendingSheet?)? _set;

  /// So far past the paper's upper edge a word can be lifted meanwhile.
  double _over = double.infinity;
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
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    } else if (!widget.cues.active && old.cues.active) {
      _focus.unfocus();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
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
        // (Not sooner: who taps "Prüfen" once more doesn't mean that.)
        after(
          TopicTiming.reading(_look!.de, widget.help ? _look!.en : ''),
          () => setState(() => _wayOut = true),
        );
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

  /// The help in sight above the keyboard, and the line to write on with it: what
  /// has no room beside those two makes way for them, first of all the task. (Where
  /// the page makes room for it, it comes into sight with that.)
  void _showHelp() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_hides || !_scroll.hasClients) return;
    final help = _help.currentContext?.findRenderObject();
    final line = _line.currentContext?.findRenderObject();
    if (help == null || line == null) return;
    final view = RenderAbstractViewport.of(help);
    final to = math.min(
      view.getOffsetToReveal(help, 1).offset + Space.sm,
      view.getOffsetToReveal(line, 0).offset - Space.xs,
    );
    if (to <= _scroll.offset) return;
    // (It is there or it isn't, never cut in half.)
    final lead = _stood?.$2 ?? 0;
    unawaited(ExercisePage.bring(context, _scroll, math.max(to, lead)));
  });

  /// It is answered. ("Weiß nicht" is an answer, too, but not a [given] one: nobody
  /// has said of what may stand there that it is wrong.)
  void _end(
    Recall result, {
    bool given = true,
    RuleReason? why,
    Written? unclear,
  }) {
    if (_result != null) return;
    _focus.unfocus();
    final reduce = context.reduceMotion;
    final typed = given ? _text.text.trim() : '';
    final wrong = result == Recall.notYet && typed.isNotEmpty;
    final leads = reduce || result != Recall.notYet
        ? 0.0
        : _sheet.signs(leads: true)?.leads ?? 0;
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
      _mended = _stands = !wrong && leads == 0;
    });
    widget.onAnswer(result);
    final right = _right;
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
    }
    // (What stands around the gap says which word it is: that shows itself first.)
    if (leads > 0) {
      after(
        ExerciseTiming.takeIn + ExerciseTiming.why,
        () => unawaited(
          _sign.animateTo(leads, duration: StageTiming.sign * leads),
        ),
      );
    }
    if (!_mended) {
      // (Of a whole sentence it is seen where the word goes that stood wrong.)
      after(
        ExerciseTiming.beforeMending(
          context,
          ExerciseTiming.takeIn +
              (leads == 0 &&
                      (_mending != null || _why == null && _forms == null)
                  ? ExerciseTiming.seesWrong
                  : ExerciseTiming.seesWhy),
        ),
        _mend,
      );
      return;
    }
    if (right) {
      InHand.right();
      if (!reduce) unawaited(_ring.forward(from: 0));
    }
    // (Once the word has come from its line.)
    final at = reduce
        ? Duration.zero
        : right
        ? ExerciseTiming.way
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
        ? change.standsAfter
        : Duration.zero;
    after(at, () => setState(() => _stands = true));
    _rule(at == Duration.zero ? ExerciseTiming.ruleAfterWrong : at);
  }

  /// What the learner wrote is what stands in the sentence now: it goes there from
  /// the line it was written on.
  bool get _comesIn => _right || _mine != null && _onPaper;

  /// How the learner's sentence becomes the right one; null: it is another.
  MendingSheet? get _mending {
    final mine = _mine;
    if (mine == null || _task.kind == TaskKind.word) return null;
    if (_set?.$1 != (_sheet, _over)) {
      _set = ((_sheet, _over), _sheet.mending(mine, over: _over));
    }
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
  /// a taller one it does, if that leaves it too little.)
  static double _keyboardOn(double height) => height < 700 ? 216 : 291;

  // The sentence on its paper, by width, text scale, the room it has, and how large
  // it may be at most.
  final _sheets = <(double, TextScaler, int, bool, double), TaskSheet>{};
  late TaskSheet _sheet;
  (double, TextScaler)? _answeredFor;

  /// How the page stood while it was open, and how tall the task was in its window.
  (PageZones, double)? _stood;

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    final text = context.text;
    final width =
        room.width - 2 * ExerciseMetrics.side - 2 * ExerciseMetrics.inset;
    // (The keyboard's place is taken off the page already: a page is told
    // nothing of it.)
    final view = View.of(context), dots = view.devicePixelRatio;
    final up = view.viewInsets.bottom / dots;
    final thought = _keyboardOn(view.physicalSize.height / dots);
    final spare = math.max(0.0, thought - up - view.padding.bottom / dots);
    // The room there is without it. (Behind it is the screen's lower edge, which the
    // page keeps free.)
    final edge =
        math.max(0.0, view.viewPadding.bottom - view.padding.bottom) / dots;
    final page = PageRoom(
      room.width,
      room.height + math.max(0, up - edge),
      lead: room.lead,
      last: room.last,
      verdict: room.verdict,
    );
    // (Answered, it stays as it is while the keyboard goes.)
    double tall(String s, TextStyle? style) =>
        ExerciseMetrics.heightOf(s, style, scaler: scaler, width: width);
    double helps(RuleReason look) =>
        tall(look.de, ExerciseMetrics.reasonStyle(text)) +
        (widget.help ? tall(look.en, text.bodySmall) : 0);
    if (_result == null || _answeredFor != (width, scaler)) {
      final has =
          room.free - spare - (room.last ? 0 : ExerciseMetrics.overKeys);
      _answeredFor = (width, scaler);
      if (_sheets.length > 24) _sheets.clear();
      // (Where a hint has no room under the sentence, the task leaves for it.)
      final hint = PageZones.said(0, helps(_task.looks));
      final misses = room.lead == 0 ? 0.0 : math.max(0.0, hint - room.lead);
      TaskSheet within(double most, {double largest = double.infinity}) =>
          _sheets[(
            width,
            scaler,
            (most / 4).floor(),
            room.last,
            largest,
          )] ??= TaskSheet.of(
            _task,
            text: text,
            scaler: scaler,
            width: width,
            seed: widget.seed,
            writes: true,
            most: most,
            helps: hint,
            misses: misses,
            last: room.last,
            larger: ExerciseMetrics.larger(scaler, tall: page.tall),
            largest: largest,
          );
      _sheet = within(has + math.max(0, up - thought));
      if (_sheet.open > has) {
        _sheet = within(has, largest: _sheet.bold.fontSize!);
      }
    }
    final open = _result == null;
    final ends = AppMotion.settle.transform(_ends.value);
    final look = _look, answered = _mending?.tall ?? _sheet.answered;
    // (What was struck, or the word that was meant, is a line or two.)
    final says = open
        ? 0.0
        : (_mine != null && _onPaper ? 0 : 2 * ExerciseMetrics.touch) +
              FormStrip.roomOf(
                _forms,
                text: text,
                scaler: scaler,
                width: width,
              ) +
              PageReason.heightOf(
                show: _task.show,
                why: _why,
                help: widget.help,
                text: text,
                scaler: scaler,
                width: width,
              );
    if (open) {
      PageZones at(double reason) => PageZones.of(
        room,
        whole: true,
        spare: spare,
        paper: _sheet.open,
        verdict: 0,
        reason: reason,
        // (Where the hint has no room beside the task, that leaves for it. Else it
        // was the line to write on that went out of sight: 2026-12-29.)
        ends: _sheet.open + PageZones.said(0, helps(_task.looks)),
        keyboard: (up / 240).clamp(0.0, 1.0),
      );
      final most = look == null ? 0.0 : helps(look);
      _hides = most > 0 && at(most).scrolls;
      final zones = at(AppMotion.settle.transform(_looks.value) * most);
      _stood = (zones, room.lead);
      return zones;
    }
    // Answered, the page is laid out for the room it has without the keyboard, and
    // the paper goes straight there, however that leaves.
    final there = PageZones.of(
      page,
      over: _mending?.over ?? 0,
      paper: answered,
      reason: says,
    );
    _over = there.over;
    return switch (_stood) {
      (final stood, final lead) when ends < 1 || up > 0 => there.comingFrom(
        stood,
        ends,
        down: room.lead - lead,
        height: room.height,
      ),
      _ => there,
    };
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
          answered: !open,
          hints: open && _look != null,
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
              written: _comesIn,
              waits: !open && !_mended && !_onPaper,
              mine: _turns && !_mended ? _mine : null,
              mending: _mending,
              becomes: _becomes,
              stands: _stands,
            ),
          ),
          forms: switch (_forms) {
            final row? => FormStrip(
              row,
              shown: _mine != null || _ruled,
              mended: _mended,
            ),
            null => null,
          },
          // (Of two orders that may both be right neither is judged.)
          verdict: open || _unclear != null
              ? null
              : _right
              ? Verdict.right
              : Verdict.missed,
          verdicts: open || _unclear != null
              ? const []
              : const [Verdict.missed],
          reason: open ? _looking(context) : _written(context),
          foot: FootTurn(
            which: open,
            child: open
                ? RiseIn(progress: _in, index: 1, count: 2, child: _foot())
                : PageFoot(step: FootStep.next, onNext: widget.cues.onNext),
          ),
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
        key: _line,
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
          fillColor: color.withValues(alpha: TaskSheet.fill),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: TaskSheet.beside - TaskSheet.fields,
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
  /// while there is nothing (else) to check, and "Prüfen" from the first letter on.
  /// All of it in one row, whatever the phone: over a keyboard there is no room for
  /// two.
  Widget _foot() {
    final small = MediaQuery.sizeOf(context).width < 360;
    final side = small ? Space.sm : Space.md;
    final row = ValueListenableBuilder(
      valueListenable: _text,
      builder: (context, value, _) {
        final typed = value.text.trim(), same = typed == _tried;
        final out = typed.isEmpty || same && _wayOut;
        return Row(
          children: [
            Expanded(child: _LetterKeys(onLetter: _put)),
            // (One place, as wide as the wider one.)
            Stack(
              alignment: Alignment.center,
              children: [
                _Quiet(
                  quiet: !out,
                  gone: true,
                  child: UnsureButton(
                    onPressed: () => _end(Recall.notYet, given: false),
                  ),
                ),
                _Quiet(
                  quiet: typed.isEmpty || same,
                  gone: out,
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
      padding: EdgeInsets.only(right: side, bottom: side),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: small ? 1.2 : 2,
        child: small
            ? FilledButtonTheme(
                data: FilledButtonThemeData(
                  style: FilledButtonTheme.of(context).style?.copyWith(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: Space.md),
                    ),
                  ),
                ),
                child: row,
              )
            : row,
      ),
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
        Semantics(liveRegion: true, child: StruckWords(_text.text.trim())),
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
    with TickerProviderStateMixin, StepTimers {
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
  bool _begun = false, _shown = false, _ruled = false;

  /// How it went, as the learner says.
  Recall? _went;

  /// There is no room for the rule beside the sentence, which stays to compare with:
  /// it is still to come then, and the page doesn't turn without it.
  bool _waits = false;

  @override
  bool get stepActive => widget.cues.active;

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
    if (widget.cues.active && !old.cues.active) resumeTimers();
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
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
    final reduce = context.reduceMotion;
    if (reduce) {
      _asks.value = 1;
    } else {
      // (On a small phone the paper has to leave their place first.)
      after(ExerciseTiming.leaves, () => unawaited(_asks.forward()));
    }
    // (First the sentence, then what it shows.)
    after(context.motion(ExerciseTiming.rule), () {
      setState(() => _ruled = true);
      if (reduce) {
        _sign.value = 1;
      } else {
        unawaited(_sign.forward());
      }
    });
  }

  void _answer(Recall recall) {
    if (_went != null) return;
    setState(() => _went = recall);
    widget.onRecall(recall);
    if (!_waits) widget.cues.onNext();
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
      larger: ExerciseMetrics.larger(scaler, tall: room.tall),
    );
    _rows = PillRows.of(
      [for (final (_, de, _) in SayTaskView.answers) de],
      english: widget.help
          ? [for (final (_, _, en) in SayTaskView.answers) en]
          : null,
      text: text,
      scaler: scaler,
      width: width,
      most: math.max(room.free / 3, room.free - _sheet.open - 28),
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
      compares: _went == null,
      onStay: () => _waits = true,
      verdicts: const [],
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
          judged: false,
        ),
      ),
      reason: PageReason.says(task.show, null)
          ? PageReason(shown: _ruled, help: widget.help, show: task.show)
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
                  look: switch (_went) {
                    null => CardLook.offered,
                    final went when went == recall => CardLook.chosen,
                    _ => CardLook.dimmed,
                  },
                  onTap: _went == null ? () => _answer(recall) : null,
                ),
              ),
            ),
      ],
      // (The three answers are the way on, but where the rule is still to come.)
      foot: PageFoot(
        step: !_shown
            ? FootStep.check
            : _went != null && _waits
            ? FootStep.next
            : FootStep.none,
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
    bool writes = false,
    double most = double.infinity,
    double helps = 0,
    double misses = 0,
    bool last = false,
    List<double> larger = const [],
    double largest = double.infinity,
  }) {
    TaskSheet at(double size, {bool tight = false}) => TaskSheet._(
      task,
      text: text,
      scaler: scaler,
      width: width,
      size: size,
      seed: seed,
      writes: writes,
      tight: tight,
    );
    const all = ExerciseMetrics.sentence;
    final sizes = [
      for (final size in all)
        if (size <= largest || size == all.last) size,
    ];
    // With room for what helps with a second try, if that costs one size at the most:
    // then nothing has to move as that comes. Else the sentence is as large as on any
    // other page, and the task leaves for the hint; [misses] is what is too little
    // even then.
    for (final (most, least) in [
      (most - helps, helps > 0 ? all[1] : all.last),
      if (helps > 0) (most - misses, all.last),
      if (misses > 0) (most, all.last),
    ]) {
      for (final size in sizes) {
        if (size < least) break;
        var sheet = at(size);
        // (Without a keyboard, one that is too long even at the last is set a little
        // smaller, as on any other page: that is how its lines were found.)
        if (size == sizes.last && !sheet._fits && !writes) {
          sheet = at(sheet.size);
        }
        if (!sheet._fits || sheet.open > most) continue;
        if (size == sizes.last || sheet._lines <= ExerciseMetrics.lines) {
          // (Even larger it is only where all of that has its room.)
          return size < all.first || least == all.last && helps > 0
              ? sheet
              : ExerciseMetrics.grown(
                  sheet,
                  larger,
                  at: at,
                  lines: (sheet) =>
                      sheet._fits && sheet.open <= most ? sheet._lines : null,
                );
        }
      }
    }
    // Over a keyboard: without the room its finished sentence will need; and
    // where there is no more to be had, a little smaller.
    for (final size in [
      if (writes) ...sizes,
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
      sheet = at(size, tight: writes);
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
    final meaning = Meaning.heightOf(
      task.en,
      text: text,
      scaler: scaler,
      width: width,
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
    )..layout(maxWidth: width - 2 * beside - _caret);
    this.lines = gap ? 1 : answer.computeLineMetrics().length.clamp(1, 3);
    final line = _line = answer.preferredLineHeight;
    answer.dispose();
    _under = sentence + meaning + words + gapOver;
    _around = frame + meaning;
    // (While it is written the paper has other things to hold.)
    open =
        (frame +
                sentence +
                meaning +
                words +
                (writes ? gapOver + this.lines * line + 2 * around : 0))
            .ceilToDouble();
    finished = math.max(done, tight ? 0 : sentence);
    answered = (_around + finished).ceilToDouble();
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
  /// or needs more room than that. [over]: so far past the paper's upper edge a word
  /// can be lifted.
  MendingSheet? mending(String wrong, {double over = double.infinity}) {
    final whole = this.whole;
    if (whole == null) return null;
    final [right, mine] = _withWrong(wrong);
    if (!mine.mends || mine.lines > right.lines || right.size != whole.size) {
      return null;
    }
    final words = math.max(right.height, mine.height);
    return (
      change: mine.into(right, room: over + edge),
      wrong: wrong,
      words: words,
      tall: math.max(answered, (_around + words).ceilToDouble()),
      over: mine.over,
    );
  }

  /// The finished sentence for its rule's sign, with [on] in its gap meanwhile; null: a
  /// whole one, or a rule without a sign. [leads]: it begins with what decides.
  AnsweredSentence? signs({String? on, bool leads = false}) =>
      switch ((task.show, flow)) {
        (final show?, final flow?) => AnsweredSentence.maybe(
          show: show,
          flow: flow,
          fills: [task.answer],
          on: [on ?? task.answer],
          leads: leads,
        ),
        _ => null,
      };

  /// Whether [word] has room in the gap of its line.
  bool takes(String word) =>
      flow!.layout([word]).runs.every((run) => run.rect.right <= width + 0.5);

  /// How far from the edge of its place a word is written, of which a text field
  /// adds so much by itself; the caret's room after it; and that place's corners.
  static const beside = 16.0, fields = 4.0, _caret = 3.0, round = 14.0;

  /// How strong its fill is.
  static const fill = 0.06;

  /// How far under the sentence's first line the place to write in begins; and how
  /// tall it is.
  late final double _under, _line;
  double get place => lines * _line + 2 * around;

  /// Where the words of [flow] stand while the task is asked ([span]), and the line
  /// of its gap. The finished sentence comes from there: so none of its words is
  /// ever there twice.
  late final FlowPlaces asked = _places(flow!);

  FlowPlaces _places(ExerciseFlow flow) {
    const ink = Color(0xFF000000);
    final span = this.span(line: ink, ink: ink);
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: flow.plain.scaler,
    )..layout(maxWidth: width);
    final set = painter.computeLineMetrics();
    Rect box(int from, int to) {
      final box = painter
          .getBoxesForSelection(
            TextSelection(baseOffset: from, extentOffset: to),
          )
          .first
          .toRect();
      final line = set.firstWhere(
        (line) => box.center.dy < line.baseline + line.descent,
        orElse: () => set.last,
      );
      return Rect.fromLTWH(
        box.left,
        line.baseline - line.ascent,
        box.width,
        flow.plain.height,
      );
    }

    // (What stands in the gap's place is longer than its three marks.)
    final shown = task.shown, at = shown.indexOf('___');
    final more = span.toPlainText().length - shown.length;
    var from = 0;
    final words = <Rect>[];
    for (final word in flow.words) {
      from = shown.indexOf(word, from);
      final start = from < at ? from : from + more;
      words.add(box(start, start + word.length));
      from += word.length;
    }
    final line = box(at, at + 6);
    painter.dispose();
    return (
      words: words,
      gap: Rect.fromCenter(
        center: line.center,
        width: line.width,
        height: flow.slotHeight,
      ),
    );
  }

  /// Where a [word] is that the learner has written, as a pill in the gap has it.
  Rect wrote(String word) => Rect.fromLTWH(
    beside - flow!.beside,
    _under + place / 2 - flow!.slotHeight / 2,
    flow!.widthOf(word),
    flow!.slotHeight,
  );

  /// The same of a sentence: its first line's top left corner.
  Offset get wroteAt => Offset(beside, _under + around);

  final RuleTask task;

  /// A line's room; and what stands around the finished sentence.
  final double width;
  late final double _around;

  /// The paper's edge over and under what stands on it; over the words to use
  /// and the place to write in; and over and under what is written there.
  final double edge, gapOver, around;
  final TextStyle bold;
  late final TextStyle given;
  final String mixed;

  /// The finished sentence: with the missing word on its pill, or whole.
  late final ExerciseFlow? flow;
  late final SetSentence? whole;
  double get size => flow?.size ?? whole!.size;
  late final bool _fits;
  late final int _lines;

  /// The room of the sentence, asked and [finished]; and of the paper, [open] and
  /// [answered].
  late final double sentence, finished, open, answered;

  /// How many the place to write in has.
  late final int lines;

  /// The sentence with its gap and the word's plain form after it, as a
  /// textbook has them ("Ich habe ______ (ein) Bruder."). [words]: its own words'
  /// ink, if it isn't the page's.
  TextSpan span({required Color line, required Color ink, Color? words}) {
    final parts = task.shown.split('___');
    return TextSpan(
      style: words == null ? given : given.copyWith(color: words),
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
///
/// What was [written] goes from its line into the sentence, as every answer goes to
/// its gap, and the words around it make room (2026-12-28: until then the one
/// sentence faded into the other).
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
    this.judged = true,
    this.place,
    this.written = false,
    this.waits = false,
    this.mine,
    this.mending,
    this.becomes = kAlwaysDismissedAnimation,
    this.stands = true,
  });

  final RuleTask task;
  final TaskSheet sheet;
  final double height;
  final bool done;
  final Animation<double> sign;

  /// The learner wrote it right: light leaves the paper as this runs.
  final Animation<double>? right;
  final bool known;

  /// The page says how it went; else the learner will (said aloud).
  final bool judged;
  final Widget? place;

  /// What stands in the sentence once it is [done] is what the learner wrote.
  final bool written;

  /// Done, but what is right is still to come: a whole sentence stands as it was
  /// asked, and a gap is a place for a word.
  final bool waits;

  /// The learner's wrong word in the gap, before it turns into the right one.
  final String? mine;

  /// Their wrong sentence, which [becomes] the right one.
  final MendingSheet? mending;
  final Animation<double> becomes;

  /// What is right stands there by now.
  final bool stands;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final said = task.shown.replaceFirst('___', '…');
    final there = done && (!waits || sheet.flow != null);
    // (Of a sentence with a gap only the gap goes: its words are the finished one's
    // from now on.)
    final asked = ExcludeSemantics(
      excluding: done && !waits,
      child: AnimatedOpacity(
        opacity: there ? 0 : 1,
        duration: context.motion(ExerciseTiming.leaves),
        child: Semantics(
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
                words: there && sheet.flow != null
                    ? Colors.transparent
                    : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
    return PagePaper(
      height: height,
      ring: right,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: ExerciseMetrics.inset,
          vertical: sheet.edge,
        ),
        // (What comes from its line goes over all that lies between.)
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // (What it means goes along with the words over it.)
                AnimatedContainer(
                  duration: there
                      ? context.motion(ExerciseTiming.way)
                      : Duration.zero,
                  curve: AppMotion.settle,
                  height: there
                      ? math.max(sheet.finished, mending?.words ?? 0)
                      : sheet.sentence,
                ),
                if (task.en.isNotEmpty) _means(context, passed: there),
                if (!done) ..._asks(context, place) else _asked(context),
              ],
            ),
            Positioned(top: 0, left: 0, right: 0, child: asked),
            if (there)
              Positioned(top: 0, left: 0, right: 0, child: _finished(context)),
          ],
        ),
      ),
    );
  }

  /// What only the question has: the words to use, and the [place] to write in.
  List<Widget> _asks(BuildContext context, Widget? place) => [
    if (sheet.mixed.isNotEmpty) ...[
      SizedBox(height: sheet.gapOver),
      GermanText(
        sheet.mixed,
        style: context.text.bodyMedium?.copyWith(color: context.colors.primary),
      ),
    ],
    if (place != null) ...[SizedBox(height: sheet.gapOver), place],
  ];

  /// That as it leaves, once there is an answer: under what the sentence means, and
  /// without any room of its own. (What was written is on its way already, so the place
  /// for it is empty.)
  Widget _asked(BuildContext context) {
    final color = context.colors.primary;
    final bare = SizedBox(
      height: sheet.place,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: TaskSheet.fill),
          borderRadius: BorderRadius.circular(TaskSheet.round),
          border: Border.all(color: color, width: Hairline.state),
        ),
      ),
    );
    return SizedBox(
      height: 0,
      child: OverflowBox(
        alignment: Alignment.topCenter,
        maxHeight: double.infinity,
        child: ExcludeSemantics(
          child: TweenAnimationBuilder(
            tween: Tween<double>(begin: 1, end: 0),
            duration: context.motion(ExerciseTiming.leaves),
            builder: (context, t, child) => t == 0
                ? const SizedBox.shrink()
                : Opacity(opacity: t, child: child),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _asks(context, place == null ? null : bare),
            ),
          ),
        ),
      ),
    );
  }

  /// What it means. A whole sentence on its way up goes over that, so it leaves for
  /// as long.
  Widget _means(BuildContext context, {required bool passed}) =>
      TweenAnimationBuilder(
        tween: Tween<double>(
          end: passed && written && sheet.whole != null ? 1 : 0,
        ),
        duration: context.motion(ExerciseTiming.way),
        builder: (context, t, child) => Opacity(
          opacity: t == 0 ? 1 : math.max(1 - 5 * t, 2.5 * t - 1.5).clamp(0, 1),
          child: child,
        ),
        child: Meaning(task.en),
      );

  Widget _finished(BuildContext context) {
    final move = context.motion(ExerciseTiming.way);
    final Widget? sentence = switch ((mending, sheet.whole)) {
      (final mending?, _) => SizedBox(
        width: double.infinity,
        height: mending.words,
        child: MendingSentence(
          mending.change,
          progress: becomes,
          says: stands ? task.full : mending.wrong,
        ),
      ),
      (_, final whole?) => SentenceWords(whole, sign: sign),
      _ => null,
    };
    if (sentence != null) {
      return written
          ? TweenAnimationBuilder<Offset>(
              tween: Tween(
                begin: move == Duration.zero ? null : sheet.wroteAt,
                end: Offset.zero,
              ),
              duration: move,
              curve: AppMotion.settle,
              builder: (context, at, child) =>
                  Transform.translate(offset: at, child: child),
              child: sentence,
            )
          : Appears(shown: true, curve: Appears.after, child: sentence);
    }
    final flow = sheet.flow!, word = mine ?? task.answer;
    final signed = sheet.signs(on: word, leads: judged && !known);
    final pill = AnswerPill(
      text: word,
      style: sheet.bold,
      look: !judged
          ? CardLook.idle
          : known
          ? CardLook.right
          : stands
          ? CardLook.reveal
          : CardLook.chosen,
      typed: written,
      move: move,
      onTap: null,
    );
    return ExcludeSemantics(
      excluding: waits,
      child: FlowSentence(
        flow: flow,
        fills: [word],
        empty: [waits],
        move: move,
        from: (
          words: sheet.asked.words,
          gap: written ? sheet.wrote(word) : flow.layout([word]).slots.single,
        ),
        pill: waits
            ? null
            : written
            ? pill
            : Appears(shown: true, curve: Appears.after, child: pill),
        sign: signed == null ? null : SentenceSign(signed, t: sign, move: move),
        over: signed == null ? null : SignedLetters(signed, t: sign),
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

/// ä ö ü ß, for a keyboard that hides them. Each takes a touch on
/// [ExerciseMetrics.touch] in both directions, and shows as a somewhat smaller key.
/// The first one stands on the paper's edge as far as there is room for that.
class _LetterKeys extends StatelessWidget {
  const _LetterKeys({required this.onLetter});

  final ValueChanged<String> onLetter;

  static const letters = ['ä', 'ö', 'ü', 'ß'];

  /// So much of a key's place shows nothing, on each side.
  static const _around = 4.0;

  @override
  Widget build(BuildContext context) {
    final look = exerciseLook(
      CardLook.offered,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    Widget key(String letter, double width) => Semantics(
      button: true,
      attributedLabel: german(letter),
      onTap: () => onLetter(letter),
      excludeSemantics: true,
      child: Pressable(
        onTap: () => onLetter(letter),
        child: SizedBox(
          width: width,
          height: ExerciseMetrics.touch,
          child: Padding(
            padding: const EdgeInsets.all(_around),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: look.fill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: look.edge, width: Hairline.state),
              ),
              child: Center(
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
      ),
    );
    return LayoutBuilder(
      builder: (context, room) {
        final width = math.min(
          ExerciseMetrics.touch,
          room.maxWidth / letters.length,
        );
        final spare = room.maxWidth - width * letters.length;
        return Padding(
          padding: EdgeInsets.only(
            left: math.min(spare / 2, ExerciseMetrics.side - _around),
          ),
          child: Row(
            children: [for (final letter in letters) key(letter, width)],
          ),
        );
      },
    );
  }
}

/// A button that isn't of use yet: pale, or ([gone]) not there. (Where one goes and
/// another comes in its place, the one is gone before the other can be read, as at
/// every page's foot.)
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
    curve: quiet && gone
        ? const Interval(0, 0.4, curve: Curves.easeOut)
        : const Interval(0.3, 1, curve: Curves.easeOut),
    child: IgnorePointer(
      ignoring: quiet,
      child: ExcludeSemantics(excluding: quiet, child: child),
    ),
  );
}
