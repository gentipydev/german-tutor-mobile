/// The forms a beginner has to choose between (2026-12-21): the articles and
/// what is declined like them, adjectives, pronouns, the persons of a verb, and
/// the case each preposition takes. Plain tables and endings, no more German
/// than A1 and A2 need. They serve two things: the base form shown beside a
/// word to type ("mein" for "meinen"), and why a wrong form is wrong
/// (`why_wrong.dart`).
///
/// A form that isn't known is null here, never guessed.
library;

/// The three cases a beginner learns.
enum Case {
  nominative('Nominativ', 'nominative'),
  accusative('Akkusativ', 'accusative'),
  dative('Dativ', 'dative');

  const Case(this.de, this.en);

  final String de, en;
}

/// What a noun is: der, das, die, or many.
enum Gender {
  der('der'),
  das('das'),
  die('die'),
  plural('die');

  const Gender(this.article);

  final String article;
}

/// Where a form stands: its case, and what it goes with.
typedef Place = ({Case kase, Gender gender});

/// An article, or a word declined like one ("den", "keinem", "unsere").
class Determiner {
  const Determiner._(this.base, this.places);

  /// Its plain form: "der", "ein", "mein", "euer", "dieser".
  final String base;

  /// Everywhere it can stand.
  final Set<Place> places;

  static const _definite = {
    'der': [(Case.nominative, Gender.der), (Case.dative, Gender.die)],
    'den': [(Case.accusative, Gender.der), (Case.dative, Gender.plural)],
    'dem': [(Case.dative, Gender.der), (Case.dative, Gender.das)],
    'das': [(Case.nominative, Gender.das), (Case.accusative, Gender.das)],
    'die': [
      (Case.nominative, Gender.die),
      (Case.accusative, Gender.die),
      (Case.nominative, Gender.plural),
      (Case.accusative, Gender.plural),
    ],
  };

  /// "dies-er" has its endings everywhere, "ein" none where "der" and "das"
  /// begin a sentence.
  static const _strong = {
    'er': [(Case.nominative, Gender.der), (Case.dative, Gender.die)],
    'en': [(Case.accusative, Gender.der), (Case.dative, Gender.plural)],
    'em': [(Case.dative, Gender.der), (Case.dative, Gender.das)],
    'es': [(Case.nominative, Gender.das), (Case.accusative, Gender.das)],
    'e': [
      (Case.nominative, Gender.die),
      (Case.accusative, Gender.die),
      (Case.nominative, Gender.plural),
      (Case.accusative, Gender.plural),
    ],
  };
  static const _mixed = {
    '': [
      (Case.nominative, Gender.der),
      (Case.nominative, Gender.das),
      (Case.accusative, Gender.das),
    ],
    'e': [
      (Case.nominative, Gender.die),
      (Case.accusative, Gender.die),
      (Case.nominative, Gender.plural),
      (Case.accusative, Gender.plural),
    ],
    'en': [(Case.accusative, Gender.der), (Case.dative, Gender.plural)],
    'em': [(Case.dative, Gender.der), (Case.dative, Gender.das)],
    'er': [(Case.dative, Gender.die)],
  };

  static const _likeDieser = {
    'dies': 'dieser',
    'jed': 'jeder',
    'welch': 'welcher',
  };

  /// Stem to base; "euer" loses an e before an ending.
  static const _likeEin = {
    'ein': 'ein',
    'kein': 'kein',
    'mein': 'mein',
    'dein': 'dein',
    'sein': 'sein',
    'ihr': 'ihr',
    'unser': 'unser',
    'eur': 'euer',
    'euer': 'euer',
  };

  /// Whose each possessive is, as the pronoun that goes with it.
  static const owners = {
    'mein': 'ich',
    'dein': 'du',
    'sein': 'er',
    'ihr': 'sie',
    'unser': 'wir',
    'euer': 'ihr',
  };

  /// How it is written at [place]: "kein" before a der-word in the accusative is
  /// "keinen".
  String at(Place place) {
    final (stem, endings) = switch (base) {
      'der' => ('', _definite),
      'dieser' ||
      'jeder' ||
      'welcher' => (base.substring(0, base.length - 2), _strong),
      _ => (base, _mixed),
    };
    final ending = endings.entries
        .firstWhere((e) => e.value.contains((place.kase, place.gender)))
        .key;
    return base == 'euer' && ending.isNotEmpty ? 'eur$ending' : '$stem$ending';
  }

