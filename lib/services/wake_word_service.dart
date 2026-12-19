import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_assistant/utils/kws_keywords.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// On-device Chinese wake word using sherpa-onnx.
///
/// The Flutter package ships armeabi-v7a and arm64-v8a libraries whose
/// Android note is API 21, so they are built to load on Android 8.1.
/// If the library or the microphone fails, [ready] stays false and the
/// clock keeps the hold-to-talk button.
class WakeWordService extends ChangeNotifier {
  WakeWordService({required this.onDetected});

  static const phrasePreferenceKey = 'clock_wake_phrase';
  static const _defaultPhrase = '小智';

  final void Function() onDetected;

  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _subscription;
  sherpa.KeywordSpotter? _spotter;
  sherpa.OnlineStream? _stream;
  Set<String> _tokens = <String>{};
  String _keywordLine = '';
  int _epoch = 0;
  bool _disposed = false;
  DateTime? _lastHit;

  bool preparing = false;
  bool ready = false;
  String phrase = _defaultPhrase;
  String? error;

  Future<void> start() async {
    if (_disposed || preparing || ready) return;
    preparing = true;
    error = null;
    notifyListeners();
    try {
      await _loadPhrase();
      await _loadTokens();
      final line = encodeWakeKeyword(phrase, _tokens);
      if (line == null) {
        phrase = _defaultPhrase;
        final fallback = encodeWakeKeyword(phrase, _tokens);
        if (fallback == null) {
          throw Exception('默认唤醒词无法编码');
        }
        _keywordLine = fallback;
      } else {
        _keywordLine = line;
      }

      final keywordsFile = await _materializeKeywords(_keywordLine);
      final encoder = await _materialize('encoder.int8.onnx');
      final decoder = await _materialize('decoder.onnx');
      final joiner = await _materialize('joiner.int8.onnx');
      final tokens = await _materialize('tokens.txt');

      await sherpa.initBindingsAsync();
      _spotter = sherpa.KeywordSpotter(
        sherpa.KeywordSpotterConfig(
          model: sherpa.OnlineModelConfig(
            transducer: sherpa.OnlineTransducerModelConfig(
              encoder: encoder.path,
              decoder: decoder.path,
              joiner: joiner.path,
            ),
            tokens: tokens.path,
            numThreads: 1,
            provider: 'cpu',
            debug: false,
            modelType: 'zipformer2',
          ),
          keywordsFile: keywordsFile.path,
          keywordsScore: 1.0,
          keywordsThreshold: 0.25,
        ),
      );
      _stream = _spotter!.createStream();
      await _startMic();
      ready = true;
      preparing = false;
      error = null;
      notifyListeners();
    } catch (error, stack) {
      debugPrint('唤醒引擎启动失败: $error\n$stack');
      ready = false;
      preparing = false;
      this.error = '这台系统没能加载离线唤醒，点进对话后按住说话。';
      notifyListeners();
    }
  }

