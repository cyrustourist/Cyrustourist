import 'dart:math';

import 'package:flutter/material.dart';

import 'ludo_layouts.dart' show LudoLayout;

/// تختهٔ منچ «تخت‌جمشید»: چوب گردوی تیره، منبت طلایی، گل‌های هشت‌پر تخت‌جمشید و نشان CyrusTourist.
/// فقط ظاهر است؛ جای خانه‌ها و منطق بازی را همان [LudoLayout] تعیین می‌کند.

const Color kPrsGold = Color(0xffe3b25a);
const Color kPrsGoldDeep = Color(0xffa8741f);
const Color kPrsGoldLight = Color(0xfff6dc9a);
const Color kPrsWood = Color(0xff3a2216);
const Color kPrsWoodDark = Color(0xff1d1008);

Color _m(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

// ================================================================= چوب گردو

/// رگه‌های چوب گردوی تیره روی [r]. [seed] هر قطعه را کمی متفاوت می‌کند.
void persepWalnut(Canvas canvas, Rect r, double u, int seed, {bool dark = false}) {
  final top = dark ? const Color(0xff3a2314) : const Color(0xff5e3a25);
  final mid = dark ? const Color(0xff26160c) : const Color(0xff3f2617);
  final low = dark ? const Color(0xff160b05) : const Color(0xff27150b);
  canvas.drawRect(
    r,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[top, mid, low],
        stops: const <double>[0, 0.55, 1],
      ).createShader(r),
  );
  final rnd = Random(seed);
  for (var i = 0; i < 64; i++) {
    final y0 = r.top + rnd.nextDouble() * r.height;
    final amp = u * (0.12 + rnd.nextDouble() * 0.5);
    final freq = 1.2 + rnd.nextDouble() * 2.2;
    final ph = rnd.nextDouble() * pi * 2;
    final shade = rnd.nextInt(3);
    final path = Path()..moveTo(r.left, y0);
    for (var s = 1; s <= 24; s++) {
      final t = s / 24;
      path.lineTo(r.left + r.width * t, y0 + sin(t * pi * freq + ph) * amp + sin(t * pi * freq * 2.7 + ph) * amp * 0.25);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = u * (0.025 + rnd.nextDouble() * 0.06)
        ..strokeCap = StrokeCap.round
        ..color = shade == 0 ? const Color(0x22ffd29a) : (shade == 1 ? const Color(0x33000000) : const Color(0x18000000)),
    );
  }
  // گره‌های چوب (چند بیضی کوچک با حلقه)
  for (var i = 0; i < 5; i++) {
    final c = Offset(r.left + rnd.nextDouble() * r.width, r.top + rnd.nextDouble() * r.height);
    for (var j = 0; j < 3; j++) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: u * (0.5 + j * 0.34), height: u * (0.2 + j * 0.13)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.03
          ..color = const Color(0x1f000000),
      );
    }
  }
}

void _lattice(Canvas canvas, Rect r, double step, Color col, double w) {
  final p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..color = col;
  for (var d = -r.height; d < r.width; d += step) {
    canvas.drawLine(Offset(r.left + d, r.top), Offset(r.left + d + r.height, r.bottom), p);
    canvas.drawLine(Offset(r.left + d + r.height, r.top), Offset(r.left + d, r.bottom), p);
  }
}

// ================================================================= گل هشت‌پر تخت‌جمشید

Path _petal(double r0, double r1, double w) {
  final m = (r0 + r1) / 2;
  return Path()
    ..moveTo(r0, 0)
    ..quadraticBezierTo(m, w, r1, 0)
    ..quadraticBezierTo(m, -w, r0, 0)
    ..close();
}