  static Determiner? parse(String word) {
    final w = word.toLowerCase();
    Set<Place> places(List<(Case, Gender)> all) => {
      for (final (kase, gender) in all) (kase: kase, gender: gender),
    };
    if (_definite[w] case final all?) return Determiner._('der', places(all));
    for (final MapEntry(key: stem, value: base) in _likeDieser.entries) {
      if (!w.startsWith(stem)) continue;
      if (_strong[w.substring(stem.length)] case final all?) {
        return Determiner._(base, places(all));
      }
    }
    for (final MapEntry(key: stem, value: base) in _likeEin.entries) {
      if (!w.startsWith(stem)) continue;
      final ending = w.substring(stem.length);
      if (stem == 'eur' && ending.isEmpty || stem == 'euer' && ending != '') {
        continue;
      }
      if (_mixed[ending] case final all?) {
        return Determiner._(base, places(all));
      }
    }
    return null;
  }
}

/// An adjective's ending, by the article before it.
abstract final class AdjectiveEnding {
  /// After der, dieser, jeder, welcher.
  static const _afterDer = {
    Gender.der: ['e', 'en', 'en'],
    Gender.das: ['e', 'e', 'en'],
    Gender.die: ['e', 'e', 'en'],
    Gender.plural: ['en', 'en', 'en'],
  };

  /// After ein, kein, mein.
  static const _afterEin = {
    Gender.der: ['er', 'en', 'en'],
    Gender.das: ['es', 'es', 'en'],
    Gender.die: ['e', 'e', 'en'],
    Gender.plural: ['en', 'en', 'en'],
  };

  /// "der neue Plan", "ein neuer Plan": where [gender]'s adjective ends in
  /// [ending]; null: nowhere after an article.
  static ({String article, Case kase})? whereEnds(
    String ending,
    Gender gender,
  ) {
    for (final kase in Case.values) {
      if (_afterDer[gender]![kase.index] == ending) {
        return (article: _article(gender, kase), kase: kase);
      }
      if (gender != Gender.plural && _afterEin[gender]![kase.index] == ending) {
        return (article: _ein(gender, kase), kase: kase);
      }
    }
    return null;
  }

  static String _article(Gender gender, Case kase) => switch ((gender, kase)) {
    (Gender.der, Case.nominative) => 'der',
    (Gender.der, Case.accusative) => 'den',
    (Gender.der || Gender.das, Case.dative) => 'dem',
    (Gender.das, _) => 'das',
    (Gender.die, Case.dative) => 'der',
    (Gender.plural, Case.dative) => 'den',
    (Gender.die || Gender.plural, _) => 'die',
  };

  static String _ein(Gender gender, Case kase) => switch ((gender, kase)) {
    (Gender.der, Case.accusative) => 'einen',
    (Gender.der || Gender.das, Case.dative) => 'einem',
    (Gender.die, Case.dative) => 'einer',
    (Gender.die || Gender.plural, _) => 'eine',
    _ => 'ein',
  };

  static final _form = RegExp(r'^(.+?)(er|es|en|em|e)$');

  /// An adjective's stem and ending ("letzt", "en"), read beside its [others]:
  /// "teuer" alone would lose its own -er.
  static ({String stem, String ending})? of(
    String word,
    Iterable<String> others,
  ) {
    final m = _form.firstMatch(word);
    if (m == null) return null;
    final stem = m.group(1)!;
    return others.every((o) => _form.firstMatch(o)?.group(1) == stem)
        ? (stem: stem, ending: m.group(2)!)
        : null;
  }
}

/// The personal pronouns, as nominative, accusative, dative.
abstract final class Pronouns {
  static const rows = [
    ['ich', 'mich', 'mir'],
    ['du', 'dich', 'dir'],
    ['er', 'ihn', 'ihm'],
    ['sie', 'sie', 'ihr'],
    ['es', 'es', 'ihm'],
    ['wir', 'uns', 'uns'],
    ['ihr', 'euch', 'euch'],
    ['sie', 'sie', 'ihnen'],
    ['Sie', 'Sie', 'Ihnen'],
  ];

