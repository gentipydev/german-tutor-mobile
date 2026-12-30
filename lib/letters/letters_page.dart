import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../chat/writing_consent.dart';
import '../chat/writing_question.dart';
import '../notebook/german_dates.dart';
import '../places/place.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/course_page.dart';
import '../widgets/hint_button.dart';
import '../widgets/hub/hub_drawings.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import 'letter_desk.dart';
import 'letter_models.dart';
import 'letter_parts.dart';
import 'letter_result.dart';
import 'letters_words.dart';

/// "Prüfungsbrief": one letter as in the DTZ. Two tasks to choose from, 30
/// minutes on the clock, a page without any help; then the points by the
/// exam's four criteria.
///
/// Before the first letter it asks whether what they write may go to OpenAI
/// ([WritingConsent], one yes for the chat and the letters).
class LettersPage extends StatefulWidget {
  const LettersPage({
    super.key,
    required this.host,
    required this.close,
    this.item,
    this.clock = DateTime.now,
  });

  final PlaceHost host;
  final VoidCallback close;

  /// The letter whose result it opens at.
  final String? item;
  final DateTime Function() clock;

  @override
  State<LettersPage> createState() => _LettersPageState();
}

enum _View { start, tasks, writing, way, result }

class _LettersPageState extends State<LettersPage> with WidgetsBindingObserver {
  late final _desk = LetterDesk(
    host: () => widget.host,
    allowed: () => WritingConsent.of(widget.host) ?? _agreed,
    clock: widget.clock,
  )..addListener(_changed);
  late final _text = TextEditingController(text: _desk.current?.text);
  final _focus = FocusNode();

  /// Said on this page (without the phone's store nothing else knows it).
  bool _agreed = false;

  /// What waits for the yes that the page asks for.
  VoidCallback? _asking;

  /// A question of the page's own: "Abgeben", "Weglegen".
  bool _handing = false, _dropping = false;

  /// The task folded away, for more room to write.
  bool _folded = false;

  PlaceHost get _host => widget.host;
  bool get _help => _host.help;

  _View get _view => switch (_desk.current) {
    _ when _desk.shown != null =>
      _desk.shown!.status.onItsWay ? _View.way : _View.result,
    null => _View.start,
    final c when c.handedIn => _View.way,
    final c when c.chosen == null => _View.tasks,
    _ => _View.writing,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _text.addListener(() => _desk.write(_text.text));
    unawaited(_desk.open());
    if (widget.item case final id?) unawaited(_desk.show(id));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _desk
      ..removeListener(_changed)
      ..dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // (The clock went on; and a letter that waits may go now.)
      _changed();
      unawaited(_desk.open());
    } else {
      _desk.keepNow();
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Goes on with [next] once they have agreed.
  void _withYes(VoidCallback next) {
    if (_agreed || (WritingConsent.of(_host) ?? false)) {
      next();
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _asking = next);
    }
  }

  Future<void> _agree() async {
    final next = _asking;
    _agreed = true;
    setState(() => _asking = null);
    // (The phone knows it before anything is sent.)
    await WritingConsent.say(_host, given: true);
    if (mounted) next?.call();
  }

  void _choose(String? task) {
    FocusManager.instance.primaryFocus?.unfocus();
    _handing = false;
    _desk.choose(task);
    if (task != null) _text.text = _desk.current?.text ?? '';
  }

  void _drop() {
    _dropping = false;
    _handing = false;
    _desk.drop();
    unawaited(_desk.load());
  }

