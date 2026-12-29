// What a screen reader meets on each kind of page, one after the other (2026-12-29):
// the task, the sentence with what it means, the answers, the way out; and once it is
// answered the whole sentence, how it went, why, the rule, the way on; and all of it in
// its own language, so that the right voice reads it. (Whether it sounds right only an
// ear can say: that needs a phone.)
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/lab_hand.dart';

import 'exercise_kinds.dart';
import 'rule_in_sight_test.dart' show handAnswers;

/// What is read, ‹with an English voice› where it isn't German; «?» stands before what
/// no language is told of.
String _read(AttributedString label) {
  final voices = List<String>.filled(label.string.length, '«?»');
  for (final part in label.attributes) {
    if (part is! LocaleStringAttribute) continue;
    final voice = part.locale.languageCode;
    voices.fillRange(part.range.start, part.range.end, voice);
  }
  final read = StringBuffer();
  var now = 'de';
  for (final (i, sign) in label.string.split('').indexed) {
    // (A space or a new line has no voice.)
    final voice = sign.trim().isEmpty ? now : voices[i];
    if (voice != now) {
      read
        ..write(now == 'en' ? '›' : '')
        ..write(switch (voice) {
          'en' => '‹',
          'de' => '',
          _ => voice,
        });
      now = voice;
    }
    read.write(sign);
  }
  read.write(now == 'en' ? '›' : '');
  return '$read';
}

/// [What can be pressed], (what can't be any more), _what is written on_.
String _said(SemanticsNode node) {
  final data = node.getSemanticsData();
  final words = _read(data.attributedLabel)
      .trim()
      .replaceAllMapped(RegExp('\n(›?)'), (at) => '${at[1]} / ');
  return data.flagsCollection.isTextField
      ? '_${words}_'
      : data.hasAction(SemanticsAction.tap)
      ? '[$words]'
      : data.flagsCollection.isButton
      ? '($words)'
      : words;
}

/// All of the page, as it is met; what can be pressed or could be is on one line.
String _met(WidgetTester tester) {
  final lines = <String>[];
  for (final node in tester.semantics.simulatedAccessibilityTraversal()) {
    final said = _said(node), button = said.startsWith(RegExp(r'[\[(]'));
    button && lines.isNotEmpty && lines.last.startsWith(RegExp(r'[\[(]'))
        ? lines.last += ' $said'
        : lines.add(said);
  }
  return lines.join('\n');
}