  /// The row of [answer], read beside the other [options]: "ihr" is a dative
  /// beside "sie", and "Ihnen" is polite.
  static List<String>? rowOf(String answer, Iterable<String> options) {
    final all = [answer, ...options];
    List<String>? best;
    var most = 0;
    for (final row in rows) {
      if (!row.contains(answer)) continue;
      final here = all.where(row.contains).length;
      if (here > most) (best, most) = (row, here);
    }
    return best;
  }

  /// Whom [word] belongs to, as the pronoun itself, where it is only one's
  /// ("ihn": er; "ihnen": sie); null: "ihr" and "sie" are of several.
  static String? ownerOf(String word) => switch ({
    for (final row in rows)
      if (row.contains(word)) row.first,
  }) {
    final all when all.length == 1 => all.single,
    _ => null,
  };

  /// The cases [word] has in [row].
  static List<Case> casesOf(String word, List<String> row) => [
    for (final (i, form) in row.indexed)
      if (form == word) Case.values[i],
  ];
}

/// The gender of the nouns a beginner meets, and of what ends in one of them
/// ("Doppelzimmer": das); null: not known.
abstract final class Nouns {
  static const _known = {
    Gender.der:
        'Abend Anwalt Anzug Apfel Arm Arzt Bahnhof Balkon Bauch Baum Berg '
        'Bericht Beruf Bleistift Brief Bruder Bus Chef Computer Fehler Film '
        'Finger Fisch Flug Fluss Freund Fuß Garten Geburtstag Hals Herbst Hund '
        'Hut Joghurt Kaffee Käse Kellner Knochen Koffer Kollege Kopf Kuchen '
        'Kurs Laden '
        'Lehrer Löffel Mann Mantel Markt Monat Mond Morgen Mund Nachbar Name '
        'Ofen Onkel Opa Park Pass Plan Planet Platz Preis Regen Reis Rock '
        'Rucksack Rücken Saft Salat Satz Scherz Schirm Schlüssel Schnee Schrank '
        'Schuh Sohn Sommer Spiegel Sprung Stift Strand Student Stuhl Tag Tee '
        'Teller Termin '
        'Test Text Tisch Topf Traum Unfall Urlaub Vater Wagen Weg Wein Winter '
        'Zahn Zucker Zug',
    Gender.das:
        'Abendessen Angebot Auge Auto Bad Bein Bett Bier Bild Boot Brot Buch '
        'Büro Café '
        'Dorf Ei Eis Ende Essen Fenster Feuer Fieber Fleisch Flugzeug Formular '
        'Foto Frühstück Geld Gemüse Geschenk Geschäft Gesicht Gespräch Glas '
        'Gleis Haar Handy Haus Hemd Herz Hotel Interesse Jahr Kind Kino Kleid '
        'Konzert Land Leben Lied Medikament Meer Messer Mittagessen Museum Obst '
        'Ohr Paar Papier Picknick Problem Rad Radio Regal Restaurant Rezept '
        'Salz Schiff Schwein Sofa Spiel Taxi Telefon Theater Ticket Tier Tuch '
        'Wasser Wetter Wochenende Wort Zimmer',
    Gender.die:
        'Adresse Antwort Apotheke Arbeit Banane Bank Bluse Brille Brücke '
        'Butter Dusche Ecke Familie Farbe Feier Firma Flasche Frage Frau '
        'Freundin Gabel Gitarre Grippe Hand Hilfe Hochzeit Hose Idee Insel '
        'Jacke Karte Kartoffel Katze Kollegin Küche Lampe Lehrerin Miete Milch '
        'Minute Musik Mutter Nacht Nummer Oma Party Pause Person Pizza Polizei '
        'Post Reise Schuld Schule Schwester Seite Sonne Sprache Stadt Stimme '
        'Straße Stunde Studentin Suppe Tablette Tasche Tasse Tochter Toilette '
        'Treppe Tür Uhr Wand Woche Wurst Wäsche Zahl Zeit Zeitung Zitrone',
  };
  static final Map<String, Gender> _byWord = {
    for (final MapEntry(key: gender, value: words) in _known.entries)
      for (final word in words.split(' ')) word: gender,
  };

  /// Not to be looked for at a longer word's end: "Polizei" is no Ei, "Spende" no
  /// Ende, "Aroma" no Oma. (The compounds that are meant stand in the list.)
  static const _alone = {
    'Ei', 'Eis', 'Rad', 'Ohr', 'Tee', 'Arm', 'Ende', 'Essen', 'Oma', 'Opa', //
    'Wand', 'Messer', 'Post',
  };