  void _handIn() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _handing = false);
    unawaited(_desk.handIn());
  }

  bool _back() {
    if (_asking != null) {
      setState(() => _asking = null);
      return true;
    }
    if (_handing || _dropping) {
      setState(() => _handing = _dropping = false);
      return true;
    }
    switch (_view) {
      case _View.result:
        _desk.closeLetter();
        return true;
      case _View.writing:
        _choose(null);
        return true;
      case _View.way when _desk.shown != null:
        _desk.closeLetter();
        return true;
      case _View.start || _View.tasks || _View.way:
        return false;
    }
  }

  // ---- The page -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final current = _desk.current;
    final question = _asking != null;
    return CoursePageFrame(
      onClose: widget.close,
      onBack: _back,
      fromCard: _host.fromCard,
      toEdge: view != _View.writing && !question,
      closeLabel: LetterWords.close,
      middle: current != null && (view == _View.tasks || view == _View.writing)
          ? _Clock(
              left: () => current.leftAt(widget.clock()),
              help: _help,
              onOver: _changed,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: context.motion(AppMotion.standard),
              switchInCurve: AppMotion.curveEnter,
              switchOutCurve: AppMotion.curve,
              layoutBuilder: (now, before) => Stack(
                alignment: Alignment.topCenter,
                children: [...before, ?now],
              ),
              child: KeyedSubtree(
                key: ValueKey((view, _desk.shown?.id)),
                child: view == _View.writing
                    ? _writing(context, current!)
                    : _scrolled(context, switch (view) {
                        _View.start => _start(context),
                        _View.tasks => _tasks(context, current!),
                        _View.way => _onItsWay(context),
                        _View.result || _View.writing => [
                          LetterResult(
                            letter: _desk.shown!,
                            host: _host,
                            now: widget.clock(),
                            unreached: _desk.unreached,
                            onAgain: () =>
                                _withYes(() => unawaited(_desk.again())),
                          ),
                        ],
                      }),
              ),
            ),
          ),
          if (question)
            SafeArea(
              top: false,
              child: WritingQuestion(
                title: LetterWords.anAi,
                tutor: _host.tutor.name,
                onAgree: () => unawaited(_agree()),
                onLater: () => setState(() => _asking = null),
              ),
            ),
        ],
      ),
    );
  }

  Widget _scrolled(BuildContext context, List<Widget> children) =>
      SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          0,
          Space.lg,
          Space.xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );

  Widget _title(BuildContext context, Both text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.md),
    child: LetterLines(
      text,
      help: _help,
      style: context.text.titleLarge,
      header: true,
    ),
  );

  Widget _button(Both text, VoidCallback onPressed, {bool primary = false}) =>
      HintButton(
        text: text.de,
        hint: _help ? text.en : null,
        primary: primary,
        onPressed: onPressed,
      );

  /// Two choices beside each other, or under each other with large text.
  Widget _choice(List<Widget> buttons) => Align(
    alignment: AlignmentDirectional.centerEnd,
    child: Wrap(
      alignment: WrapAlignment.end,
      spacing: Space.xs,
      runSpacing: Space.xs,
      children: buttons,
    ),
  );

  // ---- Before it ------------------------------------------------------------------

  List<Widget> _start(BuildContext context) {
    final data = _desk.data;
    return [
      _title(context, LetterWords.title),
      for (final line in const [
        LetterWords.what,
        LetterWords.then,
        LetterWords.noHelp,
      ]) ...[LetterLines(line, help: _help), const SizedBox(height: Space.sm)],
      const SizedBox(height: Space.sm),
      if (data == null && _desk.failed) ...[
        LetterLines(
          LetterWords.notLoaded,
          help: _help,
          quiet: true,
          live: true,
        ),
        const SizedBox(height: Space.sm),
        _choice([_button(LetterWords.retry, () => unawaited(_desk.load()))]),
      ] else if (data != null) ...[
        LetterLines(LetterWords.left(data.left), help: _help, quiet: true),
        const SizedBox(height: Space.md),
        if (data.left > 0 && data.tasks.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ContinueButton(
              text: LetterWords.begin.de,
              onPressed: () => _withYes(_desk.begin),
            ),
          )
        else if (_host.on('shop'))
          _choice([_button(LetterWords.more, () => _host.open('shop'))]),
      ],
      if (data != null && data.letters.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        SectionHeading(
          LetterWords.mine.de,
          help: _help ? LetterWords.mine.en : null,
        ),
        if (_desk.unreached) ...[
          LetterLines(LetterWords.notReached, help: _help, live: true),
          const SizedBox(height: Space.sm),
        ],
        for (final letter in data.letters) ...[
          _Mine(
            letter,
            now: widget.clock(),
            help: _help,
            onTap: () => unawaited(_desk.show(letter.id)),
          ),
          const SizedBox(height: Space.sm),
        ],
      ],
      const SizedBox(height: Space.lg),
      B1Rule(help: _help),
      const SizedBox(height: Space.lg),
      LetterLines(
        LetterWords.ours,
        help: _help,
        quiet: true,
        style: context.text.bodySmall,
      ),
    ];
  }

  // ---- The tasks ------------------------------------------------------------------

  List<Widget> _tasks(BuildContext context, OpenLetter current) {
    final over = _over(current);
    int words(LetterTask task) =>
        LetterDesk.wordsIn(current.texts[task.id] ?? '');
    // Once the time is over only what is long enough can still be chosen.
    bool open(LetterTask task) => !over || words(task) >= _least;
    return [
      if (over) ...[
        LetterLines(LetterWords.timeOver, help: _help, live: true),
        const SizedBox(height: Space.md),
        if (!current.tasks.any(open)) ...[
          LetterLines(LetterWords.tooShort(_least), help: _help),
          _choice([_button(LetterWords.anew, _drop, primary: true)]),
          const SizedBox(height: Space.md),
        ],
      ],
      _title(context, LetterWords.choose),
      for (final task in current.tasks) ...[
        NotebookCard(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Task(task, help: _help),
              const SizedBox(height: Space.sm),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (words(task) case final n when n > 0)
                    GermanText(
                      LetterWords.words(n),
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    )
                  else
                    const SizedBox(),
                  if (open(task))
                    _button(
                      LetterWords.take,
                      () => _choose(task.id),
                      primary: true,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
      ],
      if (_dropping) ..._reallyDrop() else _choice([_dropButton()]),
    ];
  }

  /// The fewest words that are marked.
  int get _least => _desk.data?.minWords ?? 10;

  bool _over(OpenLetter current) =>
      current.leftAt(widget.clock()) == Duration.zero;

  Widget _dropButton() =>
      _button(LetterWords.drop, () => setState(() => _dropping = true));

  List<Widget> _reallyDrop() => [
    LetterLines(
      _desk.way == LetterWay.lost
          ? LetterWords.reallyDropHere
          : LetterWords.reallyDrop,
      help: _help,
      live: true,
    ),
    const SizedBox(height: Space.sm),
    _choice([
      _button(LetterWords.yesDrop, _drop),
      _button(
        LetterWords.noDrop,
        () => setState(() => _dropping = false),
        primary: true,
      ),
    ]),
  ];

  // ---- Writing ----------------------------------------------------------------------

  Widget _writing(BuildContext context, OpenLetter current) {
    final over = _over(current);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: LayoutBuilder(
        builder: (context, box) {
          // (A small phone, large text and the keyboard: then the page keeps
          // this height and scrolls, and the line being written stays in view.)
          final least = MediaQuery.textScalerOf(context).scale(240);
          final height = math.max(box.maxHeight, least);
          // (The task takes what it needs while the sheet keeps that much, so
          // the way back to the other task is in view when the page opens.)
          final task = math.max(height * 0.42, height - least);
          return SingleChildScrollView(
            physics: height > box.maxHeight
                ? null
                : const NeverScrollableScrollPhysics(),
            child: SizedBox(
              height: height,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: task),
                    child: _FoldedTask(
                      current.chosen!,
                      help: _help,
                      folded: _folded,
                      onFold: () => setState(() => _folded = !_folded),
                      onOther: current.tasks.length > 1
                          ? () => _choose(null)
                          : null,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Expanded(child: _field(context, readOnly: over)),
                  const SizedBox(height: Space.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: height * 0.4),
                    child: SingleChildScrollView(
                      child: _foot(context, current, over: over),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// The sheet to write on. The phone helps with nothing, as in the exam: no
  /// corrections, no suggestions, no capital letters of its own.
  Widget _field(BuildContext context, {required bool readOnly}) {
    final edge = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radii.md),
      borderSide: BorderSide(
        color: context.colors.outlineVariant,
        width: Hairline.state,
      ),
    );
    return Semantics(
      attributedLabel: german(LetterWords.field),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        readOnly: readOnly,
        inputFormatters: [_AtMost(_desk.mostChars)],
        expands: true,
        maxLines: null,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        autofillHints: null,
        spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        textCapitalization: TextCapitalization.none,
        keyboardType: TextInputType.multiline,
        textAlignVertical: TextAlignVertical.top,
        style: context.text.bodyLarge,
        decoration: InputDecoration(
          filled: true,
          fillColor: context.colors.surfaceContainerLowest,
          contentPadding: const EdgeInsets.all(Space.md),
          border: edge,
          enabledBorder: edge,
          focusedBorder: edge.copyWith(
            borderSide: BorderSide(
              color: context.colors.primary,
              width: Hairline.state,
            ),
          ),
        ),
      ),
    );
  }

  Widget _foot(BuildContext context, OpenLetter current, {required bool over}) {
    final n = LetterDesk.wordsIn(current.text);
    if (over && !_desk.longEnough) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LetterLines(LetterWords.tooShort(_least), help: _help, live: true),
          _choice([_button(LetterWords.anew, _drop, primary: true)]),
        ],
      );
    }
    if (_handing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LetterLines(
            _desk.longEnough
                ? LetterWords.reallyHandIn
                : LetterWords.tooShort(_least),
            help: _help,
            live: true,
          ),
          const SizedBox(height: Space.xs),
          _choice([
            _button(
              LetterWords.writeOn,
              () => setState(() => _handing = false),
              primary: !_desk.longEnough,
            ),
            if (_desk.longEnough)
              _button(
                LetterWords.handIn,
                () => _withYes(_handIn),
                primary: true,
              ),
          ]),
        ],
      );
    }
    final full = current.text.length >= _desk.mostChars;
    return Row(
      children: [
        Expanded(
          child: over || full
              ? LetterLines(
                  over ? LetterWords.onlyHandIn : LetterWords.full,
                  help: _help,
                  style: context.text.bodySmall,
                  live: true,
                )
              : GermanText(
                  LetterWords.words(n),
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
        ),
        _button(
          LetterWords.handIn,
          // (Once the time is over there is nothing left to go back to.)
          over
              ? () => _withYes(_handIn)
              : () => setState(() => _handing = true),
          primary: true,
        ),
      ],
    );
  }

  // ---- On its way -------------------------------------------------------------------

  List<Widget> _onItsWay(BuildContext context) {
    final way = _desk.shown != null ? LetterWay.fine : _desk.way;
    final moving = way == LetterWay.fine || way == LetterWay.going;
    final (Both says, Both? more) = switch (way) {
      LetterWay.fine || LetterWay.going =>
        _desk.marking
            ? (LetterWords.marking, LetterWords.takes)
            : (LetterWords.sending, null),
      LetterWay.lost => (
        LetterWords.notSent,
        _desk.waits ? LetterWords.waits : LetterWords.saved,
      ),
      LetterWay.noneLeft => (LetterWords.noneLeft, LetterWords.stillHere),
      LetterWay.refused => (LetterWords.refused, LetterWords.costNothing),
    };
    return [
      const SizedBox(height: Space.lg),
      Center(
        child: SizedBox(
          width: 150,
          height: 100,
          child: _DrawnAgain(moving: moving),
        ),
      ),
      const SizedBox(height: Space.lg),
      LetterLines(
        says,
        help: _help,
        style: context.text.titleMedium,
        centred: true,
        live: true,
      ),
      if (more != null) ...[
        const SizedBox(height: Space.xs),
        LetterLines(more, help: _help, quiet: true, centred: true),
      ],
      if (!moving) ...[
        const SizedBox(height: Space.md),
        if (way != LetterWay.refused)
          Center(
            child: _button(
              LetterWords.sendAgain,
              () => _withYes(() => unawaited(_desk.send())),
              primary: true,
            ),
          ),
        const SizedBox(height: Space.md),
        NotebookCard(
          child: SelectableText(
            _desk.current?.text ?? '',
            style: context.text.bodyMedium,
          ),
        ),
        const SizedBox(height: Space.md),
        if (_dropping) ..._reallyDrop() else _choice([_dropButton()]),
      ],
    ];
  }
}

