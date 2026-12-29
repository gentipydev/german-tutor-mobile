/// The exercise lab (`lib/main_exercise_lab.dart`): every kind of exercise as a
/// round of a rule has it, a whole round and its end, answered by hand or by the
/// lab's own ([LabHand]); light and dark, with large text, on a small phone, with
/// reduce motion, without the English, and in slow motion; and as on a phone that
/// knows none of the gestures yet.
///
/// Not part of the app: nothing that `lib/main.dart` reaches imports it.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../grammar/rule_practice.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/system_bars.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart' show TopicLevel;
import '../widgets/ambient_backdrop.dart';
import '../widgets/course/course_page.dart';
import '../widgets/exercise/shows_once.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/grammar/round_end.dart';
import '../widgets/progress_dot.dart';
import '../widgets/topics/step_cues.dart';
import 'exercise_kinds.dart';
import 'lab_hand.dart';
import 'lab_rounds.dart';

/// How everything is shown.
@immutable
class LabLook {
  const LabLook({
    this.answer = LabAnswer.hand,
    this.drags = false,
    this.dark = false,
    this.scale = 1,
    this.small = false,
    this.reduceMotion = false,
    this.help = true,
    this.shows = false,
    this.slow = 1,
    this.stage = RuleStage.choose,
  });

  /// Who answers, and how; [drags]: carries what can be carried.
  final LabAnswer answer;
  final bool drags;

  final bool dark, reduceMotion;

  /// The learner's text size, and the smallest phone's screen (320 × 568).
  final double scale;
  final bool small;

  /// English under the German, as at A0 and A1.
  final bool help;

  /// Every gesture is new to the phone, each time something is opened, and shows
  /// itself ([KnownGestures]).
  final bool shows;

  /// So many times slower, the timers too.
  final double slow;

  /// How far the learner of a round is with its rule.
  final RuleStage stage;

  LabLook copyWith({
    LabAnswer? answer,
    bool? drags,
    bool? dark,
    double? scale,
    bool? small,
    bool? reduceMotion,
    bool? help,
    bool? shows,
    double? slow,
    RuleStage? stage,
  }) => LabLook(
    answer: answer ?? this.answer,
    drags: drags ?? this.drags,
    dark: dark ?? this.dark,
    scale: scale ?? this.scale,
    small: small ?? this.small,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    help: help ?? this.help,
    shows: shows ?? this.shows,
    slow: slow ?? this.slow,
    stage: stage ?? this.stage,
  );
}

/// What the lab shows now, and how: its switches change it, and so does a tool
/// from outside ([told]).
class LabControl extends ChangeNotifier {
  LabLook _look = const LabLook();
  String? _open;
  int _go = 0;

  LabLook get look => _look;
  set look(LabLook look) {
    _look = look;
    timeDilation = look.slow;
    notifyListeners();
  }

  /// What is open: a kind's name or one of [others]; null: the list.
  String? get open => _open;

  /// How often something was opened: the same thing again begins anew.
  int get go => _go;

  /// Besides the kinds: a rule's card with its round, a round of kinds as unlike
  /// each other as can be, and the end of one alone.
  static const others = ['round', 'mixed', 'end'];
  static List<String> get all => [
    for (final kind in kinds) kind.name,
    ...others,
  ];

  void show(String? what) {
    assert(what == null || all.contains(what));
    _open = what;
    _go++;
    notifyListeners();
  }

  /// A few switches at once and what to open, by their names, as a tool has them:
  /// `{open: gap, answer: wrong, dark: true, scale: 1.6}`. What it doesn't name
  /// stays as it is; `open: list` closes what is open.
  void told(Map<String, String> what) {
    bool? on(String name) => switch (what[name]) {
      null => null,
      final value => value == 'true',
    };
    look = _look.copyWith(
      answer: LabAnswer.values.asNameMap()[what['answer']],
      drags: on('drags'),
      dark: on('dark'),
      scale: double.tryParse(what['scale'] ?? ''),
      small: on('small'),
      reduceMotion: on('reduceMotion'),
      help: on('help'),
      shows: on('shows'),
      slow: double.tryParse(what['slow'] ?? ''),
      stage: RuleStage.values.asNameMap()[what['stage']],
    );
    if (what['open'] case final open?) show(open == 'list' ? null : open);
  }

  @override
  void dispose() {
    timeDilation = 1;
    super.dispose();
  }
}

class ExerciseLab extends StatelessWidget {
  const ExerciseLab({super.key, required this.control});