  /// "Mädchen", "Häuschen", "Fräulein"; not "Knochen", "Menschen" or "Kirchen".
  static final _small = RegExp(
    r'([bdfgklmnptz]chen|[äöü][a-zäöüß]*[rs]chen|lein)$',
  );

  static Gender? genderOf(String noun) {
    if (_byWord[noun] case final known?) return known;
    if (RegExp(r'((?<!spr|schw)ung|heit|keit|schaft|tät|tion)$')
        .hasMatch(noun)) {
      return Gender.die;
    }
    String? last;
    for (final word in _byWord.keys) {
      if (!_alone.contains(word) &&
          noun.length > word.length + 2 &&
          noun.endsWith(word.toLowerCase()) &&
          word.length > (last?.length ?? 0)) {
        last = word;
      }
    }
    // (Before the endings: an Apfelkuchen is no little Apfelku.)
    if (last != null) return _byWord[last];
    if (_small.hasMatch(noun)) return Gender.das;
    // Languages: "Französisch".
    return noun == 'Deutsch' || noun.endsWith('isch') ? Gender.das : null;
  }

  /// Whether "die" [noun] is certain to be several: a noun that is known, with a
  /// plural's ending or dots ("Schuhe", "Bücher", "Gärten"), or one that has no
  /// singular. ("Den Studenten" may be one.)
  static bool isSeveral(String noun) {
    bool known(String one) =>
        _byWord.containsKey(one) || _byWord.containsKey(undotted(one));
    return _onlySeveral.contains(noun) ||
        !_byWord.containsKey(noun) &&
            !_ownWords.contains(noun) &&
            !_alsoOne.contains(noun) &&
            [
              for (final ending in const ['', 'e', 'er', 'n', 'en', 's'])
                if (noun.endsWith(ending))
                  noun.substring(0, noun.length - ending.length),
            ].any(known);
  }

  /// Nouns of their own that only look like a plural ("die Schranke": a barrier,
  /// no cupboards).
  static const _alsoOne = {
    'Buche', 'Halse', 'Lände', 'Passe', 'Plane', 'Schranke', 'Türe', //
  };
  static const _onlySeveral = {
    'Eltern', 'Ferien', 'Geschwister', 'Großeltern', 'Kosten', 'Leute', //
    'Möbel', 'Nebenkosten',
  };

  /// "Schaden" of "Schäden".
  static String undotted(String word) => word
      .replaceAll('ä', 'a')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('Ä', 'A')
      .replaceAll('Ö', 'O')
      .replaceAll('Ü', 'U');

  /// The nouns with two plurals: "Worte" and "Wörter".
  static const _twoPlurals = {
    'Album', 'Balkon', 'Ballon', 'Band', 'Bank', 'Bau', 'Block', 'Bogen', //
    'Cent', 'Denkmal', 'Ding', 'Dollar', 'Dorn', 'Euro', 'General', 'Globus',
    'Joghurt', 'Junge', 'Karton', 'Kasten', 'Kerl', 'Kiefer', 'Komma', 'Konto',
    'Kragen', 'Kumpel', 'Laden', 'Land', 'Leiter', 'Lift', 'Mädel', 'Magen',
    'Mann', 'Mutter', 'Onkel', 'Park', 'Pizza', 'Post', 'Schal', 'Scheck',
    'Schild', 'See', 'Steuer', 'Stock', 'Strauß', 'Streik', 'Test', 'Thema',
    'Tor', 'Tuch', 'Tunnel', 'Wagen', 'Wort', 'Zeh',
  };

  /// Words of their own that a wrong ending makes of a noun.
  static const _ownWords = {
    'Abends', 'Anfänger', 'Anrufer', 'Arbeiter', 'Ausländer', 'Bader', //
    'Ballen', 'Banker', 'Besucher', 'Buchen', 'Busen', 'Drucker', 'Eisen',
    'Empfänger', 'Fallen', 'Färben', 'Fischer', 'Fleischer', 'Glaser',
    'Gründer', 'Hüter', 'Kämpfer', 'Käufer', 'Läufer', 'Mittags', 'Morgens',
    'Musiker', 'Nachts', 'Parker', 'Planen', 'Planer', 'Posten', 'Poster',
    'Raten', 'Raucher', 'Reisen', 'Rinden', 'Rocker', 'Schalen', 'Schiffer',
    'Schläger', 'Schnitten', 'Schranken', 'Spieler', 'Städter', 'Stifter',
    'Stürmer', 'Tags', 'Tänzer', 'Tester', 'Texter', 'Töpfer', 'Toren',
    'Traumen', 'Träumer', 'Urlauber', 'Versucher', 'Vogeln', 'Vögeln',
    'Winden', 'Zahler', 'Zählen', 'Zähler',
  };

