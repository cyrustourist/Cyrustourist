import 'dart:math' as math;

import 'package:flutter/material.dart';

/// سکه‌ی سه‌بعدی بیت‌کوین برای کلید «بازی و سرگرمی»: لبه‌ی ضخیم، سطح براق، حرف ₿ برجسته،
/// و هر چند ثانیه یک‌بار یک چرخش کوتاه دور محور عمودی. فقط با CustomPainter کشیده می‌شود (بدون تصویر و فونت اضافه).
class BitcoinCoin3D extends StatefulWidget {
  const BitcoinCoin3D({super.key, this.size = 38, this.spin = true});

  final double size;
  final bool spin;

  @override
  State<BitcoinCoin3D> createState() => _BitcoinCoin3DState();
}

class _BitcoinCoin3DState extends State<BitcoinCoin3D> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200));

  @override
  void initState() {
    super.initState();
    if (widget.spin) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            // ۷۸٪ زمان رو به روست؛ در ۲۲٪ باقی‌مانده یک دور کامل می‌چرخد
            final t = _c.value;
            final angle = t < 0.78 ? 0.0 : (t - 0.78) / 0.22 * 2 * math.pi;
            return CustomPaint(painter: _CoinPainter(angle));
          },
        ),
      ),
    );
  }
}

class _CoinPainter extends CustomPainter {
  _CoinPainter(this.angle);
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 * 0.92;
    final c = Offset(size.width / 2, size.height / 2);
    var sx = math.cos(angle);
    final side = sx >= 0 ? 1.0 : -1.0;
    sx = sx.abs().clamp(0.05, 1.0).toDouble();
    final edgeShift = (1 - sx) * r * 0.16 * side; // ضخامت لبه هنگام چرخش

    // سایه‌ی زیر سکه
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, r * 0.95), width: r * 1.5 * sx, height: r * 0.22),
      Paint()..color = const Color(0x55000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(sx, 1);

    // لبه‌ی ضخیم (پشت سکه)
    final edge = Paint()..color = const Color(0xff8a4b00);
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(Offset(-edgeShift / sx * i / 4, 0), r, edge);
    }

    // حلقه‌ی بیرونی (فلز براق)
    final rim = Paint()
      ..shader = SweepGradient(
        colors: const <Color>[Color(0xffffe9a8), Color(0xfff7931a), Color(0xff9a5200), Color(0xfff7b84a), Color(0xffffe9a8)],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
    canvas.drawCircle(Offset.zero, r, rim);

    // صفحه‌ی اصلی با نور از بالا و چپ
    final face = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.35, -0.45),
        radius: 1.0,
        colors: <Color>[Color(0xffffd36a), Color(0xfff7931a), Color(0xffc86a00)],
        stops: <double>[0.0, 0.6, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r * 0.82));
    canvas.drawCircle(Offset.zero, r * 0.82, face);

    // لبه‌ی فرورفته‌ی داخلی: سایه از بالا، نور از پایین
    final ringR = r * 0.82;
    canvas.drawCircle(Offset.zero, ringR, Paint()..style = PaintingStyle.stroke..strokeWidth = r * 0.07..color = const Color(0x66623300));
    canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: ringR), math.pi * 0.15, math.pi * 0.7, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = r * 0.05..color = const Color(0x88ffe7a0));

    // حرف B با دو خط عمودی (نماد ₿) برجسته؛ بدون وابستگی به فونت دستگاه
    _glyph(canvas, r, Offset(r * 0.03, r * 0.05), const Color(0xff6b3600));
    _glyph(canvas, r, Offset.zero, const Color(0xffffffff));

    // برق (گلاس) بالای سکه
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)));
    final gloss = Path()
      ..moveTo(-r, -r * 0.1)
      ..quadraticBezierTo(-r * 0.1, -r * 0.55, r, -r * 0.62)
      ..lineTo(r, -r)
      ..lineTo(-r, -r)
      ..close();
    canvas.drawPath(
      gloss,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0x66ffffff), Color(0x00ffffff)])
            .createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.restore();

    canvas.restore();
  }

  void _glyph(Canvas canvas, double r, Offset o, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: 'B', style: TextStyle(color: color, fontSize: r * 1.15, fontWeight: FontWeight.w900, height: 1.0)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2) + o);
    final bar = Paint()..color = color..strokeWidth = r * 0.085..strokeCap = StrokeCap.round;
    final x1 = -r * 0.14, x2 = r * 0.12;
    for (final x in <double>[x1, x2]) {
      canvas.drawLine(Offset(x, -r * 0.62) + o, Offset(x, -r * 0.46) + o, bar);
      canvas.drawLine(Offset(x, r * 0.46) + o, Offset(x, r * 0.62) + o, bar);
    }
  }

  @override
  bool shouldRepaint(covariant _CoinPainter o) => o.angle != angle;
}
