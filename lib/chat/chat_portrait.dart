import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../widgets/speech_bubble.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import 'chat_face.dart';

/// The tutor's small live portrait over the messages: the same round picture
/// as in the menu, with the mood of what is being written. A face of its own
/// (the tutor's page may still lie under this one with theirs).
class ChatPortrait extends StatefulWidget {
  const ChatPortrait({super.key, required this.tutor, required this.face});

  final Tutor tutor;
  final ChatFace face;

  static const diameter = 64.0;

  @override
  State<ChatPortrait> createState() => _ChatPortraitState();
}

class _ChatPortraitState extends State<ChatPortrait> {
  late TutorPresence _tutor = _presence();

  /// (He looks about a little by himself, as somebody does who waits.)
  TutorPresence _presence() =>
      TutorPresence(tutor: widget.tutor)..look.autoGlances = true;

  @override
  void didUpdateWidget(ChatPortrait old) {
    super.didUpdateWidget(old);
    if (old.tutor.id != widget.tutor.id) {
      final before = _tutor;
      _tutor = _presence();
      WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
    }
  }

  @override
  void dispose() {
    _tutor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The face drawn so large that its round part fills the circle.
    const d = ChatPortrait.diameter, face = PortraitGeometry.face;
    final unit = d / face.width;
    return ExcludeSemantics(
      child: Container(
        width: d,
        height: d,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: SpeechBubble.fillFor(context.colors),
          shape: const CircleBorder(),
        ),
        foregroundDecoration: ShapeDecoration(
          shape: CircleBorder(
            side: BorderSide(
              color: context.colors.outlineVariant,
              width: Hairline.state,
            ),
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -face.left * unit,
              top: -face.top * unit,
              width: TutorCharacter.artboard.width * unit,
              height: TutorCharacter.artboard.height * unit,
              child: TutorCharacter(
                key: _tutor.face,
                figure: _tutor.tutor.figure,
                talking: false,
                mood: widget.face.mood,
                gestures: widget.face.gestures,
                look: _tutor.look,
                lipSync: _tutor.lipSync,
                followTouch: true,
                onTapReact: true,
                calm: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