  /// Whether [form], made of [noun] with a wrong ending, is certain to be no
  /// plural: neither its second one, nor that of another word ("Buchen" are
  /// beeches).
  static bool isNoPlural(String form, String noun) {
    bool ends(String word, String on) =>
        word == on || word.endsWith(on.toLowerCase());
    return !_twoPlurals.any((other) => ends(noun, other)) &&
        !_ownWords.any((other) => ends(form, other));
  }
}

/// The case a preposition takes; null for one of both ("in", "auf") or one
/// that isn't known.
abstract final class Prepositions {
  static const _both = {
    'an',
    'auf',
    'hinter',
    'in',
    'neben',
    'über',
    'unter',
    'vor',
    'zwischen',
  };

  /// Whether [word] is one of either kind: the nominative never follows it.
  static bool has(String word) =>
      caseOf(word) != null || _both.contains(word.toLowerCase());

  static const _accusative = {
    'durch': 'durch den Park',
    'für': 'für dich',
    'gegen': 'gegen den Wind',
    'ohne': 'ohne dich',
    'um': 'um den Tisch',
  };
  static const _dative = {
    'aus': 'aus dem Haus',
    'bei': 'bei mir',
    'mit': 'mit mir',
    'nach': 'nach der Arbeit',
    'seit': 'seit einem Jahr',
    'von': 'von mir',
    'zu': 'zu mir',
  };

  static ({Case kase, String example})? caseOf(String preposition) {
    final p = preposition.toLowerCase();
    if (_accusative[p] case final example?) {
      return (kase: Case.accusative, example: example);
    }
    if (_dative[p] case final example?) {
      return (kase: Case.dative, example: example);
    }
    return null;
  }
}

/// Who a verb's form goes with.
enum Person {
  ich('ich'),
  du('du'),
  er('er, sie, es'),
  wir('wir'),
  ihr('ihr'),
  sie('sie und Sie');

  const Person(this.words);

  final String words;
}

enum Tense { present, past, wish }

/// A form of a verb: whose, when, and of which verb.
typedef VerbForm = ({String verb, Set<Person> persons, Tense tense});

abstract final class Verbs {
  static const _er = {Person.ich, Person.er};
  static const _wir = {Person.wir, Person.sie};

  /// The verbs that follow no ending.
  static final Map<String, VerbForm> _known = () {
    final out = <String, VerbForm>{};
    void six(String verb, Tense tense, List<String> forms, {bool same = true}) {
      // ich, du, er, wir, ihr; "sie" is as "wir". With [same], "er" is as "ich".
      final [ich, du, er, wir, ihr] = forms;
      VerbForm of(Set<Person> persons) =>
          (verb: verb, persons: persons, tense: tense);
      out[ich] = of(same ? _er : {Person.ich});
      out[du] = of({Person.du});
      if (!same) out[er] = of({Person.er});
      out[wir] = of(_wir);
      out[ihr] = of({Person.ihr});
    }

    const now = Tense.present, past = Tense.past;
    six('sein', now, ['bin', 'bist', 'ist', 'sind', 'seid'], same: false);
    six('sein', past, ['war', 'warst', 'war', 'waren', 'wart']);
    six('haben', now, ['habe', 'hast', 'hat', 'haben', 'habt'], same: false);
    six('haben', past, ['hatte', 'hattest', 'hatte', 'hatten', 'hattet']);
    six('haben', Tense.wish, ['hätte', 'hättest', 'hätte', 'hätten', 'hättet']);
    six('werden', now, [
      'werde',
      'wirst',
      'wird',
      'werden',
      'werdet',
    ], same: false);
    for (final (verb, one, many, then) in const [
      ('können', 'kann', 'könn', 'konnt'),
      ('müssen', 'muss', 'müss', 'musst'),
      ('wollen', 'will', 'woll', 'wollt'),
      ('sollen', 'soll', 'soll', 'sollt'),
      ('dürfen', 'darf', 'dürf', 'durft'),
      ('mögen', 'mag', 'mög', 'mocht'),
    ]) {
      final du = one.endsWith('s') ? '${one}t' : '${one}st';
      six(verb, past, [
        '${then}e',
        '${then}est',
        '${then}e',
        '${then}en',
        '${then}et',
      ]);
      six(verb, now, [one, du, one, '${many}en', '${many}t']);
    }
    six('möchten', now, ['möchte', 'möchtest', 'möchte', 'möchten', 'möchtet']);
    six('wissen', now, ['weiß', 'weißt', 'weiß', 'wissen', 'wisst']);
    six('tun', now, ['tue', 'tust', 'tut', 'tun', 'tut'], same: false);
    out['tut'] = (verb: 'tun', persons: {Person.er, Person.ihr}, tense: now);
    six('können', Tense.wish, [
      'könnte',
      'könntest',
      'könnte',
      'könnten',
      'könntet',
    ]);
    return out;
  }();