  final LabControl control;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: control,
    builder: (context, _) {
      final look = control.look;
      return MaterialApp(
        title: 'Exercise lab',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: look.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => SystemBars.wrap(
          context,
          MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(look.scale),
              disableAnimations: look.reduceMotion,
            ),
            child: child!,
          ),
        ),
        home: AmbientWash(
          child: switch (control.open) {
            null => _LabList(control: control),
            final what => _LabStage(
              key: ValueKey(control.go),
              what: what,
              look: look,
              onClose: () => control.show(null),
              onAgain: () => control.show(what),
            ),
          },
        ),
      );
    },
  );
}

/// The switches, and everything there is to open.
class _LabList extends StatelessWidget {
  const _LabList({required this.control});

  final LabControl control;

  @override
  Widget build(BuildContext context) {
    final look = control.look;
    void set(LabLook to) => control.look = to;
    Widget row(String name, List<Widget> chips) => Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Wrap(
        spacing: Space.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(name, style: context.text.labelMedium),
          ...chips,
        ],
      ),
    );
    Widget chip(String key, String text, bool on, LabLook to) => ChoiceChip(
      key: ValueKey('lab-$key'),
      label: Text(text),
      selected: on,
      onSelected: (_) => set(to),
    );
    Widget toggle(String key, String text, bool on, LabLook to) => FilterChip(
      key: ValueKey('lab-$key'),
      label: Text(text),
      selected: on,
      onSelected: (_) => set(to),
    );
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: MediaQuery.paddingOf(context) + const EdgeInsets.all(Space.lg),
        children: [
          Text('Exercise lab', style: context.text.titleLarge),
          const SizedBox(height: Space.md),
          row('Answer', [
            for (final answer in LabAnswer.values)
              chip(
                'answer-${answer.name}',
                answer == LabAnswer.hand ? 'by hand' : answer.name,
                look.answer == answer,
                look.copyWith(answer: answer),
              ),
            toggle(
              'drags',
              'drags',
              look.drags,
              look.copyWith(drags: !look.drags),
            ),
          ]),
          row('Text', [
            for (final scale in const [1.0, 1.3, 1.6, 2.0])
              chip(
                'scale-$scale',
                '$scale',
                look.scale == scale,
                look.copyWith(scale: scale),
              ),
          ]),
          row('Speed', [
            for (final slow in const [1.0, 3.0, 8.0])
              chip(
                'slow-${slow.round()}',
                slow == 1 ? 'as it is' : '${slow.round()} × slower',
                look.slow == slow,
                look.copyWith(slow: slow),
              ),
          ]),
          row('Round at', [
            for (final stage in RuleStage.values)
              chip(
                'stage-${stage.name}',
                stage.name,
                look.stage == stage,
                look.copyWith(stage: stage),
              ),
          ]),
          row('Look', [
            toggle('dark', 'dark', look.dark, look.copyWith(dark: !look.dark)),
            toggle(
              'reduceMotion',
              'reduce motion',
              look.reduceMotion,
              look.copyWith(reduceMotion: !look.reduceMotion),
            ),
            toggle(
              'help',
              'English help',
              look.help,
              look.copyWith(help: !look.help),
            ),
            toggle(
              'small',
              'small phone',
              look.small,
              look.copyWith(small: !look.small),
            ),
            toggle(
              'shows',
              'new to its gestures',
              look.shows,
              look.copyWith(shows: !look.shows),
            ),
          ]),
          const Divider(),
          for (final what in LabControl.all)
            ListTile(
              key: ValueKey('lab-open-$what'),
              dense: true,
              title: Text(what),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => control.show(what),
            ),
        ],
      ),
    );
  }
}

/// One thing that is open, and the lab's hand over it.
class _LabStage extends StatefulWidget {
  const _LabStage({
    super.key,
    required this.what,
    required this.look,
    required this.onClose,
    required this.onAgain,
  });

  final String what;
  final LabLook look;
  final VoidCallback onClose, onAgain;

  @override
  State<_LabStage> createState() => _LabStageState();
}

class _LabStageState extends State<_LabStage> {
  final _stage = GlobalKey();
  final _learner = <RuleStage, LabLearner>{};
  LabHand? _hand;
  String? _lost;

  /// Until the hand begins, everything has come in; and longer before "Üben",
  /// where the rule shows itself first.
  static const _comesIn = 1300, _shows = 2600;

  @override
  void initState() {
    super.initState();
    KnownGestures.current = KnownGestures(
      widget.look.shows ? const [] : Gesture.values,
    );
    if (widget.look.answer != LabAnswer.hand && widget.what != 'end') {
      _hand = LabHand(() => _stage.currentContext, drags: widget.look.drags);
      unawaited(_answers(_hand!));
    }
  }

