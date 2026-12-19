import 'package:ai_assistant/services/xiaozhi_service.dart';
import 'package:ai_assistant/utils/voice_language.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved spoken-language request. The next Xiaozhi hello carries it.
class VoicePreference {
  static const preferenceKey = 'clock_voice_language';

  static Future<String> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = normalizeVoiceLanguage(prefs.getString(preferenceKey));
    XiaozhiService.applyVoiceLanguage(code, resend: false);
    return code;
  }

  static Future<void> save(String code) async {
    final normalized = normalizeVoiceLanguage(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(preferenceKey, normalized);
    XiaozhiService.applyVoiceLanguage(normalized);
  }
}