  /// The verbs whose vowel changes with du and er, by the stem it has there.
  static const _changing = {
    'befehlen': 'befiehl',
    'blasen': 'bläs',
    'braten': 'brät',
    'brechen': 'brich',
    'empfehlen': 'empfiehl',
    'erschrecken': 'erschrick',
    'essen': 'iss',
    'fahren': 'fähr',
    'fallen': 'fäll',
    'fangen': 'fäng',
    'geben': 'gib',
    'gelten': 'gilt',
    'graben': 'gräb',
    'halten': 'hält',
    'helfen': 'hilf',
    'laden': 'läd',
    'lassen': 'läss',
    'laufen': 'läuf',
    'lesen': 'lies',
    'messen': 'miss',
    'nehmen': 'nimm',
    'raten': 'rät',
    'schlafen': 'schläf',
    'schlagen': 'schläg',
    'sehen': 'sieh',
    'sprechen': 'sprich',
    'stehlen': 'stiehl',
    'sterben': 'stirb',
    'stoßen': 'stöß',
    'tragen': 'träg',
    'treffen': 'triff',
    'treten': 'tritt',
    'vergessen': 'vergiss',
    'wachsen': 'wächs',
    'waschen': 'wäsch',
    'werben': 'wirb',
    'werfen': 'wirf',
  };

  /// The prefixes that stay where they are: "er|halten", "ge|fallen".
  static const _staying = [
    '', 'be', 'ent', 'er', 'ge', 'über', 'unter', 'ver', 'wider', 'zer', //
  ];

  /// The stem [verb] has with du and er, if its vowel changes there: its own, or
  /// the plain verb's behind a prefix that stays ("erhält"); null: it doesn't.
  static String? _changedStem(String verb) {
    for (final prefix in _staying) {
      if (!verb.startsWith(prefix)) continue;
      if (_changing[verb.substring(prefix.length)] case final stem?) {
        return '$prefix$stem';
      }
    }
    return null;
  }

  static final _prefix = RegExp(
    r'^(ab|an|auf|aus|ein|fern|her|hin|los|mit|nach|vor|weg|weh|zu|zurück)'
    r'(?=..)',
  );

  /// The verb without a prefix that leaves it ("einladen": "laden").
  static String plain(String verb) {
    final rest = verb.replaceFirst(_prefix, '');
    return _changedStem(rest) != null ? rest : verb;
  }

  /// "sein", "haben", a modal verb or another that follows no ending, from any of
  /// its forms.
  static VerbForm? known(String form) => _known[form.toLowerCase()];

  /// Whose [form] of the verb [verb] is, in the present; null where the
  /// ending alone doesn't say.
  static VerbForm? formOf(String form, String? verb) {
    final f = form.toLowerCase();
    if (_known[f] case final known?) return known;
    if (verb == null || !verb.endsWith('n')) return null;
    final v = plain(verb.toLowerCase());
    VerbForm of(Set<Person> persons) =>
        (verb: verb, persons: persons, tense: Tense.present);
    if (f == v) return of(_wir);
    final stem = v.substring(0, v.length - (v.endsWith('en') ? 2 : 1));
    final other = _changedStem(v);
    final changed = other != null && f.startsWith(other);
    if (!changed && !f.startsWith(stem)) return null;
    final ending = f.substring((changed ? other : stem).length);
    // "du isst", "er isst": an s before the ending swallows du's own.
    final hissing = RegExp(r'[sßxz]$').hasMatch(changed ? other : stem);
    if (changed) {
      return switch (ending) {
        'st' => of({Person.du}),
        't' => of(hissing ? {Person.du, Person.er} : {Person.er}),
        '' when f.endsWith('t') => of({Person.er}), // "er hält"
        _ => null,
      };
    }
    return switch (ending) {
      'e' => of({Person.ich}),
      // (Nobody's, where the vowel changes: "sprechst".)
      'st' || 'est' => other == null ? of({Person.du}) : null,
      't' || 'et' => of({
        if (other == null && hissing) Person.du,
        if (other == null) Person.er,
        Person.ihr,
      }),
      _ => null,
    };
  }

