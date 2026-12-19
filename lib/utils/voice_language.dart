/// Spoken language the clock asks the Xiaozhi server to use.
///
/// This app does not synthesize speech. Playback is the Opus stream from the
/// server. [xiaozhiHello] puts the choice in the `language` field of the
/// connection hello: `zh-CN` for Mandarin, `en-US` for Standard English.
/// A server that ignores unknown hello fields keeps its own configured voice.
const String voiceMandarin = 'zh-CN';
const String voiceEnglish = 'en-US';

String normalizeVoiceLanguage(String? code) {
  if (code == voiceEnglish) return voiceEnglish;
  return voiceMandarin;
}

String voiceLanguageLabel(String code) {
  return normalizeVoiceLanguage(code) == voiceEnglish ? 'Standard English' : '普通话';
}

/// Client hello. `language` is a request, not a local TTS engine.
Map<String, Object> xiaozhiHello(String language) {
  return {
    'type': 'hello',
    'version': 1,
    'transport': 'websocket',
    'language': normalizeVoiceLanguage(language),
    'audio_params': {
      'format': 'opus',
      'sample_rate': 16000,
      'channels': 1,
      'frame_duration': 60,
    },
  };
}
