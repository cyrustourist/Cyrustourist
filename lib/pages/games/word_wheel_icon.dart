import 'dart:math' as math;
import 'package:flutter/material.dart';

/// آیکون کارت «کلمه‌گردی» در صفحهٔ بازی‌ها:
/// چرخ حروفِ مسی با حاشیهٔ دندانه‌دار، ستارهٔ هشت‌پر، دکمهٔ طلایی جابجایی و حروف زرد (به جای 🔤).
class WordWheelIcon extends StatelessWidget {
  const WordWheelIcon({super.key, this.size = 66});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: size, height: size, child: const CustomPaint(painter: _WordWheelPainter()));
  }
}

class _WordWheelPainter extends CustomPainter {
  const _WordWheelPainter();

  static const Offset _c = Offset(50, 50);

  void _text(Canvas canvas, String s, Offset at, double fs, {String? family}) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: fs,
          fontWeight: FontWeight.w900,
          fontFamily: family,
          color: const Color(0xFFFFC93A),
          height: 1,
          shadows: const <Shadow>[
            Shadow(color: Color(0xFF7A3E00), offset: Offset(0, 1.6), blurRadius: 0),
            Shadow(color: Color(0x99FFC93A), blurRadius: 5),
          ],
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double k = size.width / 100;
    canvas.scale(k, k);

    // سایهٔ زیر چرخ
    canvas.drawCircle(const Offset(50, 53), 46, Paint()..color = const Color(0x55000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    // دندانه‌های لبه
    const int teeth = 28;
    for (int i = 0; i < teeth; i++) {
      final double a = 2 * math.pi * i / teeth;
      final Offset p = _c + Offset(math.cos(a), math.sin(a)) * 44.2;
      canvas.drawCircle(p, 5.2, Paint()..color = const Color(0xFF8B4A26));
      canvas.drawCircle(p, 5.2, Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = const Color(0xFFB5703F));
    }

    // حلقهٔ مسی
    final Rect ringBox = Rect.fromCircle(center: _c, radius: 41);
    canvas.drawCircle(
      _c,
      41,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xFFD08048), Color(0xFF9A5429), Color(0xFF7E4020)]).createShader(ringBox),
    );
    canvas.drawCircle(_c, 40.2, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0xFFE6B07E));

    // صفحهٔ داخلی تیره
    canvas.drawCircle(
      _c,
      36.5,
      Paint()
        ..shader = const RadialGradient(colors: <Color>[Color(0xFF7A3D1B), Color(0xFF5A2A12)], radius: 1).createShader(Rect.fromCircle(center: _c, radius: 36.5)),
    );

    // دایرهٔ خط‌چین
    final Paint dash = Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = const Color(0x77E0A878);
    const int dashes = 44;
    for (int i = 0; i < dashes; i++) {
      final double a0 = 2 * math.pi * i / dashes;
      canvas.drawArc(Rect.fromCircle(center: _c, radius: 33), a0, 2 * math.pi / dashes * .5, false, dash);
    }

    // ستارهٔ هشت‌پر
    final Path star = Path();
    for (int i = 0; i < 16; i++) {
      final double a = -math.pi / 2 + math.pi * i / 8;
      final double r = i.isEven ? 29 : 14.5;
      final Offset p = _c + Offset(math.cos(a), math.sin(a)) * r;
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = const Color(0x14FFFFFF));
    canvas.drawPath(star, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..strokeJoin = StrokeJoin.round..color = const Color(0x99D9A06A));

    // گلبرگ‌ها (هشت لنز دور مرکز)
    final Paint petal = Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = const Color(0x77D9A06A);
    for (int i = 0; i < 8; i++) {
      canvas.save();
      canvas.translate(_c.dx, _c.dy);
      canvas.rotate(math.pi * i / 4);
      canvas.drawOval(Rect.fromCenter(center: const Offset(0, -21), width: 8, height: 19), petal);
      canvas.restore();
    }

    // حلقهٔ مرکزی و دکمهٔ طلایی
    canvas.drawCircle(_c, 15.5, Paint()..color = const Color(0xFF4E2410));
    canvas.drawCircle(_c, 15.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x88C98B5A));
    final Rect btn = Rect.fromCircle(center: _c, radius: 10.5);
    canvas.drawCircle(const Offset(50, 51.4), 10.5, Paint()..color = const Color(0xFF8A5A14));
    canvas.drawCircle(
      _c,
      10.5,
      Paint()..shader = const RadialGradient(center: Alignment(-.35, -.4), radius: 1, colors: <Color>[Color(0xFFFFF0C4), Color(0xFFE9B35A), Color(0xFFC98A2E)]).createShader(btn),
    );
    // نماد جابجایی (shuffle)
    final TextPainter ic = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.shuffle.codePoint),
        style: TextStyle(fontSize: 12.5, fontFamily: Icons.shuffle.fontFamily, package: Icons.shuffle.fontPackage, color: const Color(0xFFFFFFFF), height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    ic.paint(canvas, _c - Offset(ic.width / 2, ic.height / 2));

    // حروف طلایی: م (بالا)، ا (پایین‌چپ)، ه (پایین‌راست)
    _text(canvas, 'م', const Offset(50, 21), 22);
    _text(canvas, 'ا', const Offset(26, 63), 22);
    _text(canvas, 'ه', const Offset(74, 63), 22);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
