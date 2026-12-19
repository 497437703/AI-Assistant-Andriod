/// True when the recognizer heard a request to leave the conversation.
///
/// The match is the whole utterance, or a short ending such as "小智再见".
/// A longer sentence that merely contains these words is left alone.
bool isConversationStopPhrase(String text) {
  final normalized = text.replaceAll(
    RegExp(r'''[\s，。！？、,.!?;；~～…"'“”‘’]'''),
    '',
  );
  if (normalized.isEmpty) return false;

  const phrases = <String>{
    '停',
    '停止',
    '停下',
    '结束',
    '结束吧',
    '结束对话',
    '退出',
    '退出对话',
    '再见',
    '拜拜',
    '闭嘴',
    '别说了',
    '回到时钟',
    '返回时钟',
    '关闭对话',
    '休息吧',
  };
  if (phrases.contains(normalized)) return true;
  for (final phrase in phrases) {
    if (phrase == '停') continue;
    if (normalized.endsWith(phrase) && normalized.length <= phrase.length + 4) {
      return true;
    }
  }
  return false;
}
