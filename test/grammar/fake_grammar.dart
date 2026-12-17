import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/grammar_learner.dart';

/// The set `grammar` as the backend serves it (written by the backend's
/// scripts/grammar_app_data.py).
Map<String, dynamic> grammarJson() =>
    jsonDecode(File('test/grammar/grammar.json').readAsStringSync())
        as Map<String, dynamic>;

GrammarSet fixtureGrammar() {
  final json = grammarJson();
  return GrammarSet.fromItems('${json['version']}', [
    for (final c in json['cards'] as List) c as Map<String, dynamic>,
  ]);
}

/// A learner with these examples and marks, for tests.
class FakeGrammarLearner implements GrammarLearner {
  FakeGrammarLearner({this.own = const {}, Set<String> done = const {}})
    : done = {...done};

  final Map<String, OwnExample> own;
  final Set<String> done;

  /// Every time a card was practised, in order.
  final practisedCards = <String>[];

  @override
  OwnExample? ownExample(String pattern) => own[pattern];

  @override
  bool practised(String pattern) => done.contains(pattern);

  @override
  void practisedNow(String pattern) {
    practisedCards.add(pattern);
    done.add(pattern);
  }
}