/// Lets nothing in that would make the text longer than [most]. What is pasted
/// is taken whole or not at all, and there can always be less.
class _AtMost extends TextInputFormatter {
  const _AtMost(this.most);

  final int most;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.text.length <= most ||
          newValue.text.length <= oldValue.text.length
      ? newValue
      : oldValue;
}

/// How much time is left, in minutes, in the row at the top. It is as calm at
/// the end as at the start.
class _Clock extends StatefulWidget {
  const _Clock({required this.left, required this.help, required this.onOver});

  final Duration Function() left;
  final bool help;
  final VoidCallback onOver;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late Both _says = LetterWords.time(widget.left());
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final says = LetterWords.time(widget.left());
    if (says.de == _says.de) return;
    setState(() => _says = says);
    if (widget.left() == Duration.zero) widget.onOver();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    // (A screen reader says it when it matters, not every minute.)
    liveRegion: widget.left() <= const Duration(minutes: 5),
    child: GermanText(
      _says.de,
      style: context.text.labelLarge?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}

/// One of the tasks: the situation, what to write, the four points. Beside the
/// letter ([atWork]) the points come first: they are what one looks back at,
/// and with the keyboard there is room for little more.
class _Task extends StatelessWidget {
  const _Task(this.task, {required this.help, this.atWork = false});

