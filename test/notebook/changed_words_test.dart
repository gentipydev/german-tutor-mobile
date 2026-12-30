import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/changed_words.dart';

/// What was put right in a sentence: those words are bold.
void main() {
  List<String> changed(String said, String correct) => [
    for (final (:start, :end) in changedWords(said, correct))
      correct.substring(start, end),
  ];

  test('another word', () {
    expect(
      changed(
        'Ich habe nach Hamburg gefahren.',
        'Ich bin nach Hamburg gefahren.',
      ),
      ['bin'],
    );
    expect(changed('mit meine Freundin', 'mit meiner Freundin'), ['meiner']);
  });

  test('a word that was missing', () {
    expect(changed('Ich bin 31 Jahre', 'Ich bin 31 Jahre alt'), ['alt']);
    expect(changed('Ich gehe Kino', 'Ich gehe ins Kino'), ['ins']);
  });

  test('a word that stood elsewhere', () {
    expect(changed('Ich rufe an dich morgen', 'Ich rufe dich morgen an'), [
      'an',
    ]);
    expect(changed('weil es hat geregnet', 'weil es geregnet hat'), ['hat']);
  });

  test('only a word too many: nothing is bold', () {
    expect(changed('Ich gehe nach zu Hause', 'Ich gehe nach Hause'), isEmpty);
  });

  test('capitals and signs aren\'t changes', () {
    expect(changed('ich bin müde', 'Ich bin müde.'), isEmpty);
    expect(changed('Wie geht\'s dir', 'Wie geht\'s dir?'), isEmpty);
  });

  test('two sentences with nothing in common have nothing bold', () {
    expect(changed('Keine Ahnung', 'Das weiß ich nicht'), isEmpty);
    expect(changed('', 'Hallo'), isEmpty);
    expect(changed('Hallo', ''), isEmpty);
  });
}
