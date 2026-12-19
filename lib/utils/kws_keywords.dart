import 'package:lpinyin/lpinyin.dart';

/// Initials used by the sherpa-onnx wenetspeech keyword model.
/// Longer initials come first so "zh" is not split as "z".
const List<String> _initials = <String>[
  'zh',
  'ch',
  'sh',
  'b',
  'p',
  'm',
  'f',
  'd',
  't',
  'n',
  'l',
  'g',
  'k',
  'h',
  'j',
  'q',
  'x',
  'r',
  'z',
  'c',
  's',
  'y',
  'w',
];

/// Tokens from the model's `tokens.txt` (the symbol before the id).
Set<String> loadKeywordTokens(String tokensFile) {
  final tokens = <String>{};
  for (final line in tokensFile.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    tokens.add(trimmed.split(RegExp(r'\s+')).first);
  }
  return tokens;
}

/// Turns a Chinese wake phrase into a sherpa keywords line.
///
/// The wenetspeech model expects ppinyin tokens: initial and tone-marked
/// final, then `@` and the display text. Example: `x iǎo zh ì @小智`.
/// Returns null when the phrase is not Chinese or a token is missing.
String? encodeWakeKeyword(String phrase, Set<String> tokens) {
  final compact = phrase.trim().replaceAll(RegExp(r'\s+'), '');
  if (compact.isEmpty) return null;

  final syllables = <String>[];
  for (final rune in compact.runes) {
    final char = String.fromCharCode(rune);
    if (!RegExp(r'[\u4e00-\u9fff]').hasMatch(char)) return null;
    try {
      final pinyin =
          PinyinHelper.getPinyin(
            char,
            separator: '',
            format: PinyinFormat.WITH_TONE_MARK,
          ).trim();
      if (pinyin.isEmpty) return null;
      syllables.add(pinyin);
    } on PinyinException {
      return null;
    }
  }

  final parts = <String>[];
  for (final syllable in syllables) {
    final split = _splitSyllable(syllable);
    if (split == null) return null;
    for (final token in split) {
      if (!tokens.contains(token)) return null;
      parts.add(token);
    }
  }
  if (parts.isEmpty) return null;
  return '${parts.join(' ')} @$compact';
}

List<String>? _splitSyllable(String syllable) {
  for (final initial in _initials) {
    if (syllable.startsWith(initial) && syllable.length > initial.length) {
      return <String>[initial, syllable.substring(initial.length)];
    }
  }
  if (syllable.isEmpty) return null;
  return <String>[syllable];
}
