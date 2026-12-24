import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/hint_button.dart';
import '../widgets/notebook/notebook_parts.dart';
import 'chat_words.dart';

/// The question before the first message, and before the first exam letter:
/// whether what they write may go to OpenAI ([ChatWords.goes]).
class WritingQuestion extends StatelessWidget {
  const WritingQuestion({
    super.key,
    required this.title,
    required this.tutor,
    required this.onAgree,
    required this.onLater,
  });

  /// What the AI does here.
  final Both title;
  final String tutor;
  final VoidCallback onAgree, onLater;

  @override
  Widget build(BuildContext context) {
    // (Large text on a small phone: it scrolls, the buttons stay in view.)
    final most = MediaQuery.sizeOf(context).height * 0.6;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: most),
        child: NotebookCard(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GermanText(title.de, style: context.text.titleMedium),
                      HelpLine(title.en),
                      for (final line in ChatWords.goes(tutor)) ...[
                        const SizedBox(height: Space.sm),
                        GermanText(line.de, style: context.text.bodyMedium),
                        HelpLine(line.en),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    HintButton(
                      text: ChatWords.later.de,
                      hint: ChatWords.later.en,
                      onPressed: onLater,
                    ),
                    HintButton(
                      text: ChatWords.agree.de,
                      hint: ChatWords.agree.en,
                      primary: true,
                      onPressed: onAgree,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
