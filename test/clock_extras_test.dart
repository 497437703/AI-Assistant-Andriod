import 'dart:io';

import 'package:ai_assistant/utils/kws_keywords.dart';
import 'package:ai_assistant/utils/weather_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Set<String> tokens;

  setUpAll(() {
    tokens = loadKeywordTokens(
      File('assets/kws/tokens.txt').readAsStringSync(),
    );
  });

  test('chinese wake words match the wenetspeech keyword tokens', () {
    expect(encodeWakeKeyword('小智', tokens), 'x iǎo zh ì @小智');
    expect(encodeWakeKeyword('小爱同学', tokens), 'x iǎo ài t óng x ué @小爱同学');
    expect(encodeWakeKeyword('你好军哥', tokens), 'n ǐ h ǎo j ūn g ē @你好军哥');
  });

  test('english wake words are rejected', () {
    expect(encodeWakeKeyword('hello', tokens), isNull);
    expect(encodeWakeKeyword('  ', tokens), isNull);
  });

  test('open-meteo weather codes have short chinese labels', () {
    expect(weatherLabel(0), '晴');
    expect(weatherLabel(2), '多云');
    expect(weatherLabel(3), '阴');
    expect(weatherLabel(61), '小雨');
    expect(weatherLabel(95), '雷雨');
    expect(weatherLabel(1234), '天气');
  });
}