/// گل معروف تخت‌جمشید: ۱۶ گلبرگ تیز بیرونی، ۸ گلبرگ گرد درونی و دکمهٔ مرکزی.
void persepRosette(Canvas canvas, Offset o, double r, {int alpha = 255, Color gold = kPrsGold, Color dark = kPrsWoodDark}) {
  if (r < 1) return;
  canvas.save();
  canvas.translate(o.dx, o.dy);
  final fillOuter = Paint()..color = gold.withAlpha((alpha * 0.9).round());
  final lineDark = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(0.6, r * 0.035)
    ..color = dark.withAlpha((alpha * 0.75).round());
  for (var i = 0; i < 16; i++) {
    final pt = _petal(r * 0.58, r, r * 0.13);
    canvas.drawPath(pt, fillOuter);
    canvas.drawPath(pt, lineDark);
    canvas.rotate(2 * pi / 16);
  }
  canvas.rotate(pi / 8);
  final fillInner = Paint()..color = _m(gold, Colors.white, 0.28).withAlpha(alpha);
  for (var i = 0; i < 8; i++) {
    final pt = _petal(r * 0.26, r * 0.72, r * 0.2);
    canvas.drawPath(pt, fillInner);
    canvas.drawPath(pt, lineDark);
    canvas.rotate(2 * pi / 8);
  }
  canvas.drawCircle(Offset.zero, r * 0.27, Paint()..color = dark.withAlpha(alpha));
  canvas.drawCircle(Offset.zero, r * 0.2, Paint()..color = gold.withAlpha(alpha));
  canvas.drawCircle(Offset.zero, r * 0.08, Paint()..color = dark.withAlpha(alpha));
  canvas.restore();
}

// ================================================================= قاب و صفحهٔ چوبی

/// قاب گردوی تیره، منبت طلایی و صفحهٔ صلیبی چوبی با شبکهٔ لوزی‌های منبت‌کاری شده.
void persepPaintBoard(Canvas canvas, Size size, LudoLayout L) {
  final ux = size.width / 15;
  final uy = size.height / 15;
  final full = Offset.zero & size;
  final rr = RRect.fromRectAndRadius(full, Radius.circular(ux * 0.6));

  // قاب
  canvas.save();
  canvas.clipRRect(rr);
  persepWalnut(canvas, full, ux, 11, dark: true);
  canvas.drawRect(
    full,
    Paint()
      ..shader = const RadialGradient(radius: 0.95, colors: <Color>[Color(0x00000000), Color(0x77000000)], stops: <double>[0.6, 1]).createShader(full),
  );
  canvas.restore();
  canvas.drawRRect(
    rr.deflate(ux * 0.05),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.1
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0x88ffe0b0), Color(0x00ffe0b0), Color(0xaa000000)],
        stops: <double>[0, 0.5, 1],
      ).createShader(full),
  );
  canvas.drawRRect(
    rr.deflate(ux * 0.2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.07
      ..color = kPrsGold,
  );
  canvas.drawRRect(
    rr.deflate(ux * 0.3),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.025
      ..color = kPrsGoldLight.withAlpha(150),
  );

  // صفحهٔ صلیبی
  final plate = Path.combine(
    PathOperation.union,
    Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH((7.5 - L.crossHalf) * ux, 6 * uy, 2 * L.crossHalf * ux, 3 * uy), Radius.circular(ux * 0.5))),
    Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(6 * ux, (7.5 - L.crossHalf) * uy, 3 * ux, 2 * L.crossHalf * uy), Radius.circular(ux * 0.5))),
  );
  canvas.drawPath(
    plate.shift(Offset(0, ux * 0.16)),
    Paint()
      ..color = const Color(0x99000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, ux * 0.22),
  );
  canvas.save();
  canvas.clipPath(plate);
  persepWalnut(canvas, plate.getBounds(), ux, 29);
  _lattice(canvas, plate.getBounds(), ux * 0.9, const Color(0x24e3b25a), ux * 0.035);
  // نور ملایم از بالا-چپ
  canvas.drawRect(
    full,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0x22ffffff), Color(0x00ffffff), Color(0x33000000)],
      ).createShader(full),
  );
  // پخ درونی لبه
  canvas.drawPath(
    plate,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.5
      ..color = const Color(0x55000000),
  );
  canvas.drawPath(
    plate,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.2
      ..color = kPrsGold,
  );
  canvas.drawPath(
    plate,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.36
      ..color = kPrsGoldDeep.withAlpha(60),
  );
  canvas.restore();
}