/// Of each kind: open; and answered wrongly, when the most is said.
const _pages = <String, (String, String)>{
  'gap': (
    '''
Welches Wort passt?
‹Which word fits?›
Ich fahre mit … Bus zur Arbeit.
‹“I take the bus to work.”›
[dem] [der] [den] [Weiß nicht]''',
    '''
Welches Wort passt?
‹Which word fits?›
(dem)
Ich fahre mit dem Bus zur Arbeit.
‹“I take the bus to work.”›
Noch nicht‹, Not yet›
Nominativ: der; Akkusativ: den; Dativ: dem
„den Bus“ ist Akkusativ. / ‹“den Bus” is accusative.›
mit + Dativ / ‹mit takes the dative›
[Weiter]''',
  ),
  'article': (
    '''
der, die oder das?
‹Which article?›
… Schwester
‹“the sister”›
[der] [die] [das] [Weiß nicht]''',
    '''
der, die oder das?
‹Which article?›
(die)
die Schwester
‹“the sister”›
Noch nicht‹, Not yet›
der; die; das
„Schwester“ ist ein die-Wort. / ‹“Schwester” is a die word.›
[Weiter]''',
  ),
  'build': (
    '''
Den Satz bauen
‹Build the sentence.›
Meine Schwester … … … ….
‹“My sister can already swim well.”›
[schon] [kann] [gut] [schwimmen] [Weiß nicht]''',
    '''
Den Satz bauen
‹Build the sentence.›
Meine Schwester kann schon gut schwimmen.
‹“My sister can already swim well.”›
Noch nicht‹, Not yet›
„schwimmen“ steht bei dir vor „kann“. / ‹You have “schwimmen” before “kann”.›
Der Infinitiv steht am Ende. / ‹The infinitive goes to the end.›
[Weiter]''',
  ),
  'hear_build': (
    '''
Hör zu und bau den Satz
‹Listen and build it.›
[Anhören]
… … … …?
‹“Can I pay by card?”›
[ich] [Kann] [mit Karte] [bezahlen] [Weiß nicht]''',
    '''
Hör zu und bau den Satz
‹Listen and build it.›
[Anhören]
Kann ich mit Karte bezahlen?
‹“Can I pay by card?”›
Noch nicht‹, Not yet›
[Weiter]''',
  ),
  'choice': (
    '''
Was ist richtig?
‹Which one is right?›
‹Today I’m going to the cinema.›
[Heute gehe ich ins Kino.] [Ich heute gehe ins Kino.] [Heute ich gehe ins Kino.] [Weiß nicht]''',
    '''
Was ist richtig?
‹Which one is right?›
Heute gehe ich ins Kino.
‹“Today I’m going to the cinema.”›
Noch nicht‹, Not yet›
Vor „gehe“ stehen bei dir zwei Teile: „Heute“ und „ich“. / ‹You have two parts before “gehe”: “Heute” and “ich”.›
Das Verb steht auf Position 2. / ‹The verb stands in second place.›
[Weiter]''',
  ),
  'sort': (
    '''
der, die oder das?
‹Which article?›
Lampe‹, lamp›
[der] [die] [das] [Weiß nicht]''',
    '''
der, die oder das?
‹Which article?›
Noch nicht ganz‹, Not quite›
der: Tisch
die. Noch nicht: Lampe
das: Krankenhaus, Bett
[Weiter]''',
  ),
  'deck': (
    '''
Welches Wort hilft im Perfekt?
‹Which word helps to make the perfect?›
wandern‹, to hike›
[haben] [sein] [Weiß nicht]''',
    '''
Welches Wort hilft im Perfekt?
‹Which word helps to make the perfect?›
Noch nicht ganz‹, Not quite›
Von hier nach dort: mit sein / ‹From here to there: with sein›
haben: hat getanzt, hat gemalt, hat gelacht
sein: ist gereist, ist geklettert. Noch nicht: ist gewandert
[Weiter]''',
  ),
  'endings': (
    '''
Welche Endung passt?
‹Which ending fits?›
lernen‹, to learn›
ich: lern …
du: lern …
er, sie, es: lern …
wir: lern …
ihr: lern …
sie, Sie: lern …
[e] [st] [t] [en] [Weiß nicht]''',
    '''
Welche Endung passt?
‹Which ending fits?›
lernen‹, to learn›
ich: lerne, noch nicht
du: lernst
er, sie, es: lernt
wir: lernen
ihr: lernt
sie, Sie: lernen
Noch nicht ganz‹, Not quite›
[Weiter]''',
  ),
  'change': (
    '''
Beginne mit „Heute“: Was kommt dann?
‹Start with Heute: what comes next?›
Ich trinke heute Tee.
[Ich] [trinke] [Tee] [Weiß nicht]''',
    '''
Beginne mit „Heute“: Was kommt dann?
‹Start with Heute: what comes next?›
Heute trinke ich Tee.
‹“Today I’m having tea.”›
Noch nicht‹, Not yet›
Das Verb steht auf Position 2. / ‹The verb stands in second place.›
[Weiter]''',
  ),
  'write': (
    '''
Das fehlende Wort schreiben
‹Write the missing word.›
Ich habe … Bruder. (ein)
‹“I have a brother.”›
_Das fehlende Wort_
[ä] [ö] [ü] [ß] [Weiß nicht]''',
    '''
Das fehlende Wort schreiben
‹Write the missing word.›
Ich habe einen Bruder.
‹“I have a brother.”›
Noch nicht‹, Not yet›
Nominativ: ein; Akkusativ: einen; Dativ: einem
„ein Bruder“ ist Nominativ. / ‹“ein Bruder” is nominative.›
Akkusativ: ein Bruder, einen Bruder / ‹Accusative: ein becomes einen.›
[Weiter]''',
  ),
  'say': (
    '''
Den ganzen Satz laut sagen
‹Say the whole sentence aloud, then check.›
Ich habe … Bruder. (ein)
‹“I have a brother.”›
[Zeigen]''',
    '''
Den ganzen Satz laut sagen
‹Say the whole sentence aloud, then check.›
Ich habe einen Bruder.
‹“I have a brother.”›
Akkusativ: ein Bruder, einen Bruder / ‹Accusative: ein becomes einen.›
(Noch nicht‹, Not yet›) (Fast‹, Nearly›) (Richtig‹, Right›)''',
  ),
  'why': (
    '''
Welches Wort braucht hier den Dativ?
‹Which word asks for the dative here? Draw a line to it, or tap it.›
Ich helfe meinem Bruder.
[Ich] [helfe]
meinem
[Bruder]
‹“I’m helping my brother.”›
[Weiß nicht]''',
    '''
Welches Wort braucht hier den Dativ?
‹Which word asks for the dative here? Draw a line to it, or tap it.›
Ich helfe meinem Bruder.
‹“I’m helping my brother.”›
Noch nicht‹, Not yet›
helfen + Dativ / ‹helfen takes the dative›
[Weiter]''',
  ),
  'rail': (
    '''
Wohin kommt „ist“?
‹Where does “ist” go?›
Er schläft, weil er krank.
‹“He’s sleeping because he’s ill.”›
[ist] [Weiß nicht]''',
    '''
Wohin kommt „ist“?
‹Where does “ist” go?›
Er schläft, weil er krank ist.
‹“He’s sleeping because he’s ill.”›
Noch nicht‹, Not yet›
„ist“ steht bei dir direkt nach „schläft“. / ‹You have “ist” right after “schläft”.›
Nach weil steht das Verb am Ende. / ‹After weil the verb goes to the end.›
[Weiter]''',
  ),
  'parts': (
    '''
Bau den Plural von „Buch“.
‹Build the plural of “Buch”.›
Ich lese zwei ….
‹“I’m reading two books.”›
Buch
[er] [ü] [e] [s] [Weiß nicht]''',
    '''
Bau den Plural von „Buch“.
‹Build the plural of “Buch”.›
Ich lese zwei Bücher.
‹“I’m reading two books.”›
Noch nicht‹, Not yet›
das Buch, die Bücher: Umlaut und -er / ‹das Buch, die Bücher: umlaut and -er›
[Weiter]''',
  ),
  'parts_two': (
    '''
Bau das Wort.
‹Build the word.›
Wir haben schon Brot ….
‹“We’ve already bought bread.”›
einkauf
[ge] [en] [t] [Weiß nicht]''',
    '''
Bau das Wort.
‹Build the word.›
Wir haben schon Brot eingekauft.
‹“We’ve already bought bread.”›
Noch nicht‹, Not yet›
Das ge- steht hier nicht am Anfang. / ‹The ge- isn’t at the beginning here.›
einkaufen: ge- steht in der Mitte. / ‹einkaufen: ge- goes in the middle.›
[Weiter]''',
  ),
  'place': (
    '''
Welches Bild passt?
‹Which picture fits?›
Die Maus läuft unter dem Tisch.
[Wo? Die ganze Zeit dort.] [Wohin? Von außen hinein.] [Weiß nicht]''',
    '''
Welches Bild passt?
‹Which picture fits?›
Die Maus läuft unter dem Tisch.
‹“The mouse is running around under the table.”›
Noch nicht‹, Not yet›
Wo? Dativ: dem Tisch / ‹Where? Dative: dem Tisch›
(Wo? Die ganze Zeit dort.) (Wohin? Von außen hinein.) [Weiter]''',
  ),
  'place_word': (
    '''
Welches Wort passt?
‹Which word fits?›
Wohin? Von außen hinein.
Die Katze läuft … Garten.
‹“The cat runs into the garden.”›
[in den] [im] [Weiß nicht]''',
    '''
Welches Wort passt?
‹Which word fits?›
(in den) (Durchgestrichen: im)
Wohin? Von außen hinein.
Die Katze läuft in den Garten.
‹“The cat runs into the garden.”›
Noch nicht‹, Not yet›
Wohin? Akkusativ: den Garten / ‹Where to? Accusative: den Garten›
[Weiter]''',
  ),
};

void main() {
  test('every kind is here', () {
    expect(_pages.keys, [for (final kind in kinds) kind.name]);
  });

  for (final kind in kinds) {
    group(kind.name, () {
      final (open, answered) = _pages[kind.name]!;
      for (final (how, page) in [(null, open), (LabAnswer.wrong, answered)]) {
        testWidgets(how == null ? 'open' : 'answered', (tester) async {
          final handle = tester.ensureSemantics();
          await openKind(tester, kind);
          if (how != null) await handAnswers(tester, kind, how);
          expect(_met(tester), '[Schließen]\nDie Regel\n$page');
          handle.dispose();
        });
      }
    });
  }
}
