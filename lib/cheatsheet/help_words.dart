import 'cheat_sheet_items.dart';

/// What "Hilfe" in a call says on the screen, in German with its English. The
/// app never says "du" or "Sie" to anyone itself.
abstract final class HelpWords {
  /// The chip under the orb, and the sheet's heading.
  static const help = Said('Hilfe', 'Help');

  /// The live help's button, step by step.
  static const ask = Said('Was kann ich sagen?', 'What can I say?');
  static const coming = Said('Einen Moment …', 'One moment …');
  static const more = Said('Ganze Sätze zeigen', 'Show whole sentences');

  static const keywords = Said('Wörter für jetzt', 'Words for now');
  static const answers = Said('Mögliche Antworten', 'Possible answers');

  /// Under the answers: a tap has the tutor say one.
  static Said sayOne(String tutor) => Said(
    'Antippen: $tutor sagt den Satz langsam vor.',
    'Tap one: $tutor says it slowly.',
  );

  /// For the rest of the call; and what he has just said, explained.
  static const slower = Said('Langsamer', 'Slower');
  static const explain = Said('In meiner Sprache', 'In my language');
}