  Future<void> _answers(LabHand hand) async {
    final how = widget.look.answer;
    try {
      if (!LabControl.others.contains(widget.what)) {
        await hand.wait(_comesIn);
        await hand.answer(how);
        return;
      }
      await hand.wait(_shows);
      await hand.tapText(GrammarCardView.practise);
      await hand.round(how);
    } on LabLost catch (lost) {
      if (mounted) setState(() => _lost = '$lost');
    }
  }

  @override
  void dispose() {
    _hand?.lift();
    super.dispose();
  }

  Widget _shown(BuildContext context) => switch (widget.what) {
    'round' => _round(verbFinalCard: true),
    'mixed' => _round(verbFinalCard: false),
    'end' => _LabEnd(help: widget.look.help, onDone: widget.onClose),
    final name => RoundFrame(
      onClose: widget.onClose,
      child: kinds
          .firstWhere((kind) => kind.name == name)
          .view(
            help: widget.look.help,
            // (What the lab's hand has answered stays there to be looked at.)
            cues: StepCues.alone(onNext: _hand == null ? widget.onAgain : null),
          ),
    ),
  };

  Widget _round({required bool verbFinalCard}) => CoursePageFrame(
    onClose: widget.onClose,
    child: GrammarCardView(
      card: verbFinalCard ? verbFinal : mixed,
      help: widget.look.help,
      level: TopicLevel.a1,
      learner: _learner[widget.look.stage] ??= LabLearner(
        stage: widget.look.stage,
      ),
      cues: StepCues.alone(onNext: widget.onClose),
      onDone: () {},
    ),
  );

  @override
  Widget build(BuildContext context) {
    Widget shown = KeyedSubtree(key: _stage, child: _shown(context));
    if (widget.look.small) shown = _SmallPhone(child: shown);
    return Stack(
      fit: StackFit.expand,
      children: [
        shown,
        if (_hand case final hand?) _Finger(at: hand.finger),
        if (_lost case final lost?)
          Align(
            alignment: Alignment.topCenter,
            child: SafeArea(child: Text(lost, style: context.text.labelMedium)),
          ),
      ],
    );
  }
}

/// A round's end alone, its dots where the header has them.
class _LabEnd extends StatelessWidget {
  const _LabEnd({required this.help, required this.onDone});

  final bool help;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final marks = [for (final _ in endLines) StepMark.done];
    final places = ProgressDots.placesOf(marks);
    final corner = Offset(
      MediaQuery.sizeOf(context).width - Space.lg - places.last.right,
      MediaQuery.paddingOf(context).top + OrbSize.minTapTarget + Space.md,
    );
    return CoursePageFrame(
      onClose: onDone,
      child: RoundEnd(
        lines: endLines,
        missed: const {1, 3},
        help: help,
        dots: [
          for (final place in places)
            (
              place: place.shift(corner),
              full: ProgressDot.fullness(marks.last),
            ),
        ],
        shares: (before: 0.4, now: 0.7),
        says: GrammarCardView.nextTime[RuleStage.build],
        doneText: 'Fertig',
        onDone: onDone,
        againText: GrammarCardView.anotherRound,
        onAgain: onDone,
      ),
    );
  }
}

/// The screen of the smallest phone, in the middle of this one. (But something to
/// write is laid out for the real one's keyboard: that is looked at on a small
/// simulator.)
class _SmallPhone extends StatelessWidget {
  const _SmallPhone({required this.child});

  final Widget child;

  static const _size = Size(320, 568);
  static const _bar = EdgeInsets.only(top: 20);

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.surfaceContainerHighest,
    child: Center(
      child: SizedBox.fromSize(
        size: _size,
        child: ClipRect(
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(size: _size, padding: _bar, viewPadding: _bar),
            child: AmbientWash(child: child),
          ),
        ),
      ),
    ),
  );
}

/// Where the lab's hand touches.
class _Finger extends StatelessWidget {
  const _Finger({required this.at});

  final ValueNotifier<Offset?> at;

  static const _size = 34.0;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: ValueListenableBuilder(
        valueListenable: at,
        builder: (context, at, _) => at == null
            ? const SizedBox.shrink()
            : CustomPaint(
                painter: _FingerPainter(at, context.colors.onSurface),
              ),
      ),
    ),
  );
}

class _FingerPainter extends CustomPainter {
  const _FingerPainter(this.at, this.ink);

  final Offset at;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(
        at,
        _Finger._size / 2,
        Paint()..color = ink.withValues(alpha: 0.18),
      )
      ..drawCircle(
        at,
        _Finger._size / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = ink.withValues(alpha: 0.5),
      );
  }

  @override
  bool shouldRepaint(_FingerPainter old) => old.at != at || old.ink != ink;
}