// ================================================================= مرکز: گل، نشان CyrusTourist

void _paintPin(Canvas canvas, Offset c, double s) {
  final pin = Path()
    ..moveTo(c.dx, c.dy + s * 0.62)
    ..cubicTo(c.dx - s * 0.62, c.dy + s * 0.05, c.dx - s * 0.5, c.dy - s * 0.62, c.dx, c.dy - s * 0.62)
    ..cubicTo(c.dx + s * 0.5, c.dy - s * 0.62, c.dx + s * 0.62, c.dy + s * 0.05, c.dx, c.dy + s * 0.62)
    ..close();
  canvas.drawPath(pin.shift(Offset(0, s * 0.06)), Paint()..color = const Color(0x66000000));
  canvas.drawPath(
    pin,
    Paint()
      ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xff4d9bff), Color(0xff0c3fb0), Color(0xff08256e)]).createShader(pin.getBounds()),
  );
  canvas.drawPath(
    pin,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(0.8, s * 0.05)
      ..color = kPrsGoldLight,
  );
  final ic = Offset(c.dx, c.dy - s * 0.17);
  canvas.drawCircle(
    ic,
    s * 0.3,
    Paint()..shader = const RadialGradient(colors: <Color>[Color(0xffb6f07a), Color(0xff3f9b2b)]).createShader(Rect.fromCircle(center: ic, radius: s * 0.3)),
  );
  final house = Path()
    ..moveTo(ic.dx - s * 0.2, ic.dy + s * 0.02)
    ..lineTo(ic.dx, ic.dy - s * 0.2)
    ..lineTo(ic.dx + s * 0.2, ic.dy + s * 0.02)
    ..lineTo(ic.dx + s * 0.14, ic.dy + s * 0.02)
    ..lineTo(ic.dx + s * 0.14, ic.dy + s * 0.2)
    ..lineTo(ic.dx - s * 0.14, ic.dy + s * 0.2)
    ..lineTo(ic.dx - s * 0.14, ic.dy + s * 0.02)
    ..close();
  canvas.drawPath(house, Paint()..color = Colors.white);
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(ic.dx, ic.dy + s * 0.12), width: s * 0.1, height: s * 0.16), Radius.circular(s * 0.05)),
    Paint()..color = const Color(0xff2f7a1f),
  );
}

/// مرکز تخته: چهار قطاع رنگی (جهت‌یابی)، گلبرگ‌های طلایی و مدال گردوی نشان CyrusTourist.
void persepPaintHub(Canvas canvas, Offset c, double u, int q, List<Color> seat) {
  final r = 1.45 * u;
  final hub = Rect.fromCircle(center: c, radius: r);
  canvas.drawCircle(
    c,
    r + 0.14 * u,
    Paint()
      ..color = const Color(0x88000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.14),
  );
  const starts = <double>[3 * pi / 4, -3 * pi / 4, -pi / 4, pi / 4];
  for (var k = 0; k < 4; k++) {
    final col = seat[k];
    canvas.drawArc(
      hub,
      starts[k] + q * pi / 2,
      pi / 2,
      true,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[_m(col, Colors.black, 0.4), col, _m(col, Colors.white, 0.25)],
          stops: const <double>[0.3, 0.68, 1],
        ).createShader(hub),
    );
    final a = starts[k] + q * pi / 2;
    canvas.drawLine(
      c + Offset(cos(a), sin(a)) * (0.9 * u),
      c + Offset(cos(a), sin(a)) * r,
      Paint()
        ..strokeWidth = u * 0.06
        ..color = const Color(0x77000000),
    );
  }
  // گلبرگ‌های طلایی دور قطاع‌ها
  canvas.save();
  canvas.translate(c.dx, c.dy);
  final pl = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = u * 0.04
    ..color = kPrsGoldLight.withAlpha(190);
  for (var i = 0; i < 16; i++) {
    canvas.drawPath(_petal(0.98 * u, 1.4 * u, 0.17 * u), pl);
    canvas.rotate(2 * pi / 16);
  }
  canvas.restore();
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.13
      ..color = kPrsGold,
  );
  canvas.drawCircle(
    c,
    r - 0.1 * u,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.03
      ..color = kPrsGoldDeep,
  );

  // مدال مرکزی
  final mr = 0.98 * u;
  final med = Rect.fromCircle(center: c, radius: mr);
  canvas.drawCircle(c + Offset(0, u * 0.06), mr, Paint()..color = const Color(0x88000000));
  canvas.drawCircle(
    c,
    mr,
    Paint()..shader = const RadialGradient(center: Alignment(-0.3, -0.4), colors: <Color>[Color(0xff5e3a25), Color(0xff2a170c), Color(0xff150a04)], stops: <double>[0, 0.6, 1]).createShader(med),
  );
  canvas.drawCircle(
    c,
    mr,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.09
      ..shader = const SweepGradient(colors: <Color>[kPrsGoldLight, kPrsGoldDeep, kPrsGoldLight, kPrsGoldDeep, kPrsGoldLight]).createShader(med),
  );
  canvas.drawCircle(
    c,
    mr - 0.13 * u,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.025
      ..color = kPrsGold.withAlpha(170),
  );
  _paintPin(canvas, c + Offset(0, -0.13 * u), 0.8 * u);
  final tp = TextPainter(
    text: TextSpan(
      text: 'CYRUS',
      style: TextStyle(color: kPrsGoldLight, fontSize: u * 0.27, fontWeight: FontWeight.w900, letterSpacing: u * 0.05),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy + 0.42 * u));
}

