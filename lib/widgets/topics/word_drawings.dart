import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import 'svg_path.dart';
import 'topic_drawing.dart';
import 'word_drawings_data.dart';

/// Each topic word's fine line drawing (round 2, 2026-12-16), in the style
/// of the topics' own ([TopicDrawings]): hand-made strokes in a fixed [box]
/// of 64 × 64, in the order a hand draws them, the same width and round
/// caps. The data is SVG path data ([wordStrokes], read by `SvgPath`).
///
/// An id it doesn't know (or none) draws nothing: the word's meaning still
/// comes, and new content never breaks an older app.
abstract final class WordDrawings {
  static const box = Size(64, 64);

  /// Every drawing it knows.
  static Iterable<String> get ids => wordStrokes.keys;

  /// The drawing the topics have of a word, by its dictionary form ("Brötchen",
  /// capitals as written: "Morgen" is not "morgen"); null: none.
  static String? of(String lemma) => _ofWord[lemma];

  @visibleForTesting
  static Iterable<String> get ofWords => _ofWord.values;

  static bool knows(String? id) => id != null && wordStrokes.containsKey(id);

  /// The strokes of [id], in drawing order; null for one it doesn't know.
  static List<Path>? strokes(String? id) {
    if (id == null) return null;
    if (_cache[id] case final strokes?) return strokes;
    final data = wordStrokes[id];
    if (data == null) return null;
    return _cache[id] = [for (final s in data) SvgPath.parse(s)];
  }

  /// The topics' words with a drawing. Left out are the ones that mean several
  /// things outside their topic, where the drawing would often be wrong:
  /// Karte (a bank card, or the menu), Rezept (the doctor's, or a recipe),
  /// Schalter (a counter, or a switch), Tafel (a board, or a bar of
  /// chocolate), Entschuldigung (excuse me, or an apology), bestellen (food,
  /// or a parcel), schwer (heavy, or difficult), Größe (a size, or a height),
  /// umtauschen (a jumper, or money), eng (tight, or narrow), Stock (a floor,
  /// or a stick), Kündigung (of a flat, or of a job), Übergabe (of a flat, or of
  /// a parcel), Schaden (a crack, or a loss), streichen (a wall, or a word).
  static const _ofWord = {
    'Abend': 'evening',
    'Abfahrt': 'departure',
    'absagen': 'cancel',
    'Adresse': 'address',
    'alt': 'old',
    'Ampel': 'traffic_light',
    'anprobieren': 'try_on',
    'anrufen': 'call',
    'Apfel': 'apple',
    'Apotheke': 'pharmacy',
    'arbeiten': 'work',
    'auf Deutsch': 'in_german',
    'aufstehen': 'get_up',
    'Aufzug': 'lift',
    'Bad': 'bathroom',
    'Balkon': 'balcony',
    'Bett': 'bed',
    'bezahlen': 'pay',
    'billig': 'cheap',
    'bitte': 'please',
    'Brezel': 'pretzel',
    'Brot': 'loaf',
    'Bruder': 'brother',
    'Brötchen': 'roll',
    'Brücke': 'bridge',
    'Buch': 'book',
    'Bus': 'bus',
    'Campingplatz': 'campsite',
    'Dusche': 'shower',
    'Ei': 'egg',
    'Eimer': 'bucket',
    'Einladung': 'invitation',
    'einziehen': 'move_in',
    'Euro': 'euro',
    'Fahrkarte': 'ticket',
    'Fahrrad': 'bicycle',
    'Familie': 'family',
    'Feierabend': 'end_of_work',
    'feiern': 'celebrate',
    'Fieber': 'fever',
    'Fisch': 'fish',
    'fliegen': 'fly',
    'Foto': 'photo',
    'Frage': 'question',
    'freihaben': 'day_off',
    'Frühstück': 'breakfast',
    'Garten': 'garden',
    'Gast': 'guest',
    'Gemüse': 'vegetables',
    'geradeaus': 'straight_on',
    'Gibt es …?': 'is_there',
    'Gleis': 'platform',
    'Guten Appetit': 'enjoy_meal',
    'Hallo': 'wave_hello',
    'Handy': 'phone',
    'Haus': 'house',
    'Hausmeister': 'caretaker',
    'Hausverwaltung': 'property_office',
    'Heft': 'exercise_book',
    'Heizung': 'radiator',
    'heißen': 'say_name',
    'hell': 'bright',
    'Hemd': 'shirt',
    'hin und zurück': 'return_trip',
    'Hose': 'trousers',
    'Husten': 'cough',
    'Kaffee': 'coffee',
    'Kalender': 'calendar',
    'kalt': 'cold',
    'kaputt': 'broken',
    'Kasse': 'till',
    'Kassenbon': 'receipt',
    'kaufen': 'basket',
    'Kaution': 'deposit',
    'Kerze': 'candle',
    'Kino': 'cinema',
    'Kirche': 'church',
    'kochen': 'cook',
    'Koffer': 'suitcase',
    'kommen': 'come_from',
    'Kopf': 'head',
    'kosten': 'price_tag',
    'krank': 'ill',
    'Kuchen': 'cake',
    'Käse': 'cheese',
    'Küche': 'kitchen',
    'Land': 'globe',
    'lesen': 'read',
    'links': 'left',
    'Markt': 'market',
    'Meer': 'sea',
    'Miete': 'rent',
    'mieten': 'key',
    'Mietvertrag': 'lease',
    'Milch': 'milk',
    'mitbringen': 'bring_along',
    'Mittag': 'midday',
    'Morgen': 'sunrise',
    'Museum': 'museum',
    'Mutter': 'mother',
    'müde': 'tired',
    'Nachmittag': 'afternoon',
    'Nacht': 'moon',
    'Name': 'name_tag',
    'Nebenkosten': 'extra_costs',
    'null': 'zero',
    'Nummer': 'phone_number',
    'Park': 'park',
    'passen': 'fits',
    'Pullover': 'jumper',
    'pünktlich': 'on_time',
    'Rechnung': 'bill',
    'rechts': 'right',
    'Regen': 'rain',
    'regnen': 'rain',
    'reparieren': 'repair',
    'Samstag': 'saturday',
    'Schlüssel': 'key',
    'Schnee': 'snow',
    'Schwester': 'sister',
    'schwimmen': 'swim',
    'sich freuen auf': 'look_forward',
    'Sonne': 'sun',
    'Sonnenbrille': 'sunglasses',
    'Speisekarte': 'menu',
    'Sprache': 'speech',
    'spät': 'late',
    'Stadt': 'city',
    'Stift': 'pen',
    'Strand': 'beach',
    'Straße': 'street',
    'Stück': 'piece',
    'Suppe': 'soup',
    'Tablette': 'tablet',
    'Tasse': 'cup',
    'Tee': 'tea',
    'Telefon': 'phone',
    'Telefonnummer': 'phone_number',
    'Termin': 'appointment',
    'Tisch': 'table',
    'Torte': 'gateau',
    'tropfen': 'drip',
    'Tschüss': 'wave_bye',
    'Tüte': 'paper_bag',
    'Uhr': 'clock',
    'Umkleidekabine': 'changing_room',
    'umsteigen': 'change_trains',
    'unterschreiben': 'sign',
    'Urlaub': 'holiday',
    'Vater': 'father',
    'Verspätung': 'delay',
    'Vormittag': 'morning',
    'warm': 'warm',
    'Wasser': 'water',
    'Wecker': 'alarm_clock',
    'wehtun': 'hurt',
    'Werkzeug': 'tools',
    'Wetter': 'weather',
    'Wind': 'wind',
    'WLAN': 'wifi',
    'Woche': 'week',
    'Wochenende': 'weekend',
    'woher': 'where_from',
    'wohnen': 'house',
    'Wohnung': 'flat',
    'Zahl': 'numbers',
    'Zeit haben': 'free_time',
    'Zelt': 'tent',
    'Zimmer': 'room',
    'zu Fuß': 'on_foot',
    'Zucker': 'sugar',
    'Zug': 'train',
    'Überraschung': 'surprise',
  };

