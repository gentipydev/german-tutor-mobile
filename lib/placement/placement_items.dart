/// The placement check's cards (2026-12-10): 32 items in five difficulty
/// bands and four kinds. Nico's own questions are recorded
/// (`PlacementScript.promptFor`); gap and build cards share his short prompts.
///
/// Every item has exactly one correct option: authored first here, shuffled
/// on screen with a seed per item. Picture cards carry English labels for
/// screen readers ("cat"), so the card never reads out the German word he
/// asks for; word and sentence cards are German.
library;

/// What the learner does with an item.
enum PlacementKind {
  /// Four emoji cards; he asks for one ("Wo ist der Hund?").
  picture,

  /// He asks them something; three replies rise from below, one fits.
  talk,

  /// A sentence with a gap and four words; the tapped one flies in.
  gap,

  /// A sentence with slots and word tiles, tapped in order.
  build,
}

/// How hard an item is, on the estimate's scale (`b`): a learner at a band's
/// level gets its items right about half the time above the guess rate.
enum PlacementBand {
  /// Before A1: words a newcomer may know already (cognates, numbers).
  start(0.6),
  a1(1.5),
  a2(2.5),
  b1(3.5),
  b2(4.5);

  const PlacementBand(this.b);

  final double b;
}

/// One card: what it shows, and, for a picture, what a screen reader says.
class PlacementOption {
  const PlacementOption(this.text, {this.label});

  /// The emoji, numeral, word or sentence on the card.
  final String text;

  /// English words for a picture card's screen reader ("cat"); null for a
  /// German card, read as German.
  final String? label;

  bool get isPicture => label != null;
}

class PlacementItem {
  const PlacementItem({
    required this.id,
    required this.band,
    required this.kind,
    required this.options,
    this.sentence,
    this.family,
  }) : assert(
         (kind == PlacementKind.gap || kind == PlacementKind.build) ==
             (sentence != null),
       );

  /// ASCII, unique; also the recorded prompt's name for picture and talk
  /// items (`assets/audio/placement/<id>.m4a`, from its WAV master in
  /// `audio_masters/placement/`).
  final String id;
  final PlacementBand band;
  final PlacementKind kind;

  /// Correct first. For a build item: its tiles in the right order.
  final List<PlacementOption> options;

  /// A gap or build item's sentence, a slot written [slot].
  final String? sentence;

  /// Items that teach each other once one is answered (its correct card is
  /// shown after a wrong answer): at most one per family in a check.
  final String? family;

  static const slot = '___';

  PlacementOption get correct => options.first;

  /// The chance of a right answer by guessing: three replies, else four
  /// cards; a build item's tiles are partly known, so about a quarter too.
  double get guess => kind == PlacementKind.talk ? 1 / 3 : 0.25;

  bool get hasOwnPrompt =>
      kind == PlacementKind.picture || kind == PlacementKind.talk;

  @override
  String toString() => 'PlacementItem($id)';
}