// ================================================================= خانهٔ شروع هر بازیکن

/// خانهٔ شروع: چوب گردو با قاب مینای رنگیِ بازیکن، شبکهٔ لوزی و گل بزرگ کم‌رنگ پشت عکس و مهره‌ها.
void persepPaintYard(Canvas canvas, RRect rr, Color c, double u, double k) {
  canvas.save();
  canvas.clipRRect(rr);
  persepWalnut(canvas, rr.outerRect, u, c.toARGB32() & 0xffff, dark: true);
  final inner = rr.deflate(u * 0.7 * k);
  canvas.drawRRect(
    inner,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[c.withAlpha(125), c.withAlpha(60), const Color(0x66000000)],
      ).createShader(inner.outerRect),
  );
  canvas.save();
  canvas.clipRRect(inner);
  _lattice(canvas, inner.outerRect, u * 0.85 * k, kPrsGold.withAlpha(34), u * 0.03);
  persepRosette(canvas, inner.outerRect.center, 2.35 * u * k, alpha: 60);
  canvas.restore();
  canvas.restore();

  // قاب مینای رنگی
  canvas.drawRRect(
    rr.deflate(u * 0.34 * k),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.42 * k
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[_m(c, Colors.white, 0.35), c, _m(c, Colors.black, 0.4)],
        stops: const <double>[0, 0.5, 1],
      ).createShader(rr.outerRect),
  );
  canvas.drawRRect(
    rr.deflate(u * 0.12 * k),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.07
      ..color = kPrsGold,
  );
  canvas.drawRRect(
    rr.deflate(u * 0.57 * k),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.05
      ..color = kPrsGoldLight.withAlpha(200),
  );
  // بازتاب نور بالای خانه
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(rr.left + 0.6 * u * k, rr.top + 0.5 * u * k, rr.width - 1.2 * u * k, rr.height * 0.18), Radius.circular(u * 0.5)),
    Paint()..color = Colors.white.withAlpha(22),
  );
}

// ================================================================= تخته‌های کوچک و نام بازیکن

/// پس‌زمینهٔ تختهٔ نام بازیکن (چوب گردو و قاب طلایی).
BoxDecoration persepNameDecoration(double u) {
  return BoxDecoration(
    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff5e3a25), Color(0xff2a170c)]),
    borderRadius: BorderRadius.circular(u * 0.34),
    border: Border.all(color: kPrsGold, width: 1.6),
    boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x99000000), blurRadius: 5, offset: Offset(0, 2))],
  );
}
