import 'dart:math' as math;

import 'package:ai_assistant/utils/audio_util.dart';
import 'package:ai_assistant/utils/speech_expression.dart';
import 'package:flutter/material.dart';

/// Portrait that stands in for the conversation. It never draws the words.
class SpeakerCharacter extends StatefulWidget {
  const SpeakerCharacter({
    super.key,
    required this.listening,
    required this.inSession,
    required this.spokenText,
    required this.heardText,
  });

  final bool listening;
  final bool inSession;
  final String spokenText;
  final String heardText;

  @override
  State<SpeakerCharacter> createState() => _SpeakerCharacterState();
}

class _SpeakerCharacterState extends State<SpeakerCharacter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _tick;

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0E1116),
      child: AnimatedBuilder(
        animation: _tick,
        builder: (context, _) {
          final speaking = AudioUtil.isPlaying;
          final face = faceForSpeech(
            listening: widget.listening,
            speaking: speaking,
            inSession: widget.inSession,
            spokenText: widget.spokenText,
            heardText: widget.heardText,
          );
          final breath = math.sin(_tick.value * math.pi * 2);
          final lift = breath * (speaking ? 7 : 4);
          return Transform.translate(
            offset: Offset(0, lift),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: Image.asset(
                _assetFor(face),
                key: ValueKey(face),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
              ),
            ),
          );
        },
      ),
    );
  }
}

String _assetFor(SpeechFace face) {
  final name = switch (face) {
    SpeechFace.calm => 'calm',
    SpeechFace.listening => 'listening',
    SpeechFace.thinking => 'thinking',
    SpeechFace.speaking => 'speaking',
    SpeechFace.happy => 'happy',
    SpeechFace.sad => 'sad',
    SpeechFace.surprised => 'surprised',
    SpeechFace.caring => 'caring',
  };
  return 'assets/character/face_$name.jpg';
}