  static final _cache = <String, List<Path>>{};

  /// Every stroke's length, and all of them together; null for one it
  /// doesn't know.
  static ({List<double> each, double total})? lengths(String? id) {
    final made = strokes(id);
    if (made == null) return null;
    return _lengths.putIfAbsent(id!, () => strokeLengths(made));
  }

  static final _lengths = <String, ({List<double> each, double total})>{};

  /// How long [id] takes to draw itself, as a hand would: longer for more
  /// line, never rushed and never slow.
  static Duration drawTime(String? id) {
    final total = lengths(id)?.total ?? 0;
    final strokes = WordDrawings.strokes(id)?.length ?? 0;
    final ms = 520 + 3.2 * total + 60 * strokes;
    return Duration(milliseconds: ms.clamp(900, 1800).round());
  }
}

/// A word's drawing in the accent's ink (or [color]), drawn as far as
/// [progress] as a hand would ([StrokePacing.hand]); nothing for a drawing
/// the app doesn't know.
class WordDrawingView extends StatelessWidget {
  const WordDrawingView({
    super.key,
    required this.drawing,
    this.progress = kAlwaysCompleteAnimation,
    this.stroke = 1.4,
    this.color,
  });

  final String? drawing;
  final Animation<double> progress;
  final double stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final strokes = WordDrawings.strokes(drawing);
    if (strokes == null) return const SizedBox.expand();
    return ExcludeSemantics(
      child: CustomPaint(
        painter: StrokesPainter(
          strokes: strokes,
          lengths: WordDrawings.lengths(drawing)!,
          box: WordDrawings.box,
          progress: progress,
          color:
              color ??
              context.colors.primary.withValues(alpha: TopicDrawingView.ink),
          stroke: stroke,
          pacing: StrokePacing.hand,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