  final LetterTask task;
  final bool help, atWork;

  @override
  Widget build(BuildContext context) {
    final body = context.text.bodyMedium;
    final asks = [
      GermanText(task.situation, style: body),
      const SizedBox(height: Space.sm),
      GermanText(task.write, style: context.text.titleMedium),
    ];
    final points = [
      for (final (i, point) in task.points.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : Space.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.sm,
            children: [
              ExcludeSemantics(child: Text('•', style: body)),
              Expanded(child: GermanText(point, style: body)),
            ],
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: atWork
          ? [...points, const SizedBox(height: Space.md), ...asks]
          : [
              ...asks,
              const SizedBox(height: Space.xs),
              LetterLines(LetterWords.points, help: help),
              const SizedBox(height: Space.xs),
              ...points,
            ],
    );
  }
}

/// The task over the field: it can be folded away, and is one tap away again.
class _FoldedTask extends StatelessWidget {
  const _FoldedTask(
    this.task, {
    required this.help,
    required this.folded,
    required this.onFold,
    this.onOther,
  });

  final LetterTask task;
  final bool help, folded;
  final VoidCallback onFold;
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context) => NotebookCard(
    padding: EdgeInsets.zero,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: !folded,
          attributedLabel: german(LetterWords.theTask.de),
          excludeSemantics: true,
          onTap: onFold,
          child: InkWell(
            onTap: onFold,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      LetterWords.theTask.de,
                      style: context.text.labelLarge?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Icon(
                    folded
                        ? Icons.expand_more_rounded
                        : Icons.expand_less_rounded,
                    color: context.colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!folded)
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                0,
                Space.md,
                Space.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Task(task, help: help, atWork: true),
                  if (onOther case final onOther?)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: HintButton(
                        text: LetterWords.other.de,
                        hint: help ? LetterWords.other.en : null,
                        onPressed: onOther,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// A letter of the learner's, in the list.
class _Mine extends StatelessWidget {
  const _Mine(
    this.letter, {
    required this.now,
    required this.help,
    required this.onTap,
  });

  final LetterBrief letter;
  final DateTime now;
  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final day = capitalized(germanDay(letter.at, now: now));
    final came = switch (letter.status) {
      LetterStatus.marked when letter.points != null => [
        LetterWords.sum(letter.points!.round(), 20).de,
        ?letter.roughly,
      ].join(', '),
      LetterStatus.failed => LetterWords.unmarked.de,
      _ => LetterWords.beingMarked.de,
    };
    final to = LetterWords.to(letter.to);
    return Semantics(
      button: true,
      attributedLabel: german('$to. $day. $came'),
      excludeSemantics: true,
      onTap: onTap,
      child: NotebookCard(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(to, style: context.text.titleMedium),
                  Text(day, style: muted),
                  Text(came, style: context.text.bodyMedium),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: context.colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// The letter's drawing, drawn again and again while it is being marked.
class _DrawnAgain extends StatefulWidget {
  const _DrawnAgain({required this.moving});

  final bool moving;

  @override
  State<_DrawnAgain> createState() => _DrawnAgainState();
}

class _DrawnAgainState extends State<_DrawnAgain>
    with SingleTickerProviderStateMixin {
  late final _pen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(_DrawnAgain old) {
    super.didUpdateWidget(old);
    _move();
  }

  void _move() {
    if (widget.moving && !context.reduceMotion) {
      if (!_pen.isAnimating) unawaited(_pen.repeat());
    } else {
      _pen.value = 1;
    }
  }

  @override
  void dispose() {
    _pen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HubDrawingView(
    drawing: HubDrawing.letter,
    // (Drawn after three quarters of its time, then it rests.)
    progress: CurvedAnimation(
      parent: _pen,
      curve: const Interval(0, 0.75, curve: Curves.easeInOut),
    ),
  );
}