  /// Null when the phrase was saved. A Chinese sentence means it was rejected.
  Future<String?> updatePhrase(
    String next, {
    bool resumeListening = true,
  }) async {
    if (_tokens.isEmpty) {
      try {
        await _loadTokens();
      } catch (error) {
        return '唤醒词模型还没准备好';
      }
    }
    final line = encodeWakeKeyword(next, _tokens);
    if (line == null) {
      return '请用中文唤醒词。这个模型只认拼音，英文不行。';
    }
    await pauseMic();
    phrase = next.trim().replaceAll(RegExp(r'\s+'), '');
    _keywordLine = line;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(phrasePreferenceKey, phrase);
      if (_spotter != null) {
        await _materializeKeywords(line);
        _swapStream(line);
        if (ready && resumeListening) await _startMic();
      }
    } catch (error, stack) {
      debugPrint('更新唤醒词失败: $error\n$stack');
      ready = false;
      this.error = '这台系统没能加载离线唤醒，点进对话后按住说话。';
    }
    if (!_disposed) notifyListeners();
    return null;
  }

  /// Stops the wake microphone so Xiaozhi can record.
  Future<void> pauseMic() async {
    _epoch++;
    await _stopMic();
  }

  /// Starts listening again after Xiaozhi playback goes quiet.
  void scheduleResume({required bool Function() isPlaying}) {
    final epoch = _epoch;
    unawaited(_resumeWhenQuiet(epoch, isPlaying));
  }

  Future<void> _resumeWhenQuiet(int epoch, bool Function() isPlaying) async {
    // Leave a gap so the speaker can start before the microphone opens again.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    for (var i = 0; i < 60; i++) {
      if (_disposed || epoch != _epoch) return;
      if (!isPlaying()) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (_disposed || epoch != _epoch) return;
        if (!isPlaying()) break;
        continue;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (_disposed || epoch != _epoch || !ready) return;
    try {
      await _startMic();
    } catch (error, stack) {
      debugPrint('恢复唤醒麦克风失败: $error\n$stack');
      ready = false;
      this.error = '这台系统没能加载离线唤醒，点进对话后按住说话。';
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _loadPhrase() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(phrasePreferenceKey)?.trim();
    if (saved != null && saved.isNotEmpty) {
      phrase = saved;
    }
  }

  Future<void> _loadTokens() async {
    final data = await rootBundle.loadString('assets/kws/tokens.txt');
    _tokens = loadKeywordTokens(data);
  }

  Future<File> _materialize(String name) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/kws');
    await folder.create(recursive: true);
    final file = File('${folder.path}/$name');
    final data = await rootBundle.load('assets/kws/$name');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file;
  }

  Future<File> _materializeKeywords(String line) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/kws');
    await folder.create(recursive: true);
    final file = File('${folder.path}/keywords.txt');
    await file.writeAsString('$line\n', flush: true);
    return file;
  }

  void _swapStream(String line) {
    _stream?.free();
    _stream = _spotter?.createStream(keywords: line);
  }

  bool _micStarting = false;

  Future<void> _startMic() async {
    if (_disposed || _subscription != null || _micStarting) return;
    _micStarting = true;
    try {
      await _openMic();
    } finally {
      _micStarting = false;
    }
  }

  Future<void> _openMic() async {
    if (_disposed || _subscription != null) return;
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      throw Exception('没有麦克风权限');
    }
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );
    _subscription = stream.listen(
      _onPcm,
      onError: (Object error, StackTrace stack) {
        debugPrint('唤醒麦克风错误: $error\n$stack');
      },
    );
  }

  void _onPcm(Uint8List pcm) {
    final spotter = _spotter;
    final stream = _stream;
    if (_disposed || spotter == null || stream == null || pcm.length < 2) {
      return;
    }
    try {
      stream.acceptWaveform(samples: _pcmToFloat(pcm), sampleRate: 16000);
      while (spotter.isReady(stream)) {
        spotter.decode(stream);
      }
      final keyword = spotter.getResult(stream).keyword;
      if (keyword.isEmpty) return;
      spotter.reset(stream);
      final now = DateTime.now();
      if (_lastHit != null &&
          now.difference(_lastHit!) < const Duration(seconds: 2)) {
        return;
      }
      _lastHit = now;
      onDetected();
    } catch (error, stack) {
      debugPrint('唤醒识别失败: $error\n$stack');
      ready = false;
      this.error = '这台系统没能加载离线唤醒，点进对话后按住说话。';
      unawaited(pauseMic());
      if (!_disposed) notifyListeners();
    }
  }

  Float32List _pcmToFloat(Uint8List pcm) {
    final samples = pcm.length ~/ 2;
    final out = Float32List(samples);
    final view = ByteData.sublistView(pcm);
    for (var i = 0; i < samples; i++) {
      out[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return out;
  }

  Future<void> _stopMic() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    final stream = _stream;
    final spotter = _spotter;
    _stream = null;
    _spotter = null;
    unawaited(() async {
      try {
        await _stopMic();
        stream?.free();
        spotter?.free();
        await _recorder.dispose();
      } catch (error) {
        debugPrint('关闭唤醒引擎: $error');
      }
    }());
    super.dispose();
  }
}