/// The cards, by band. The tests hold them to one correct option each, the
/// options per kind, the families and the bands' counts.
abstract final class PlacementItems {
  static const all = <PlacementItem>[
    // ---- Before A1 -------------------------------------------------------
    PlacementItem(
      id: 'p_kaffee',
      band: PlacementBand.start,
      kind: PlacementKind.picture,
      options: [
        PlacementOption('☕', label: 'coffee'),
        PlacementOption('🍺', label: 'beer'),
        PlacementOption('🥛', label: 'milk'),
        PlacementOption('🍞', label: 'bread'),
      ],
    ),
    PlacementItem(
      id: 'p_drei',
      band: PlacementBand.start,
      kind: PlacementKind.picture,
      options: [
        PlacementOption('3', label: '3'),
        PlacementOption('2', label: '2'),
        PlacementOption('8', label: '8'),
        PlacementOption('10', label: '10'),
      ],
    ),
    PlacementItem(
      id: 'p_hund',
      band: PlacementBand.start,
      kind: PlacementKind.picture,
      options: [
        PlacementOption('🐶', label: 'dog'),
        PlacementOption('🐱', label: 'cat'),
        PlacementOption('🐴', label: 'horse'),
        PlacementOption('🐮', label: 'cow'),
      ],
    ),
    PlacementItem(
      id: 'p_banane',
      band: PlacementBand.start,
      kind: PlacementKind.picture,
      options: [
        PlacementOption('🍌', label: 'banana'),
        PlacementOption('🍎', label: 'apple'),
        PlacementOption('🍇', label: 'grapes'),
        PlacementOption('🍒', label: 'cherries'),
      ],
    ),
    PlacementItem(
      id: 't_hallo',
      band: PlacementBand.start,
      kind: PlacementKind.talk,
      options: [
        PlacementOption('Gut, danke!'),
        PlacementOption('Tschüss!'),
        PlacementOption('Ich heiße Sam.'),
      ],
    ),
    // ---- A1 ----------------------------------------------------------------
    PlacementItem(
      id: 'p_schluessel',
      band: PlacementBand.a1,
      kind: PlacementKind.picture,
      options: [
        PlacementOption('🔑', label: 'key'),
        PlacementOption('🔒', label: 'lock'),
        PlacementOption('📱', label: 'mobile phone'),
        PlacementOption('👛', label: 'purse'),
      ],
    ),
    PlacementItem(
      id: 'p_zug',
      band: PlacementBand.a1,
      kind: PlacementKind.picture,
      options: [
        PlacementOption('🚆', label: 'train'),
        PlacementOption('🚗', label: 'car'),
        PlacementOption('🚲', label: 'bicycle'),
        PlacementOption('✈️', label: 'aeroplane'),
      ],
    ),
    PlacementItem(
      id: 't_woher',
      band: PlacementBand.a1,
      kind: PlacementKind.talk,
      options: [
        PlacementOption('Aus Spanien.'),
        PlacementOption('Nach Spanien.'),
        PlacementOption('Ich bin dreißig.'),
      ],
    ),
    PlacementItem(
      id: 't_trinken',
      band: PlacementBand.a1,
      kind: PlacementKind.talk,
      options: [
        PlacementOption('Einen Tee, bitte.'),
        PlacementOption('Ein Brötchen, bitte.'),
        PlacementOption('Um acht Uhr.'),
      ],
    ),
    PlacementItem(
      id: 'g_komme',
      band: PlacementBand.a1,
      kind: PlacementKind.gap,
      sentence: 'Ich ___ aus Berlin.',
      options: [
        PlacementOption('komme'),
        PlacementOption('kommst'),
        PlacementOption('kommt'),
        PlacementOption('kommen'),
      ],
    ),
    PlacementItem(
      id: 'g_wie',
      band: PlacementBand.a1,
      kind: PlacementKind.gap,
      sentence: '___ heißt du?',
      options: [
        PlacementOption('Wie'),
        PlacementOption('Wo'),
        PlacementOption('Wer'),
        PlacementOption('Was'),
      ],
    ),
    PlacementItem(
      id: 'b_morgen',
      band: PlacementBand.a1,
      kind: PlacementKind.build,
      sentence: 'Morgen ___ ___ ___.',
      options: [
        PlacementOption('fahre'),
        PlacementOption('ich'),
        PlacementOption('nach Hamburg'),
      ],
    ),
    // ---- A2 ----------------------------------------------------------------
    PlacementItem(
      id: 't_wochenende',
      band: PlacementBand.a2,
      kind: PlacementKind.talk,
      family: 'wochenende',
      options: [
        PlacementOption('Ich war im Kino.'),
        PlacementOption('Ich gehe morgen ins Kino.'),
        PlacementOption('Ich mache am Wochenende Sport.'),
      ],
    ),
    PlacementItem(
      id: 't_helfen',
      band: PlacementBand.a2,
      kind: PlacementKind.talk,
      options: [
        PlacementOption('Klar, was ist los?'),
        PlacementOption('Ja, ich habe dir geholfen.'),
        PlacementOption('Ja, du kannst mir helfen.'),
      ],
    ),
    PlacementItem(
      id: 'g_bin',
      band: PlacementBand.a2,
      kind: PlacementKind.gap,
      sentence: 'Gestern ___ ich nach Berlin gefahren.',
      options: [
        PlacementOption('bin'),
        PlacementOption('habe'),
        PlacementOption('ist'),
        PlacementOption('hat'),
      ],
    ),
    PlacementItem(
      id: 'g_seit',
      band: PlacementBand.a2,
      kind: PlacementKind.gap,
      sentence: 'Ich wohne ___ drei Jahren in Köln.',
      options: [
        PlacementOption('seit'),
        PlacementOption('vor'),
        PlacementOption('für'),
        PlacementOption('ab'),
      ],
    ),
    PlacementItem(
      id: 'g_meiner',
      band: PlacementBand.a2,
      kind: PlacementKind.gap,
      sentence: 'Ich schenke ___ Mutter Blumen.',
      options: [
        PlacementOption('meiner'),
        PlacementOption('meine'),
        PlacementOption('meinen'),
        PlacementOption('mein'),
      ],
    ),
    PlacementItem(
      id: 'g_mit_dem',
      band: PlacementBand.a2,
      kind: PlacementKind.gap,
      sentence: 'Ich fahre ___ Bus zur Arbeit.',
      options: [
        PlacementOption('mit dem'),
        PlacementOption('mit den'),
        PlacementOption('mit der'),
        PlacementOption('mit das'),
      ],
    ),
    PlacementItem(
      id: 'b_fussball',
      band: PlacementBand.a2,
      kind: PlacementKind.build,
      family: 'wochenende',
      sentence: 'Am Wochenende ___ ___ ___ ___.',
      options: [
        PlacementOption('habe'),
        PlacementOption('ich'),
        PlacementOption('Fußball'),
        PlacementOption('gespielt'),
      ],
    ),
    // ---- B1 ----------------------------------------------------------------
    PlacementItem(
      id: 't_warum',
      band: PlacementBand.b1,
      kind: PlacementKind.talk,
      options: [
        PlacementOption('Weil ich in Wien arbeiten möchte.'),
        PlacementOption('Denn ich in Wien arbeiten möchte.'),
        PlacementOption('Deshalb ich arbeite in Wien.'),
      ],
    ),
    PlacementItem(
      id: 't_lust',
      band: PlacementBand.b1,
      kind: PlacementKind.talk,
      options: [
        PlacementOption('Gern! Wann treffen wir uns?'),
        PlacementOption('Ja, ich bin gestern gewandert.'),
        PlacementOption('Am Samstag hatte ich Lust.'),
      ],
    ),
    PlacementItem(
      id: 'g_der',
      band: PlacementBand.b1,
      kind: PlacementKind.gap,
      sentence: 'Das ist der Mann, ___ mir geholfen hat.',
      options: [
        PlacementOption('der'),
        PlacementOption('den'),
        PlacementOption('dem'),
        PlacementOption('die'),
      ],
    ),
    PlacementItem(
      id: 'g_haette',
      band: PlacementBand.b1,
      kind: PlacementKind.gap,
      family: 'haette',
      sentence: 'Wenn ich mehr Zeit ___, würde ich mehr reisen.',
      options: [
        PlacementOption('hätte'),
        PlacementOption('habe'),
        PlacementOption('hatte'),
        PlacementOption('hätten'),
      ],
    ),
    PlacementItem(
      id: 'g_obwohl',
      band: PlacementBand.b1,
      kind: PlacementKind.gap,
      family: 'obwohl',
      sentence: '___ es regnet, gehen wir spazieren.',
      options: [
        PlacementOption('Obwohl'),
        PlacementOption('Trotz'),
        PlacementOption('Deshalb'),
        PlacementOption('Denn'),
      ],
    ),
    PlacementItem(
      id: 'g_fuer',
      band: PlacementBand.b1,
      kind: PlacementKind.gap,
      sentence: 'Ich interessiere mich ___ Kunst.',
      options: [
        PlacementOption('für'),
        PlacementOption('an'),
        PlacementOption('auf'),
        PlacementOption('über'),
      ],
    ),
    PlacementItem(
      id: 'b_wann',
      band: PlacementBand.b1,
      kind: PlacementKind.build,
      sentence: 'Weißt du, ___ ___ ___?',
      options: [
        PlacementOption('wann'),
        PlacementOption('der Film'),
        PlacementOption('beginnt'),
      ],
    ),
    // ---- B2 ----------------------------------------------------------------
    PlacementItem(
      id: 't_ausgefallen',
      band: PlacementBand.b2,
      kind: PlacementKind.talk,
      family: 'haette',
      options: [
        PlacementOption('Ich hätte ein Taxi genommen.'),
        PlacementOption('Ich nehme dann ein Taxi.'),
        PlacementOption('Ich würde ein Taxi genommen.'),
      ],
    ),
    PlacementItem(
      id: 'g_kaum',
      band: PlacementBand.b2,
      kind: PlacementKind.gap,
      sentence: 'Kaum ___ er zu Hause angekommen, klingelte das Telefon.',
      options: [
        PlacementOption('war'),
        PlacementOption('ist'),
        PlacementOption('hatte'),
        PlacementOption('wurde'),
      ],
    ),
    PlacementItem(
      id: 'g_deren',
      band: PlacementBand.b2,
      kind: PlacementKind.gap,
      sentence: 'Die Kollegin, ___ Auto kaputt ist, kommt heute mit dem Bus.',
      options: [
        PlacementOption('deren'),
        PlacementOption('dessen'),
        PlacementOption('die'),
        PlacementOption('der'),
      ],
    ),
    PlacementItem(
      id: 'g_als_ob',
      band: PlacementBand.b2,
      kind: PlacementKind.gap,
      sentence: 'Er tut so, ___ er alles wüsste.',
      options: [
        PlacementOption('als ob'),
        PlacementOption('dass'),
        PlacementOption('damit'),
        PlacementOption('obwohl'),
      ],
    ),
    PlacementItem(
      id: 'g_obwohl2',
      band: PlacementBand.b2,
      kind: PlacementKind.gap,
      family: 'obwohl',
      sentence: 'Er hat die Prüfung bestanden, ___ er kaum gelernt hatte.',
      options: [
        PlacementOption('obwohl'),
        PlacementOption('trotz'),
        PlacementOption('wegen'),
        PlacementOption('dennoch'),
      ],
    ),
    PlacementItem(
      id: 'b_gefragt',
      band: PlacementBand.b2,
      kind: PlacementKind.build,
      family: 'haette',
      sentence: 'Ich hätte dir geholfen, wenn ___ ___ ___ ___.',
      options: [
        PlacementOption('du'),
        PlacementOption('mich'),
        PlacementOption('gefragt'),
        PlacementOption('hättest'),
      ],
    ),
  ];

  static PlacementItem byId(String id) => all.firstWhere((i) => i.id == id);
}
