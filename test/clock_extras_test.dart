import 'dart:io';

import 'package:ai_assistant/utils/kws_keywords.dart';
import 'package:ai_assistant/utils/speech_expression.dart';
import 'package:ai_assistant/utils/voice_language.dart';
import 'package:ai_assistant/utils/stop_phrase.dart';
import 'package:ai_assistant/utils/weather_text.dart';
import 'package:ai_assistant/utils/home_command.dart';
import 'package:ai_assistant/services/home_assistant.dart';
import 'package:ai_assistant/services/tutor.dart';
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

  test('stop phrases end a conversation and ordinary speech does not', () {
    expect(isConversationStopPhrase('结束'), isTrue);
    expect(isConversationStopPhrase('再见。'), isTrue);
    expect(isConversationStopPhrase('小智再见'), isTrue);
    expect(isConversationStopPhrase('今天停止下雨吗'), isFalse);
    expect(isConversationStopPhrase('帮我结束这份报告的摘要'), isFalse);
  });

  test('the face follows what is being said', () {
    expect(
      faceForSpeech(
        listening: true,
        speaking: false,
        inSession: true,
        spokenText: '今天天气真好',
        heardText: '',
      ),
      SpeechFace.listening,
    );
    expect(
      faceForSpeech(
        listening: false,
        speaking: false,
        inSession: true,
        spokenText: '',
        heardText: '现在几点',
      ),
      SpeechFace.thinking,
    );
    expect(
      faceForSpeech(
        listening: false,
        speaking: true,
        inSession: true,
        spokenText: '太好了，恭喜你',
        heardText: '我难过',
      ),
      SpeechFace.happy,
    );
    expect(emotionIn('对不起，让你失望了'), SpeechFace.sad);
    expect(emotionIn('哇，居然是这样'), SpeechFace.surprised);
    expect(emotionIn('别担心，我陪着你'), SpeechFace.caring);
    expect(emotionIn('让我想想'), SpeechFace.thinking);
    expect(emotionIn('现在去厨房'), isNull);
  });

  test('spoken language is a hello request, not a local voice', () {
    expect(normalizeVoiceLanguage('en-US'), voiceEnglish);
    expect(normalizeVoiceLanguage('zh-CN'), voiceMandarin);
    expect(normalizeVoiceLanguage('fr'), voiceMandarin);
    expect(normalizeVoiceLanguage(null), voiceMandarin);

    final mandarin = xiaozhiHello(voiceMandarin);
    final english = xiaozhiHello(voiceEnglish);
    expect(mandarin['language'], 'zh-CN');
    expect(english['language'], 'en-US');
    expect(english['type'], 'hello');
    expect((english['audio_params'] as Map)['format'], 'opus');
    expect(voiceLanguageLabel(voiceEnglish), 'Standard English');
    expect(voiceLanguageLabel(voiceMandarin), '普通话');
  });

  test('open-meteo weather codes have short chinese labels', () {
    expect(weatherLabel(0), '晴');
    expect(weatherLabel(2), '多云');
    expect(weatherLabel(3), '阴');
    expect(weatherLabel(61), '小雨');
    expect(weatherLabel(95), '雷雨');
    expect(weatherLabel(1234), '天气');
  });

  test('short phrases control lights and curtains', () {
    final lights = parseHomeCommand('开灯');
    expect(lights?.kind, HomeDeviceKind.light);
    expect(lights?.action, HomeDeviceAction.turnOn);
    expect(lights?.name, isNull);

    final named = parseHomeCommand('把客厅的灯关上');
    expect(named?.name, '客厅');
    expect(named?.action, HomeDeviceAction.turnOff);

    final curtains = parseHomeCommand('打开窗帘');
    expect(curtains?.kind, HomeDeviceKind.cover);
    expect(curtains?.action, HomeDeviceAction.turnOn);

    expect(parseHomeCommand('今天开灯了吗'), isNull);

    final devices = devicesFromStates([
      {
        'entity_id': 'light.living',
        'state': 'off',
        'attributes': {'friendly_name': '客厅灯'},
      },
      {
        'entity_id': 'cover.bedroom',
        'state': 'closed',
        'attributes': {'friendly_name': '卧室窗帘'},
      },
      {'entity_id': 'switch.fan', 'state': 'on', 'attributes': {}},
    ]);
    expect(devices.map((device) => device.entityId), containsAll([
      'light.living',
      'cover.bedroom',
    ]));
    expect(devices, hasLength(2));
    expect(
      devicesForCommand(devices, named!).map((device) => device.entityId),
      ['light.living'],
    );
  });

  test('tutor uses dify, then xiaozhi, then local documents', () {
    expect(
      resolveTutor(
        preference: 'auto',
        difyIds: ['d1'],
        xiaozhiIds: ['x1'],
      ).source,
      TutorSource.dify,
    );
    expect(
      resolveTutor(
        preference: 'auto',
        difyIds: const [],
        xiaozhiIds: ['x1'],
      ).source,
      TutorSource.xiaozhi,
    );
    expect(
      resolveTutor(
        preference: 'dify',
        difyIds: const [],
        xiaozhiIds: const [],
      ).source,
      TutorSource.local,
    );

    final hits = searchKnowledge('光合作用是什么', [
      const KnowledgeDoc(
        id: '1',
        title: '生物',
        body: '细胞会呼吸。\n光合作用把光变成养分。',
      ),
    ]);
    expect(hits.single.excerpt, contains('光合作用'));
    expect(searchKnowledge('火星殖民', hits.isEmpty ? [] : [
      const KnowledgeDoc(id: '1', title: '生物', body: '光合作用把光变成养分。'),
    ]), isEmpty);
  });

  test('DateTime.now is the device local wall clock', () {
    final now = DateTime.now();
    expect(now.isUtc, isFalse);
    expect(now.timeZoneOffset, DateTime.now().timeZoneOffset);
  });
}
