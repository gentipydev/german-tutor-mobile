import '../topics/topic_models.dart' show TopicLevel;
import 'grammar.dart';
import 'grammar_learner.dart';
import 'path.dart';
import 'rule_practice.dart';

/// Which rule a learner of A0 to A2 practises next (2026-12-21): by the path
/// ([GrammarPath]) and by what they have practised ([practised], [practice]).
/// Heute asks it at grammar's turn, and the Grammatik page marks its [next].
class NextRule {
  NextRule({
    required this.cards,
    required this.level,
    required this.practised,
    required this.practice,
    GrammarPath? path,
  }) : path = path ?? GrammarPath.current;

  NextRule.of(
    GrammarLearner? learner, {
    required GrammarSet cards,
    required TopicLevel level,
  }) : this(
         cards: cards,
         level: level,
         practised: (rule) => learner?.practised(rule) ?? false,
         practice: (rule) => learner?.practiceOf(rule) ?? RulePractice.none,
       );

  final GrammarSet cards;
  final GrammarPath path;

  /// The learner's own level.
  final TopicLevel level;

  /// Whether they have been through a round of a rule's card.
  final bool Function(String pattern) practised;
  final RulePractice Function(String pattern) practice;

  /// The rules of their level, in the path's order: what the page lists.
  late final List<GrammarCard> order = cards.listFor(level);

  /// The next rule to learn: the first of their level they haven't been
  /// through a round of; null: none is left.
  GrammarCard? get next =>
      order.where((card) => !practised(card.key)).firstOrNull;

  /// The rule that goes worst in practice ([RulePractice.trouble]): the most
  /// slips lately, of two alike the first on the path; null: none does. One of
  /// a level before theirs counts too: they still get it wrong.
  GrammarCard? get troubled {
    GrammarCard? worst;
    var slips = 0;
    for (final card in cards.reachOf(level)) {
      final lately = practice(card.key);
      if (lately.trouble && lately.slips > slips) {
        (worst, slips) = (card, lately.slips);
      }
    }
    return worst == null ? null : groundOf(worst);
  }

  /// Where to begin with [card]: a rule it needs that is [weak] itself, and so
  /// on down to the first, else the card. ("mich oder mir?" goes wrong because
  /// the Akkusativ does.)
  GrammarCard groundOf(
    GrammarCard card, {
    bool Function(String pattern)? weak,
  }) {
    final isWeak = weak ?? (rule) => practice(rule).trouble;
    for (final need in path[card.key]?.needs ?? const <String>[]) {
      final before = cards[need];
      if (before != null && isWeak(need)) {
        return groundOf(before, weak: isWeak);
      }
    }
    return card;
  }
}
