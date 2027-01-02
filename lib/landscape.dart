import 'settings.dart' show dark;
import 'dart:math' as math;
import 'package:flutter/material.dart';

// 统一的磁盘插图，主视图和目录概览共用同一比例。
class Landscape extends CustomPainter {
  final bool centered;
  const Landscape({this.centered = false});
  @override
  void paint(Canvas c, Size s) {
    final rect = Offset.zero & s;
    final brush = Paint();
    if (!centered) {
      c.drawRect(
          rect,
          brush
            ..shader = LinearGradient(
                    colors: dark
                        ? const [
                            Color(0xff20293f),
                            Color(0xff253256),
                            Color(0xff283c69)
                          ]
                        : const [
                            Color(0xfff2f6ff),
                            Color(0xffe2eeff),
                            Color(0xffd3e7ff)
                          ])
                .createShader(rect));
    }
    c.save();
    final scale = centered ? 0.88 : math.min(s.width / 715, s.height / 235);
    c.translate(centered ? s.width / 2 : s.width - 162 * scale, s.height * .48);
    c.scale(scale);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withAlpha(183);
    if (centered) stroke.color = const Color(0xffd4e4ff);
    for (final r in centered ? [99.0, 114.0] : [105.0, 145.0, 188.0]) {
      c.drawCircle(Offset.zero, r, stroke);
    }
    stroke.color = Colors.white;
    final shadow = Paint()
      ..color = const Color(0x554378ea)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    c.drawOval(
        Rect.fromCenter(center: const Offset(0, 71), width: 162, height: 30),
        shadow);
    for (int n = 2; n >= 0; n--) {
      final y = n * 34.0 - 50;
      final top = Rect.fromCenter(center: Offset(0, y), width: 170, height: 57);
      final wall = Path()
        ..moveTo(-85, y)
        ..lineTo(-85, y + 24)
        ..arcTo(top.shift(const Offset(0, 24)), math.pi, -math.pi, false)
        ..lineTo(85, y)
        ..close();
      c.drawPath(
          wall,
          brush
            ..shader = LinearGradient(
                    colors: n == 0
                        ? const [
                            Color(0xffbddaff),
                            Color(0xfff4fcff),
                            Color(0xff86b6ff)
                          ]
                        : const [
                            Color(0xff3b72ed),
                            Color(0xff72b7ff),
                            Color(0xff2052d7)
                          ])
                .createShader(top));
      c.drawOval(
          top,
          brush
            ..shader = LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: n == 0
                        ? const [Colors.white, Color(0xffcee4ff)]
                        : const [Color(0xff76baff), Color(0xff4069ed)])
                .createShader(top));
      c.drawOval(top, stroke);
      for (int i = 0; i < 3; i++) {
        c.drawCircle(Offset(41 + i * 9, y + 37 - i * 2.1), 2.4,
            Paint()..color = n == 0 ? const Color(0xff4674ea) : Colors.white);
      }
    }
    void star(double x, double y, double r, Color color) {
      c.drawPath(
          Path()
            ..moveTo(x, y - r)
            ..quadraticBezierTo(x, y, x + r * .8, y)
            ..quadraticBezierTo(x, y, x, y + r)
            ..quadraticBezierTo(x, y, x - r * .8, y)
            ..quadraticBezierTo(x, y, x, y - r),
          Paint()..color = color);
    }

    star(-100, -55, 19, Colors.white);
    star(87, -68, 15, const Color(0xff538bff));
    star(102, 34, 22, Colors.white);
    star(-6, -51, 17, const Color(0xff4a83fa));
    star(12, -61, 7, const Color(0xff4a83fa));
    c.restore();
  }

  @override
  bool shouldRepaint(Landscape old) => old.centered != centered;
}
