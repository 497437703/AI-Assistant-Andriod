import 'dart:math' as math;

import 'package:ai_assistant/utils/audio_util.dart';
import 'package:ai_assistant/utils/speech_expression.dart';
import 'package:flutter/material.dart';

/// Portrait that stands in for the conversation. It never draws the words.
class SpeakerCharacter extends StatefulWidget {
  const SpeakerCharacter({
    super.key,
    required this.listening,
    required this.inSession,
    required this.spokenText,
    required this.heardText,
  });

  final bool listening;
  final bool inSession;
  final String spokenText;
  final String heardText;

  @override
  State<SpeakerCharacter> createState() => _SpeakerCharacterState();
}

class _SpeakerCharacterState extends State<SpeakerCharacter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _tick;

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _tick,
      builder: (context, _) {
        final speaking = AudioUtil.isPlaying;
        final face = faceForSpeech(
          listening: widget.listening,
          speaking: speaking,
          inSession: widget.inSession,
          spokenText: widget.spokenText,
          heardText: widget.heardText,
        );
        return CustomPaint(
          painter: _PortraitPainter(
            face: face,
            t: _tick.value,
            talking: speaking,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter({
    required this.face,
    required this.t,
    required this.talking,
  });

  final SpeechFace face;
  final double t;
  final bool talking;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final ground = size.height * 0.78;
    final breath = math.sin(t * math.pi * 2) * 6;
    final headR = math.min(size.width, size.height) * 0.16;
    final head = Offset(cx, ground - headR * 3.15 + breath);

    _glow(canvas, head, headR);
    _shoulders(canvas, cx, ground, headR);
    _neck(canvas, head, headR);
    _hairBack(canvas, head, headR);
    _face(canvas, head, headR);
    _ears(canvas, head, headR);
    _blush(canvas, head, headR);
    _brows(canvas, head, headR);
    _eyes(canvas, head, headR);
    _mouth(canvas, head, headR);
    _bangs(canvas, head, headR);
  }

  void _glow(Canvas canvas, Offset head, double headR) {
    final pulse = face == SpeechFace.listening ? 0.55 + 0.45 * math.sin(t * math.pi * 4) : 0.35;
    final color = switch (face) {
      SpeechFace.happy => const Color(0xFFFFC46B),
      SpeechFace.sad => const Color(0xFF7EA0C4),
      SpeechFace.surprised => const Color(0xFFE7D27A),
      SpeechFace.caring => const Color(0xFFE7A3B0),
      SpeechFace.thinking => const Color(0xFF9BB0C9),
      SpeechFace.listening => const Color(0xFF8FD0B0),
      _ => const Color(0xFFD7B08A),
    };
    canvas.drawCircle(
      head,
      headR * (2.6 + pulse * 0.35),
      Paint()
        ..color = color.withOpacity(0.16 + pulse * 0.08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
    );
  }

  void _shoulders(Canvas canvas, double cx, double ground, double headR) {
    final path = Path()
      ..moveTo(cx - headR * 2.4, ground)
      ..quadraticBezierTo(cx - headR * 2.1, ground - headR * 1.5, cx, ground - headR * 1.15)
      ..quadraticBezierTo(cx + headR * 2.1, ground - headR * 1.5, cx + headR * 2.4, ground)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF3E4C63));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF2A3344)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _neck(Canvas canvas, Offset head, double headR) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(head.dx, head.dy + headR * 1.15),
          width: headR * 0.55,
          height: headR * 0.7,
        ),
        const Radius.circular(12),
      ),
      Paint()..color = const Color(0xFFE7BBA4),
    );
  }

  void _hairBack(Canvas canvas, Offset head, double headR) {
    final path = Path()
      ..addOval(Rect.fromCircle(center: head.translate(0, -headR * 0.08), radius: headR * 1.18))
      ..moveTo(head.dx - headR * 1.05, head.dy)
      ..quadraticBezierTo(
        head.dx - headR * 1.35,
        head.dy + headR * 1.6,
        head.dx - headR * 0.7,
        head.dy + headR * 2.05,
      )
      ..lineTo(head.dx + headR * 0.7, head.dy + headR * 2.05)
      ..quadraticBezierTo(
        head.dx + headR * 1.35,
        head.dy + headR * 1.6,
        head.dx + headR * 1.05,
        head.dy,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF2C211F));
  }

  void _face(Canvas canvas, Offset head, double headR) {
    canvas.drawOval(
      Rect.fromCenter(center: head, width: headR * 1.72, height: headR * 2.05),
      Paint()..color = const Color(0xFFF3D0BC),
    );
  }

  void _ears(Canvas canvas, Offset head, double headR) {
    final paint = Paint()..color = const Color(0xFFE8BBA6);
    canvas.drawOval(
      Rect.fromCenter(
        center: head.translate(-headR * 0.86, headR * 0.08),
        width: headR * 0.28,
        height: headR * 0.42,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: head.translate(headR * 0.86, headR * 0.08),
        width: headR * 0.28,
        height: headR * 0.42,
      ),
      paint,
    );
  }

  void _blush(Canvas canvas, Offset head, double headR) {
    final strong = face == SpeechFace.happy || face == SpeechFace.caring || face == SpeechFace.surprised;
    final paint = Paint()..color = const Color(0xFFE8928A).withOpacity(strong ? 0.45 : 0.22);
    canvas.drawOval(
      Rect.fromCenter(
        center: head.translate(-headR * 0.42, headR * 0.28),
        width: headR * 0.36,
        height: headR * 0.18,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: head.translate(headR * 0.42, headR * 0.28),
        width: headR * 0.36,
        height: headR * 0.18,
      ),
      paint,
    );
  }

  void _brows(Canvas canvas, Offset head, double headR) {
    final paint = Paint()
      ..color = const Color(0xFF3A2C28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3, headR * 0.045)
      ..strokeCap = StrokeCap.round;
    final lift = switch (face) {
      SpeechFace.surprised => -headR * 0.12,
      SpeechFace.happy || SpeechFace.caring => -headR * 0.04,
      SpeechFace.sad => headR * 0.02,
      _ => 0.0,
    };
    final y = head.dy - headR * 0.28 + lift;
    if (face == SpeechFace.thinking) {
      _brow(canvas, paint, head.dx - headR * 0.38, y - headR * 0.06, headR, up: true);
      _brow(canvas, paint, head.dx + headR * 0.38, y + headR * 0.04, headR, up: false);
      return;
    }
    if (face == SpeechFace.sad) {
      _brow(canvas, paint, head.dx - headR * 0.36, y, headR, up: true, inner: true);
      _brow(canvas, paint, head.dx + headR * 0.36, y, headR, up: true, inner: true);
      return;
    }
    _brow(canvas, paint, head.dx - headR * 0.36, y, headR, up: face != SpeechFace.listening);
    _brow(canvas, paint, head.dx + headR * 0.36, y, headR, up: face != SpeechFace.listening);
  }

  void _brow(
    Canvas canvas,
    Paint paint,
    double x,
    double y,
    double headR, {
    required bool up,
    bool inner = false,
  }) {
    final path = Path();
    final dir = x < 0 ? -1 : 1;
    final rise = (up ? -1 : 1) * (inner ? dir : 1) * headR * 0.06;
    path.moveTo(x - headR * 0.22, y);
    path.quadraticBezierTo(x, y + rise, x + headR * 0.22, y - rise * 0.3);
    canvas.drawPath(path, paint);
  }

  void _eyes(Canvas canvas, Offset head, double headR) {
    final blink = !talking && t > 0.92;
    final look = face == SpeechFace.thinking ? Offset(-headR * 0.08, -headR * 0.06) : Offset.zero;
    final y = head.dy - headR * 0.02;
    if (blink && face != SpeechFace.surprised) {
      final paint = Paint()
        ..color = const Color(0xFF3A312C)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(head.translate(-headR * 0.46, y) + look, head.translate(-headR * 0.18, y) + look, paint);
      canvas.drawLine(head.translate(headR * 0.18, y) + look, head.translate(headR * 0.46, y) + look, paint);
      return;
    }
    if (face == SpeechFace.happy) {
      final paint = Paint()
        ..color = const Color(0xFF3A312C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(3, headR * 0.045)
        ..strokeCap = StrokeCap.round;
      for (final side in [-1.0, 1.0]) {
        final path = Path()
          ..moveTo(head.dx + side * headR * 0.18, y + headR * 0.04)
          ..quadraticBezierTo(
            head.dx + side * headR * 0.34,
            y - headR * 0.12,
            head.dx + side * headR * 0.5,
            y + headR * 0.04,
          );
        canvas.drawPath(path, paint);
      }
      return;
    }
    final wide = face == SpeechFace.surprised || face == SpeechFace.listening;
    final w = headR * (wide ? 0.34 : 0.28);
    final h = headR * (face == SpeechFace.surprised ? 0.40 : wide ? 0.30 : 0.22);
    final white = Paint()..color = Colors.white;
    final iris = Paint()..color = const Color(0xFF3E342C);
    for (final side in [-1.0, 1.0]) {
      final c = head.translate(side * headR * 0.34, y) + look;
      canvas.drawOval(Rect.fromCenter(center: c, width: w, height: h), white);
      canvas.drawCircle(c.translate(side * 1.5, 1), headR * (face == SpeechFace.surprised ? 0.09 : 0.07), iris);
      canvas.drawCircle(c.translate(side * 3, -1), headR * 0.025, Paint()..color = Colors.white);
    }
  }

  void _mouth(Canvas canvas, Offset head, double headR) {
    final y = head.dy + headR * 0.48;
    final open = talking ? (0.35 + 0.65 * math.sin(t * math.pi * 8).abs()) : 0.0;
    final lip = Paint()..color = const Color(0xFFC45B66);
    final line = Paint()
      ..color = const Color(0xFF8C3E48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3, headR * 0.04)
      ..strokeCap = StrokeCap.round;

    if (face == SpeechFace.surprised || (talking && face == SpeechFace.surprised)) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(head.dx, y),
          width: headR * 0.28,
          height: headR * (0.22 + open * 0.28),
        ),
        lip,
      );
      return;
    }
    if (face == SpeechFace.sad) {
      final path = Path()
        ..moveTo(head.dx - headR * 0.22, y + headR * 0.02)
        ..quadraticBezierTo(head.dx, y + headR * (0.16 - open * 0.05), head.dx + headR * 0.22, y + headR * 0.02);
      canvas.drawPath(path, line);
      if (talking) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(head.dx, y + headR * 0.08), width: headR * 0.16, height: headR * open * 0.18),
          lip,
        );
      }
      return;
    }
    if (face == SpeechFace.thinking && !talking) {
      canvas.drawLine(
        Offset(head.dx - headR * 0.08, y),
        Offset(head.dx + headR * 0.10, y),
        line,
      );
      return;
    }
    final smile = face == SpeechFace.happy || face == SpeechFace.caring || face == SpeechFace.calm || face == SpeechFace.listening;
    final path = Path()
      ..moveTo(head.dx - headR * 0.24, y)
      ..quadraticBezierTo(
        head.dx,
        y + headR * (smile ? 0.20 : 0.06),
        head.dx + headR * 0.24,
        y,
      );
    canvas.drawPath(path, line);
    if (talking || face == SpeechFace.speaking) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(head.dx, y + headR * 0.08),
          width: headR * (face == SpeechFace.happy ? 0.28 : 0.20),
          height: headR * (0.08 + open * 0.28),
        ),
        lip,
      );
    }
  }

  void _bangs(Canvas canvas, Offset head, double headR) {
    final path = Path()
      ..moveTo(head.dx - headR * 0.95, head.dy - headR * 0.15)
      ..quadraticBezierTo(
        head.dx - headR * 0.2,
        head.dy - headR * 1.25,
        head.dx + headR * 0.95,
        head.dy - headR * 0.15,
      )
      ..quadraticBezierTo(head.dx + headR * 0.2, head.dy - headR * 0.55, head.dx, head.dy - headR * 0.35)
      ..quadraticBezierTo(head.dx - headR * 0.45, head.dy - headR * 0.15, head.dx - headR * 0.95, head.dy - headR * 0.15)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF241C1B));
    if (face == SpeechFace.thinking) {
      final dot = Paint()..color = const Color(0xFFC5CDD8);
      final base = head.translate(headR * 1.15, -headR * 0.2);
      for (var i = 0; i < 3; i++) {
        final phase = (t + i * 0.2) % 1;
        canvas.drawCircle(base.translate(i * headR * 0.18, -math.sin(phase * math.pi) * 4), headR * 0.045, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PortraitPainter oldDelegate) {
    return oldDelegate.face != face || oldDelegate.t != t || oldDelegate.talking != talking;
  }
}
