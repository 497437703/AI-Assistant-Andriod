import 'package:ai_assistant/models/conversation.dart';

/// A text-chat provider the app calls itself, over an OpenAI-compatible
/// chat completions endpoint. Clock voice still goes through Xiaozhi.
enum HttpModelProvider { chatgpt, doubao, gemini }

extension HttpModelProviderInfo on HttpModelProvider {
  String get label {
    switch (this) {
      case HttpModelProvider.chatgpt:
        return 'ChatGPT';
      case HttpModelProvider.doubao:
        return '豆包';
      case HttpModelProvider.gemini:
        return 'Gemini';
    }
  }

  String get defaultBaseUrl {
    switch (this) {
      case HttpModelProvider.chatgpt:
        return 'https://api.openai.com/v1';
      case HttpModelProvider.doubao:
        return 'https://ark.cn-beijing.volces.com/api/v3';
      case HttpModelProvider.gemini:
        return 'https://generativelanguage.googleapis.com/v1beta/openai';
    }
  }

  String get defaultModel {
    switch (this) {
      case HttpModelProvider.chatgpt:
        return 'gpt-4o-mini';
      case HttpModelProvider.doubao:
        return '';
      case HttpModelProvider.gemini:
        return 'gemini-2.5-flash';
    }
  }

  String get modelHint {
    switch (this) {
      case HttpModelProvider.chatgpt:
        return '例如 gpt-4o-mini';
      case HttpModelProvider.doubao:
        return '推理接入点 ID，例如 ep-xxxx';
      case HttpModelProvider.gemini:
        return '例如 gemini-2.5-flash';
    }
  }

  /// What a saved config actually does. Voice on the clock is unchanged.
  String get subtitle {
    switch (this) {
      case HttpModelProvider.chatgpt:
        return '文字对话直接请求 OpenAI 的 chat/completions，不经过小智。时钟上的语音仍走小智。';
      case HttpModelProvider.doubao:
        return '文字对话直接请求火山方舟的 OpenAI 兼容接口，不经过小智。模型填推理接入点 ID。时钟上的语音仍走小智。';
      case HttpModelProvider.gemini:
        return '文字对话直接请求 Google 的 OpenAI 兼容接口，不经过小智。时钟上的语音仍走小智。';
    }
  }

  ConversationType get conversationType {
    switch (this) {
      case HttpModelProvider.chatgpt:
        return ConversationType.chatgpt;
      case HttpModelProvider.doubao:
        return ConversationType.doubao;
      case HttpModelProvider.gemini:
        return ConversationType.gemini;
    }
  }
}

class HttpModelConfig {
  final String id;
  final String name;
  final HttpModelProvider provider;
  final String apiKey;
  final String baseUrl;
  final String model;

  HttpModelConfig({
    required this.id,
    required this.name,
    required this.provider,
    required this.apiKey,
    required this.baseUrl,
    required this.model,
  });

  factory HttpModelConfig.fromJson(Map<String, dynamic> json) {
    return HttpModelConfig(
      id: json['id'],
      name: json['name'],
      provider: HttpModelProvider.values.byName(json['provider']),
      apiKey: json['apiKey'],
      baseUrl: json['baseUrl'],
      model: json['model'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'provider': provider.name,
      'apiKey': apiKey,
      'baseUrl': baseUrl,
      'model': model,
    };
  }

  HttpModelConfig copyWith({
    String? id,
    String? name,
    HttpModelProvider? provider,
    String? apiKey,
    String? baseUrl,
    String? model,
  }) {
    return HttpModelConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      provider: provider ?? this.provider,
      apiKey: apiKey ?? this.apiKey,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
    );
  }
}
