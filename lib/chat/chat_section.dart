import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../places/place.dart';
import '../widgets/settings/settings_parts.dart';
import 'chat_words.dart';
import 'writing_consent.dart';

/// "Schreiben" in the settings: whether the learner's messages may go to
/// OpenAI, as they said on the page, and the way to take it back.
class ChatSection extends StatefulWidget {
  const ChatSection({super.key, required this.host, required this.rows});

  final PlaceHost host;
  final SettingsRows rows;

  static const row = 'writing';

  @override
  State<ChatSection> createState() => _ChatSectionState();
}

class _ChatSectionState extends State<ChatSection> {
  late bool? _now = WritingConsent.of(widget.host);

  void _say(bool given) {
    unawaited(HapticFeedback.selectionClick());
    if (given != _now) {
      setState(() => _now = given);
      unawaited(WritingConsent.say(widget.host, given: given));
    }
    widget.rows.closeSoon(ChatSection.row);
  }

  @override
  Widget build(BuildContext context) {
    final help = widget.host.help;
    final now = switch (_now) {
      null => ChatWords.unasked,
      true => ChatWords.allowed,
      false => ChatWords.denied,
    };
    SettingOption option(bool given, Both text, Both means) => SettingOption(
      text: text.de,
      hint: help ? means.en : means.de,
      selected: _now == given,
      onPressed: () => _say(given),
    );
    return SettingsSection(
      title: ChatWords.title.de,
      help: help ? ChatWords.title.en : null,
      children: [
        SettingsCard(
          children: [
            SettingRow(
              key: widget.rows.keyOf(ChatSection.row),
              label: ChatWords.setting.de,
              help: help ? ChatWords.setting.en : null,
              value: now.de,
              valueHelp: help ? now.en : null,
              open: widget.rows.isOpen(ChatSection.row),
              onToggle: () => widget.rows.toggle(ChatSection.row),
              choices: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  option(
                    true,
                    ChatWords.allowed,
                    ChatWords.allowedMeans(widget.host.tutor.name),
                  ),
                  option(false, ChatWords.denied, ChatWords.deniedMeans),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
