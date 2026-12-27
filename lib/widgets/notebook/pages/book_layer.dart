import 'package:flutter/widgets.dart';

import '../../grammar/rules/page_layer.dart';

/// The notebook's pages: the first one, its three lists, a conversation, and
/// something to practise.
enum BookPart { home, words, practice, talks, talk, pattern }

/// One of them; [id]: which conversation, which pattern.
typedef BookPlace = ({BookPart part, String? id});

/// A row that opens a page: its box, and its title, which becomes the page's.
typedef RowKeys = ({GlobalKey box, GlobalKey title});

/// An open page of the notebook, over the page it was opened from: how far it
/// is scrolled, its title, and its own rows.
class BookLayer extends PageLayer {
  BookLayer(
    super.vsync,
    this.place, {
    this.known,
    this.fades = false,
    BookPlace? cameFrom,
  }) : cameFrom = cameFrom ?? place,
       super(
         // (Reduce motion would make the fade too short to be one.)
         behavior: fades
             ? AnimationBehavior.preserve
             : AnimationBehavior.normal,
       );

  final BookPlace place;

  /// The row it is behind, on the page under it: that page may have several to
  /// the same place.
  final BookPlace cameFrom;

  /// What it is called, as the row said that opened it: until its own has come.
  final String? known;
  final scroll = ScrollController();

  /// It fades in and out in place of growing: with reduce motion, or on its
  /// way back when there is no row it could go into.
  bool fades;

  /// The page itself, which stays as it is when it fades in place of growing;
  /// its title at the top, and the small one in the bar.
  final page = GlobalKey(debugLabel: 'page');
  final title = GlobalKey(debugLabel: 'title');
  final barTitle = GlobalKey(debugLabel: 'title in the bar');

  final _rows = <BookPlace, RowKeys>{};

  /// The keys of this page's row that opens [to].
  RowKeys row(BookPlace to) => _rows[to] ??= (
    box: GlobalKey(debugLabel: 'row $to'),
    title: GlobalKey(debugLabel: 'title of $to'),
  );

  /// The page over this one, whose title is on its way from or to a row here.
  BookLayer? over;

  /// Whether the title of the row that opens [to] is on its way.
  bool rowAway(BookPlace to) =>
      over != null && over!.titleAway && over!.cameFrom == to;

  /// The title of the row it came out of, while it flies ([titleFlies]).
  GlobalKey? titleFrom;
  bool titleFlies = false;

  /// Whether its title is on its way: neither the row nor the page shows it.
  bool get titleAway => titleFlies && moving;

  /// How far the portrait has gone up into the bar on it, for a portrait
  /// [span] high.
  double collapse(double span) => scroll.hasClients && span > 0
      ? (scroll.offset / span).clamp(0.0, 1.0)
      : 0;

  @override
  void rest() {
    super.rest();
    titleFrom = null;
    titleFlies = false;
  }

  void dispose() {
    flight.dispose();
    scroll.dispose();
  }
}
