import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_texts.dart';
import 'hint_button.dart';
import 'notebook/notebook_parts.dart';
import 'page_card.dart';

/// The question before the first conversation: that the tutor is an AI, that
/// the learner's voice goes to OpenAI, what else does, and what Sprechi keeps
/// (`TutorTexts.voiceGoes`). A yes starts the conversation they asked for,
/// "Nicht jetzt" leaves the page as it was; no conversation starts without a
/// yes (`VoiceConsent`).
///
/// Its English shows at every level, not only for A0–A1: whoever says yes
/// has to have understood it. The tutor page avoids du and Sie.
class VoiceConsentCard extends StatelessWidget {
  const VoiceConsentCard({
    super.key,
    required this.tutor,
    required this.onAgree,
    required this.onLater,
    this.maxHeight = double.infinity,
  });

  final Tutor tutor;
  final VoidCallback onAgree, onLater;
  final double maxHeight;

  static const agree = 'Einverstanden';
  static const agreeEn = 'I agree';
  static const later = 'Nicht jetzt';
  static const laterEn = 'Not now';

  @override
  Widget build(BuildContext context) {
    void answer(VoidCallback then) {
      unawaited(HapticFeedback.selectionClick());
      then();
    }

    final (title, titleEn) = tutor.isAnAi;
    return PageCard(
      maxHeight: maxHeight,
      head: Padding(
        padding: const EdgeInsets.only(right: Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GermanText(title, style: context.text.titleMedium),
            HelpLine(titleEn),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (de, en)) in tutor.voiceGoes.indexed) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            GermanText(de, style: context.text.bodyMedium),
            HelpLine(en),
          ],
        ],
      ),
      actions: Wrap(
        alignment: WrapAlignment.end,
        spacing: Space.xs,
        runSpacing: Space.xs,
        children: [
          HintButton(
            text: later,
            hint: laterEn,
            onPressed: () => answer(onLater),
          ),
          HintButton(
            text: agree,
            hint: agreeEn,
            primary: true,
            onPressed: () => answer(onAgree),
          ),
        ],
      ),
    );
  }
}
