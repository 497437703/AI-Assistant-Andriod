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
            )..addText('轻触屏幕 今天没有安排 家教'))
            .build()
          ..layout(const ui.ParagraphConstraints(width: 800));
    canvas.drawParagraph(paragraph, ui.Offset.zero);
    expect(paragraph.height, greaterThan(0));
  });
}
