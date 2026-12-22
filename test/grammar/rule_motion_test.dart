// The small drawing each rule has in the list (2026-12-21): read from its
// scene, and right for all 42.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_motion.dart';

import 'fake_grammar.dart';

void main() {
  test('each rule\'s own motion', () {
    final by = <RuleMotion, List<String>>{};
    for (final card in fixtureStages().cards) {
      (by[RuleMotion.of(card.scene!)] ??= []).add(card.key);
    }
    expect(by, {
      RuleMotion.ending: [
        'conjugation.sein_haben',
        'conjugation.ending',
        'conjugation.stem_change',
        'plural.noun',
        'conjugation.imperative',
        'adjective.ending',
        'article.dieser',
        'comparison.form',
      ],
      RuleMotion.swap: [
        'question.word',
        'article.missing_or_extra',
        'article.possessive',
        'preposition.choice',
        'word_choice.false_friend',
        'word_choice.other',
        'phrase.polite_request',
        'time.clock_date',
      ],
      RuleMotion.trade: [
        'word_order.verb_second',
        'word_order.question',
        'connector.main',
        'word_order.verb_final',
        'connector.adverb',
      ],
      RuleMotion.article: ['gender.noun'],
      RuleMotion.docking: ['negation.nicht_kein', 'tense.participle'],
      RuleMotion.link: [
        'pronoun.subject',
        'case.accusative',
        'case.dative_preposition',
        'tense.war_hatte',
        'negation.nicht_position',
        'phrase.es_gibt',
        'tense.choice',
        'case.pronoun',
        'case.dative_verb',
        'case.accusative_preposition',
        'case.two_way_preposition',
        'preposition.verb',
        'reflexive.pronoun',
      ],
      RuleMotion.bracket: [
        'conjugation.modal',
        'word_order.second_verb_end',
        'separable.prefix',
        'tense.perfekt_auxiliary',
        'tense.modal_past',
      ],
    });
  });
}
