import 'package:flutter/widgets.dart';

/// Counts the time the learner practises (the daily goal, the course's
/// phase 4): from one touch to the next, and at most [idle] after the last
/// one, so a phone left lying counts for no more than that.
class PracticeClock {
  PracticeClock(this._now, {this.idle = const Duration(seconds: 45)});

  final DateTime Function() _now;

  /// How long a page counts without a touch: long enough to hear a
  /// dialogue to its end or read a rule, no longer.
  final Duration idle;

  DateTime? _since;
  Duration _counted = Duration.zero;

  /// The page is in front (opened, or the app is back).
  void start() => _since ??= _now();

  /// The learner touched it: the time since the last touch counts.
  void touch() {
    _add();
    _since = _now();
  }

  /// The page isn't in front any more.
  void stop() {
    _add();
    _since = null;
  }

  void _add() {
    final since = _since;
    if (since == null) return;
    final gap = _now().difference(since);
    if (gap > Duration.zero) _counted += gap < idle ? gap : idle;
  }

  /// The whole seconds counted since the last [take].
  int take() {
    final seconds = _counted.inSeconds;
    _counted -= Duration(seconds: seconds);
    return seconds;
  }
}

/// Practice in front of the learner: [child]'s time counts ([PracticeClock])
/// while it is shown, the app is in the foreground and the learner touches
/// it now and then. What was counted is told ([onSeconds]) when the page
/// goes or the app leaves the foreground.
class CountsPractice extends StatefulWidget {
  const CountsPractice({
    super.key,
    required this.onSeconds,
    required this.child,
    this.clock,
  });

  /// Seconds of practice, each time some were counted; null: not counted.
  final ValueChanged<int>? onSeconds;
  final Widget child;

  /// Tests give their own time.
  final DateTime Function()? clock;

  @override
  State<CountsPractice> createState() => _CountsPracticeState();
}

class _CountsPracticeState extends State<CountsPractice>
    with WidgetsBindingObserver {
  late final _clock = PracticeClock(widget.clock ?? DateTime.now);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clock.start();
    } else {
      _clock.stop();
      _tell();
    }
  }

  void _tell() {
    final tell = widget.onSeconds;
    if (tell == null) return;
    final seconds = _clock.take();
    if (seconds > 0) tell(seconds);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.stop();
    final tell = widget.onSeconds;
    final seconds = _clock.take();
    // (After the page is gone: telling it may rebuild others.)
    if (tell != null && seconds > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tell(seconds));
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _clock.touch(),
    child: widget.child,
  );
}
