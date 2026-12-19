/// Face shown by the clock character. The words themselves stay off screen.
enum SpeechFace { calm, listening, thinking, speaking, happy, sad, surprised, caring }

SpeechFace? emotionIn(String text) {
  final spoken = text.replaceAll(RegExp(r'\s+'), '');
  if (spoken.isEmpty) return null;
  if (_has(spoken, const ['让我想想', '我想一想', '我想想', '考虑一下', '想一下'])) {
    return SpeechFace.thinking;
  }
  if (_has(spoken, const ['哇', '真的吗', '竟然', '不会吧', '天啊', '居然', '没想到', '好惊讶', '咦'])) {
    return SpeechFace.surprised;
  }
  if (_has(spoken, const ['难过', '伤心', '对不起', '抱歉', '遗憾', '可惜', '悲伤', '失望', '哭', '心疼', '糟糕', '抱歉'])) {
    return SpeechFace.sad;
  }
  if (_has(spoken, const ['别担心', '没关系', '放心', '辛苦', '抱抱', '陪着你', '不哭', '没事的', '照顾'])) {
    return SpeechFace.caring;
  }
  if (_has(spoken, const [
    '开心',
    '高兴',
    '快乐',
    '哈哈',
    '嘻嘻',
    '太好了',
    '太棒',
    '喜欢',
    '恭喜',
    '谢谢',
    '欢迎',
    '幸福',
    '顺利',
    '成功',
    '真好',
    '好玩',
    '可爱',
    '好棒',
  ])) {
    return SpeechFace.happy;
  }
  return null;
}

SpeechFace faceForSpeech({
  required bool listening,
  required bool speaking,
  required bool inSession,
  required String spokenText,
  required String heardText,
}) {
  if (listening && !speaking) return SpeechFace.listening;
  if (speaking) return emotionIn(spokenText) ?? SpeechFace.speaking;
  if (inSession) return emotionIn(heardText) ?? SpeechFace.thinking;
  return SpeechFace.calm;
}

bool _has(String text, List<String> phrases) {
  for (final phrase in phrases) {
    if (text.contains(phrase)) return true;
  }
  return false;
}
