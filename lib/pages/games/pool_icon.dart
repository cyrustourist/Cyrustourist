import 'package:flutter/material.dart';

/// آیکون کارت «بیلیارد سایروس» در صفحهٔ بازی‌ها:
/// مثلث توپ‌های قرمز + ردیف توپ‌های رنگی اسنوکر + توپ سفید (به جای 🎱 مشکی).
class PoolIcon extends StatelessWidget {
  const PoolIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(width: 76, height: 48, child: CustomPaint(painter: _PoolIconPainter()));
  }
}

class _PoolIconPainter extends CustomPainter {
  const _PoolIconPainter();

  // x، y، شعاع، رنگ (در بوم ۷۶×۴۸)
  static const List<List<Object>> _balls = <List<Object>>[
    <Object>[58.0, 8.0, 4.6, Color(0xFFD62A2A)],
    <Object>[53.2, 16.3, 4.6, Color(0xFFD62A2A)],
    <Object>[62.8, 16.3, 4.6, Color(0xFFD62A2A)],
    <Object>[48.4, 24.6, 4.6, Color(0xFFD62A2A)],
    <Object>[58.0, 24.6, 4.6, Color(0xFFD62A2A)],
    <Object>[67.6, 24.6, 4.6, Color(0xFFD62A2A)],
    <Object>[7.0, 8.0, 6.0, Color(0xFF141414)], // مشکی
    <Object>[14.0, 18.5, 6.0, Color(0xFFFF8FB5)], // صورتی
    <Object>[22.5, 27.0, 6.0, Color(0xFF1B6FD0)], // آبی
    <Object>[32.5, 33.0, 6.0, Color(0xFF7A4A1C)], // قهوه‌ای
    <Object>[43.5, 37.0, 6.0, Color(0xFF1A8A3A)], // سبز
    <Object>[55.5, 39.5, 6.0, Color(0xFFF2D21B)], // زرد
    <Object>[67.0, 36.0, 6.5, Color(0xFFF6F6F0)], // سفید
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final double k = size.width / 76;
    canvas.scale(k, k);
    for (final List<Object> b in _balls) {
      final double x = b[0] as double, y = b[1] as double, r = b[2] as double;
      final Color c = b[3] as Color;
      canvas.drawOval(Rect.fromCenter(center: Offset(x + 1, y + r * .8), width: r * 1.9, height: r * .9), Paint()..color = const Color(0x59000000));
      final Rect box = Rect.fromCircle(center: Offset(x, y), radius: r);
      canvas.drawCircle(Offset(x, y), r, Paint()..color = c);
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.35, -.4),
            radius: .75,
            colors: <Color>[Color(0xBFFFFFFF), Color(0x00FFFFFF), Color(0x73000000)],
            stops: <double>[0, .35, 1],
          ).createShader(box),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
