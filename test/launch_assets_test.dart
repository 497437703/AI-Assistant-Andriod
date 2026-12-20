import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('wake portraits are baseline jpegs the clock can decode', () async {
    const names = [
      'calm',
      'listening',
      'thinking',
      'speaking',
      'happy',
      'sad',
      'surprised',
      'caring',
    ];
    for (final name in names) {
      final bytes = File('assets/character/face_$name.jpg').readAsBytesSync();
      expect(bytes[0], 0xff);
      expect(bytes[1], 0xd8);
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1280);
      expect(frame.image.height, 720);
      frame.image.dispose();
      codec.dispose();
    }
  });

  test('the slim clock font can draw the idle caption', () async {
    final file = File('/tmp/apk-slim/NotoSansSC-subset.otf');
    if (!file.existsSync()) return;
    final bytes = file.readAsBytesSync();
    final loader = FontLoader('SubsetCheck');
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paragraph =
        (ui.ParagraphBuilder(
              ui.ParagraphStyle(fontFamily: 'SubsetCheck', fontSize: 32),
            )..addText('轻触屏幕 今天没有安排 闹钟'))
            .build()
          ..layout(const ui.ParagraphConstraints(width: 800));
    canvas.drawParagraph(paragraph, ui.Offset.zero);
    expect(paragraph.height, greaterThan(0));
  });

  test('android 8.1 launch path stays extracted, impeller off, dual abi', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('minSdk = 24'));
    expect(gradle, contains('armeabi-v7a'));
    expect(gradle, contains('arm64-v8a'));
    expect(gradle, contains('useLegacyPackaging = true'));
    final rootGradle = File('android/build.gradle.kts').readAsStringSync();
    expect(rootGradle, contains('applyMissingAndroidNamespace'));

    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('io.flutter.embedding.android.EnableImpeller'),
    );
    expect(
      RegExp(
        r'EnableImpeller"\s+android:value="false"',
      ).hasMatch(manifest.replaceAll('\n', ' ')),
      isTrue,
    );

    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('runApp('));
    expect(main, isNot(contains('AudioUtil.initPlayer')));
    expect(main, isNot(contains('AudioUtil.initRecorder')));
    expect(main, isNot(contains('Permission.microphone')));
    expect(main, contains('播放器不在这里打开'));
  });

  test('clock home follows the device clock and does not pin Shanghai', () {
    final source =
        File('lib/screens/clock_home_screen.dart').readAsStringSync();
    expect(source, contains('DateTime.now()'));
    expect(source, isNot(contains('Asia/Shanghai')));
    expect(source, isNot(contains("'上海'")));
    expect(source, isNot(contains('"上海"')));
    expect(source, contains("String _city = '';"));
    expect(source.contains("onPressed: _openTutor"), isFalse);
    expect(source, contains("onPressed: _showAlarms"));
  });
}
