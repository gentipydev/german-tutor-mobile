import 'package:flutter/widgets.dart';

import '../places/place.dart';
import '../widgets/hub/hub_drawings.dart';
import 'chat_page.dart';
import 'chat_section.dart';
import 'chat_words.dart';

/// Text talk: writing with the tutor. Its card in the menu, its page, the
/// yes for it in the settings, and Heute's last word once the week's minutes
/// are used up: writing needs none.
class ChatPlace extends Place {
  const ChatPlace();

  @override
  String get id => 'chat';

  @override
  PlaceCard? menu(PlaceHost host) {
    if (host.level == null) return null;
    final line = ChatWords.line(host.tutor.name);
    return PlaceCard(
      title: ChatWords.title.de,
      titleEn: ChatWords.title.en,
      line: line.de,
      lineEn: line.en,
      drawing: HubDrawing.bubbles,
    );
  }

  @override
  TodayOffer? today(PlaceHost host) =>
      host.allowance?.usedUpAt(host.now) ?? false
      ? const TodayOffer(line: ChatWords.goesOn, turn: TodayTurn.last)
      : null;

  @override
  Widget? settings(PlaceHost host, SettingsRows rows) =>
      ChatSection(host: host, rows: rows);

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      ChatPage(host: host, close: close);
}
