import 'package:ai_assistant/services/voice_preference.dart';
import 'package:ai_assistant/utils/voice_language.dart';
import 'package:flutter/material.dart';

/// Settings row for the spoken language sent to the Xiaozhi server.
class VoiceLanguageTile extends StatefulWidget {
  const VoiceLanguageTile({super.key});

  @override
  State<VoiceLanguageTile> createState() => _VoiceLanguageTileState();
}

class _VoiceLanguageTileState extends State<VoiceLanguageTile> {
  String _code = voiceMandarin;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final code = await VoicePreference.load();
    if (!mounted) return;
    setState(() => _code = code);
  }

  Future<void> _select(String code) async {
    setState(() => _code = code);
    await VoicePreference.save(code);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _option(voiceMandarin, '普通话'),
        _option(voiceEnglish, 'Standard English'),
      ],
    );
  }

  Widget _option(String code, String label) {
    return RadioListTile<String>(
      value: code,
      groupValue: _code,
      activeColor: Colors.black,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      title: Text(
        label,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      onChanged: (value) {
        if (value != null) _select(value);
      },
    );
  }
}
