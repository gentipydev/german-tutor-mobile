import 'package:flutter/widgets.dart';

import '../chat/chat_section.dart';
import '../data/learner_repository.dart';
import '../places/place.dart';
import '../widgets/hub/hub_drawings.dart';
import 'letters_page.dart';
import 'letters_words.dart';

/// The exam letter: a page to write one letter as in the DTZ, and its result.
/// Its card stands in the menu of a learner who prepares for an exam, as long
/// as the exam has no page of its own ("exam"): then it is opened from there.
class LettersPlace extends Place {
  const LettersPlace();

  @override
  String get id => 'letters';

  /// Whether they said that they prepare for an exam: which one, or as a goal.
  static bool forExam(PlaceHost host) =>
      switch (host.docs?.peek(LearnerRepository.meKey)?.json) {
        {'exam': String _} => true,
        {'goals': final List<dynamic> goals} => goals.contains('exam'),
        _ => false,
      };

  @override
  PlaceCard? menu(PlaceHost host) =>
      host.level == null || host.on('exam') || !forExam(host)
      ? null
      : PlaceCard(
          title: LetterWords.title.de,
          titleEn: LetterWords.title.en,
          line: LetterWords.line.de,
          lineEn: LetterWords.line.en,
          drawing: HubDrawing.letter,
        );

  /// The yes to OpenAI can be taken back: it is one for all that is written,
  /// so its row is the chat's, and here only where there is no chat.
  @override
  Widget? settings(PlaceHost host, SettingsRows rows) =>
      host.on('chat') ? null : ChatSection(host: host, rows: rows);

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      LettersPage(host: host, close: close, item: item);
}
