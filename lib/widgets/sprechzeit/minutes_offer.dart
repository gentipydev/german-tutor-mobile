import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show AttributedString;

import '../../course/allowance.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../spoken_language.dart';

/// How far the learner's minutes have gone, as the headline says it.
enum MinutesState {
  /// None used: "jede Woche neu".
  fresh,

  /// Some used: "diese Woche · ab Montag wieder 10".
  partly,

  /// All used: their whole number in faint ink, "am Montag wieder da".
  usedUp,
}

/// The learner's minutes as the tutor page's offer (2026-12-18, "deine 10
/// Minuten"): a big number, "deine Minuten mit Emma" under it, and that they
/// come back every week. It stands in the free space under the tutor's
/// figure while no call runs, over the orb: the two are one offer, in one
/// green, and the orb is its one button.
///
/// The number rolls like an odometer when it changes (down after a call,
/// up as a new week's minutes come in); with reduce motion it's simply there.
/// Used up, it keeps their whole number, faint: they're back on Monday. (The
/// reminder is the page's, under the orb, where its small choices are.)
///
/// Where there isn't room for it whole (a small screen, large text), it is
/// one row: the number beside the words.
class MinutesOffer extends StatefulWidget {
  const MinutesOffer({
    super.key,
    required this.minutes,
    required this.total,
    required this.period,
    required this.tutor,
    required this.state,
    this.help = false,
    this.rollTime,
  });

  /// The number shown: what is left ([total] when used up).
  final int minutes;

  /// All the minutes the learner has (10), and how often they come back.
  final int total;
  final MinutesPeriod period;

  /// The tutor's name.
  final String tutor;
  final MinutesState state;

  /// English under the German (A0–A1).
  final bool help;

  /// How long a roll of the number takes; null: [roll]. (Shorter while the
  /// number counts up.)
  final Duration? rollTime;

  /// The number's size, and the room the whole headline's lines take.
  static const numeralSize = 56.0;
  static const compactNumeral = 34.0;

  /// How long a roll of the number takes.
  static const roll = Duration(milliseconds: 260);

  /// The German that says it (also the screen readers' label).
  String get title =>
      MinutesWords.title(state == MinutesState.usedUp ? total : minutes, tutor);
  String get titleEn => MinutesWords.titleEn(
    state == MinutesState.usedUp ? total : minutes,
    tutor,
  );
  String get sub => switch (state) {
    MinutesState.fresh => MinutesWords.fresh(period),
    MinutesState.partly => MinutesWords.partly(period, total),
    MinutesState.usedUp => MinutesWords.back(period),
  };
  String get subEn => switch (state) {
    MinutesState.fresh => MinutesWords.freshEn(period),
    MinutesState.partly => MinutesWords.partlyEn(period, total),
    MinutesState.usedUp => MinutesWords.backEn(period),
  };

  /// What a screen reader says for it, one label.
  String get label => '$minutes $title, $sub';

  @override
  State<MinutesOffer> createState() => _MinutesOfferState();
}

class _MinutesOfferState extends State<MinutesOffer> {
  /// The way the last change went: up rolls the new number in from below.
  bool _up = false;

  @override
  void didUpdateWidget(MinutesOffer old) {
    super.didUpdateWidget(old);
    if (old.minutes != widget.minutes) _up = widget.minutes > old.minutes;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final whole = _wholeHeight(context) <= constraints.maxHeight;
        final content = whole ? _whole(context) : _compact(context);
        return Semantics(
          container: true,
          child: whole
              ? content
              : FittedBox(fit: BoxFit.scaleDown, child: content),
        );
      },
    );
  }

  double _line(BuildContext context, TextStyle? style) =>
      (MediaQuery.textScalerOf(context).scale(style!.fontSize!) * style.height!)
          .ceilToDouble();

  double _wholeHeight(BuildContext context) {
    final text = context.text;
    return MinutesOffer.numeralSize +
        Space.xs +
        _line(context, text.titleMedium) +
        _line(context, text.bodySmall) +
        (widget.help ? _line(context, text.bodySmall) : 0);
  }

  Color _numeralColor(BuildContext context) =>
      widget.state == MinutesState.usedUp
      ? context.colors.onSurfaceVariant.withValues(alpha: 0.38)
      // The orb's green: the number and the orb are one offer.
      : context.tutorColors.success;

  Widget _numeral(BuildContext context, double size) {
    final style = context.text.displaySmall!.copyWith(
      fontSize: size,
      height: 1,
      color: _numeralColor(context),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final value = widget.minutes;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: context.motion(widget.rollTime ?? MinutesOffer.roll),
        switchInCurve: AppMotion.curve,
        switchOutCurve: AppMotion.curve,
        transitionBuilder: (child, animation) {
          final incoming = child.key == ValueKey(value);
          // Up: the new number comes from below and the old goes up; down
          // the other way, as an odometer's wheel turns.
          final from = (_up ? 0.6 : -0.6) * (incoming ? 1 : -1);
          return SlideTransition(
            position: animation.drive(
              Tween(begin: Offset(0, from), end: Offset.zero),
            ),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: AnimatedDefaultTextStyle(
          key: ValueKey(value),
          duration: context.motion(AppMotion.standard),
          style: style,
          child: Text('$value', textScaler: TextScaler.noScaling),
        ),
      ),
    );
  }

  Widget _title(BuildContext context, TextStyle? style) => Text(
    widget.title,
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: style?.copyWith(color: context.colors.onSurface),
  );

  Widget _sub(BuildContext context) => Text(
    widget.sub,
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    ),
  );

  AttributedString get _label {
    final de = german(widget.label);
    if (!widget.help) return de;
    return de +
        english('. ${widget.minutes} ${widget.titleEn}, ${widget.subEn}');
  }

  Widget _whole(BuildContext context) {
    final text = context.text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          attributedLabel: _label,
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _numeral(context, MinutesOffer.numeralSize),
              const SizedBox(height: Space.xs),
              _title(context, text.titleMedium),
              _sub(context),
              if (widget.help)
                Text(
                  '${widget.titleEn} · ${widget.subEn}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant.withValues(
                      alpha: 0.8,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _compact(BuildContext context) {
    final text = context.text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          attributedLabel: _label,
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _numeral(context, MinutesOffer.compactNumeral),
              const SizedBox(width: Space.sm + 2),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_title(context, text.titleMedium), _sub(context)],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