  /// The forms of [verb] in [tense] that are certain, with whom each goes: all of
  /// a verb that follows no ending; of another, in the present, the one that is
  /// its infinitive, and with ich.
  static Iterable<({String form, Set<Person> persons})> formsOf(
    String verb,
    Tense tense,
  ) sync* {
    final own = [
      for (final MapEntry(key: form, value: of) in _known.entries)
        if (of.verb == verb && of.tense == tense)
          (form: form, persons: of.persons),
    ];
    if (own.isNotEmpty) {
      yield* own;
    } else if (tense == Tense.present && verb.endsWith('en')) {
      final v = plain(verb);
      yield (form: v, persons: _wir);
      yield (form: v.substring(0, v.length - 1), persons: const {Person.ich});
    }
  }

  /// How one asks of du, ihr and Sie with [verb]: "sprich", "sprecht",
  /// "sprechen"; null for one that has forms of its own.
  static ({String du, String ihr, String sie})? requestOf(String verb) {
    final v = plain(verb.toLowerCase());
    if (_known.values.any((of) => of.verb == v) || !v.endsWith('en')) {
      return null;
    }
    final stem = v.substring(0, v.length - 2), changed = _changedStem(v);
    // ("arbeite", "arbeitet": the ending needs its e.)
    final soft = RegExp(r'([td]|[^aeiouäöülrh][mn])$').hasMatch(stem);
    return (
      // ("sprechen: sprich"; but "fahren: fahr".)
      du:
          changed != null &&
              RegExp('i[^aeiou]*\$|ie[^aeiou]*\$').hasMatch(changed)
          ? changed
          : soft
          ? '${stem}e'
          : stem,
      ihr: soft ? '${stem}et' : '${stem}t',
      sie: v,
    );
  }

  /// The vowel that makes a past of [verb] where the present has its ä: "du
  /// schläfst", "du schliefst". Null: its past has other letters, too.
  static String? pastVowel(String verb) {
    for (final prefix in _staying) {
      if (!verb.startsWith(prefix)) continue;
      if (_past[verb.substring(prefix.length)] case final vowel?) return vowel;
    }
    return null;
  }

  static const _past = {
    'blasen': 'ie', 'braten': 'ie', 'fangen': 'i', 'halten': 'ie', //
    'raten': 'ie', 'schlafen': 'ie',
  };

  /// Whether the vowel of [verb] changes with du and er.
  static bool changes(String verb) =>
      _changedStem(plain(verb.toLowerCase())) != null;

  /// The infinitive that [options] are forms of, as far as they tell it: one
  /// of them ("gehen"), or the ich-form with -n ("sage"). The right one comes
  /// first ([of]): it has to be a form of that verb, whatever somebody made of it
  /// ("Er gibe …" is no "giben").
  static String? infinitiveOf(Iterable<String> options, {String? of}) {
    final all = [for (final o in options) o.toLowerCase()];
    final right = of?.toLowerCase();
    for (final o in [?right, ...all]) {
      if (known(o) case final form?) return form.verb;
    }
    if (right != null) {
      for (final prefix in _staying) {
        for (final MapEntry(key: verb, value: stem) in _changing.entries) {
          final whole = '$prefix$verb';
          if (right.startsWith('$prefix$stem') &&
              formOf(right, whole) != null) {
            return whole;
          }
        }
      }
    }
    for (final o in [
      ...all.where((o) => o.endsWith('en')),
      for (final o in all)
        if (o.endsWith('e')) '${o}n',
    ]) {
      if (right == null || formOf(right, o) != null) return o;
    }
    return null;
  }
}
