import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'dice_games.dart' show sharedDieSkin;
import 'dice_skins.dart';
import 'game_api.dart';
import 'game_fx.dart';
import 'game_sound_sheet.dart';
import 'game_texts.dart';

/// «تاس» — ابزار مستقل برای استفاده کنار بازی‌های دیگر (منچ، مار و پله، تخته و ...).
/// انتخاب ۱، ۲ یا ۳ تاس، تاس سه‌بعدی واقعی (بدون فایل و بدون اینترنت)،
/// تنظیم مدل، رنگ، شکل نقطه‌ها و صدا. صفحهٔ تاس‌اندازی با نسبت ۹:۱۶ و تاس‌های درشت.
class DiceRollerPage extends StatefulWidget {
  const DiceRollerPage({super.key});

  @override
  State<DiceRollerPage> createState() => _DiceRollerPageState();
}

// ============================================================ ریاضی سه‌بعدی (بدون بستهٔ اضافه)

class _V {
  const _V(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  _V operator +(_V o) => _V(x + o.x, y + o.y, z + o.z);
  _V operator *(double s) => _V(x * s, y * s, z * s);
  double dot(_V o) => x * o.x + y * o.y + z * o.z;
  _V unit() {
    final l = math.sqrt(dot(this));
    return l == 0 ? this : _V(x / l, y / l, z / l);
  }
}

/// ماتریس چرخش ۳×۳ (سطری)
class _M {
  const _M(this.a);
  final List<double> a;

  static const _M ident = _M(<double>[1, 0, 0, 0, 1, 0, 0, 0, 1]);

  _M operator *(_M o) {
    final r = List<double>.filled(9, 0);
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        var s = 0.0;
        for (var k = 0; k < 3; k++) {
          s += a[i * 3 + k] * o.a[k * 3 + j];
        }
        r[i * 3 + j] = s;
      }
    }
    return _M(r);
  }

  _V apply(_V v) => _V(
        a[0] * v.x + a[1] * v.y + a[2] * v.z,
        a[3] * v.x + a[4] * v.y + a[5] * v.z,
        a[6] * v.x + a[7] * v.y + a[8] * v.z,
      );

  static _M rx(double t) {
    final c = math.cos(t);
    final s = math.sin(t);
    return _M(<double>[1, 0, 0, 0, c, -s, 0, s, c]);
  }

  static _M ry(double t) {
    final c = math.cos(t);
    final s = math.sin(t);
    return _M(<double>[c, 0, s, 0, 1, 0, -s, 0, c]);
  }

  static _M rz(double t) {
    final c = math.cos(t);
    final s = math.sin(t);
    return _M(<double>[c, -s, 0, s, c, 0, 0, 0, 1]);
  }

  /// چرخش دور محور دلخواه (رودریگز)
  static _M axis(_V k, double t) {
    final c = math.cos(t);
    final s = math.sin(t);
    final d = 1 - c;
    return _M(<double>[
      c + k.x * k.x * d,
      k.x * k.y * d - k.z * s,
      k.x * k.z * d + k.y * s,
      k.y * k.x * d + k.z * s,
      c + k.y * k.y * d,
      k.y * k.z * d - k.x * s,
      k.z * k.x * d - k.y * s,
      k.z * k.y * d + k.x * s,
      c + k.z * k.z * d,
    ]);
  }
}

/// وجه مکعب: عدد، بردار عمود، و دو محور رسم (u به راست، v به بالا وقتی از بیرون نگاه می‌کنیم)
class _Face {
  const _Face(this.value, this.n, this.tu, this.tv);
  final int value;
  final _V n;
  final _V tu;
  final _V tv;
}

// مجموع وجه‌های روبه‌رو همیشه ۷ است (۱↔۶، ۲↔۵، ۳↔۴)
const List<_Face> _faces = <_Face>[
  _Face(1, _V(0, 0, 1), _V(1, 0, 0), _V(0, 1, 0)),
  _Face(6, _V(0, 0, -1), _V(-1, 0, 0), _V(0, 1, 0)),
  _Face(2, _V(0, 1, 0), _V(1, 0, 0), _V(0, 0, -1)),
  _Face(5, _V(0, -1, 0), _V(1, 0, 0), _V(0, 0, 1)),
  _Face(3, _V(1, 0, 0), _V(0, 0, -1), _V(0, 1, 0)),
  _Face(4, _V(-1, 0, 0), _V(0, 0, 1), _V(0, 1, 0)),
];

/// چرخشی که وجه عدد [v] را به سمت بالا می‌آورد
_M _rtop(int v) {
  switch (v) {
    case 1:
      return _M.rx(-math.pi / 2);
    case 6:
      return _M.rx(math.pi / 2);
    case 3:
      return _M.rz(math.pi / 2);
    case 4:
      return _M.rz(-math.pi / 2);
    case 5:
      return _M.rx(math.pi);
    default:
      return _M.ident;
  }
}

const double _camD = 7.0; // فاصلهٔ دوربین (پرسپکتیو)
const double _tilt = 0.9; // زاویهٔ نگاه از بالا (رادیان)
final _V _lightDir = const _V(-0.35, 0.45, 0.82).unit();

// ============================================================ ظاهر تاس

class _Look {
  const _Look({required this.style, required this.pipShape, required this.color, this.pipColor});
  final DiceStyle style;
  final PipShape pipShape;
  final Color color;
  final Color? pipColor;

  _Look copy({DiceStyle? style, PipShape? pipShape, Color? color, Color? pipColor, bool autoPip = false}) => _Look(
        style: style ?? this.style,
        pipShape: pipShape ?? this.pipShape,
        color: color ?? this.color,
        pipColor: autoPip ? null : (pipColor ?? this.pipColor),
      );
}

/// رنگ‌های نهایی هر مدل
class _Mat {
  const _Mat(this.style, this.pipShape, this.body, this.body2, this.edge, this.pip, this.glow);
  final DiceStyle style;
  final PipShape pipShape;
  final Color body;
  final Color body2;
  final Color edge;
  final Color pip;
  final bool glow;
}

Color _dark(Color c, double t) => Color.lerp(c, const Color(0xff000000), t)!;
Color _light(Color c, double t) => Color.lerp(c, const Color(0xffffffff), t)!;

int _c8(double v) {
  final r = (v * 255).round();
  return r < 0 ? 0 : (r > 255 ? 255 : r);
}

Color _shade(Color c, double f) {
  if (f >= 1) return Color.lerp(c, Colors.white, math.min(1.0, f - 1))!;
  return Color.fromARGB(_c8(c.a), _c8(c.r * f), _c8(c.g * f), _c8(c.b * f));
}

_Mat _resolve(_Look l) {
  final c = l.color;
  final isDark = c.computeLuminance() < 0.45;
  final autoPip = isDark ? const Color(0xfffdfdfd) : const Color(0xff1b1b1b);
  final pip = l.pipColor ?? autoPip;
  switch (l.style) {
    case DiceStyle.classic:
      return _Mat(l.style, l.pipShape, c, _dark(c, 0.10), _dark(c, 0.30), pip, false);
    case DiceStyle.glossy:
      return _Mat(l.style, l.pipShape, _light(c, 0.12), _dark(c, 0.32), _dark(c, 0.50), pip, false);
    case DiceStyle.glass:
      return _Mat(l.style, l.pipShape, c.withAlpha(0x70), _light(c, 0.3).withAlpha(0x38), Colors.white.withAlpha(0xe0), l.pipColor ?? _dark(c, 0.45), false);
    case DiceStyle.wood:
      return _Mat(l.style, l.pipShape, c, _dark(c, 0.35), _dark(c, 0.60), pip, false);
    case DiceStyle.gem:
      return _Mat(l.style, l.pipShape, _light(c, 0.2), _dark(c, 0.35), _dark(c, 0.55), l.pipColor ?? (isDark ? const Color(0xffffe27a) : autoPip), false);
    case DiceStyle.neon:
      return _Mat(l.style, l.pipShape, _dark(c, 0.88), _dark(c, 0.94), c, l.pipColor ?? _light(c, 0.35), true);
  }
}

List<List<double>> _pipUv(int v) {
  const a = 0.5;
  switch (v) {
    case 1:
      return <List<double>>[
        <double>[0, 0]
      ];
    case 2:
      return <List<double>>[
        <double>[-a, a],
        <double>[a, -a],
      ];
    case 3:
      return <List<double>>[
        <double>[-a, a],
        <double>[0, 0],
        <double>[a, -a],
      ];
    case 4:
      return <List<double>>[
        <double>[-a, a],
        <double>[a, a],
        <double>[-a, -a],
        <double>[a, -a],
      ];
    case 5:
      return <List<double>>[
        <double>[-a, a],
        <double>[a, a],
        <double>[0, 0],
        <double>[-a, -a],
        <double>[a, -a],
      ];
    default:
      return <List<double>>[
        <double>[-a, a],
        <double>[a, a],
        <double>[-a, 0],
        <double>[a, 0],
        <double>[-a, -a],
        <double>[a, -a],
      ];
  }
}

int _sheenAlpha(DiceStyle s) {
  switch (s) {
    case DiceStyle.glossy:
      return 120;
    case DiceStyle.glass:
      return 95;
    case DiceStyle.classic:
      return 34;
    case DiceStyle.gem:
      return 44;
    case DiceStyle.wood:
    case DiceStyle.neon:
      return 0;
  }
}

// ============================================================ رسم یک تاس سه‌بعدی

/// [c] مرکز تاس روی صفحه، [k] نیم‌اندازهٔ مکعب به پیکسل، [rot] چرخش کامل (با دوربین)،
/// [hop] پرش (۰ تا ۱) برای سایه و ارتفاع.
void _drawDie(Canvas canvas, Offset c, double k, _M rot, double hop, _Mat m) {
  final hopPx = hop * k * 1.7;

  // سایهٔ روی میز
  final sc = Offset(c.dx, c.dy + k * math.cos(_tilt) * 1.05 + k * 0.12);
  final sw = k * 2.5 * (1 - hop * 0.22);
  final sh = k * 1.25 * (1 - hop * 0.22);
  canvas.drawOval(
    Rect.fromCenter(center: sc, width: sw, height: sh),
    Paint()
      ..color = Colors.black.withAlpha((105 * (1 - hop * 0.55)).round())
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, k * 0.24),
  );

  Offset proj(_V p) {
    final q = rot.apply(p);
    final s = _camD / (_camD - q.z);
    return Offset(c.dx + q.x * k * s, c.dy - q.y * k * s - hopPx);
  }

  Offset fp(_Face f, double u, double v) => proj(f.n + f.tu * u + f.tv * v);

  /// مستطیل گوشه‌گرد روی وجه (در فضای u,v) که با پرسپکتیو واقعی نقطه‌به‌نقطه تصویر می‌شود
  Path rr(_Face f, double cu, double cv, double half, double rad) {
    final p = Path();
    var first = true;
    const seg = 7;
    const cs = <List<double>>[
      <double>[1, 1, 0],
      <double>[-1, 1, 90],
      <double>[-1, -1, 180],
      <double>[1, -1, 270],
    ];
    for (final cc in cs) {
      final ou = cu + cc[0] * (half - rad);
      final ov = cv + cc[1] * (half - rad);
      for (var i = 0; i <= seg; i++) {
        final a = (cc[2] + 90 * i / seg) * math.pi / 180;
        final o = fp(f, ou + rad * math.cos(a), ov + rad * math.sin(a));
        if (first) {
          p.moveTo(o.dx, o.dy);
          first = false;
        } else {
          p.lineTo(o.dx, o.dy);
        }
      }
    }
    p.close();
    return p;
  }

  Path poly(_Face f, List<List<double>> pts) {
    final p = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = fp(f, pts[i][0], pts[i][1]);
      if (i == 0) {
        p.moveTo(o.dx, o.dy);
      } else {
        p.lineTo(o.dx, o.dy);
      }
    }
    p.close();
    return p;
  }

  Path circle(_Face f, double cu, double cv, double r) {
    final p = Path();
    const n = 22;
    for (var i = 0; i < n; i++) {
      final a = 2 * math.pi * i / n;
      final o = fp(f, cu + r * math.cos(a), cv + r * math.sin(a));
      if (i == 0) {
        p.moveTo(o.dx, o.dy);
      } else {
        p.lineTo(o.dx, o.dy);
      }
    }
    p.close();
    return p;
  }

  final glass = m.style == DiceStyle.glass;
  final nvs = <int, _V>{};
  for (final f in _faces) {
    nvs[f.value] = rot.apply(f.n);
  }
  double nzOf(_Face f) => nvs[f.value]!.z;
  bool front(_Face f) => nzOf(f) > 1 / _camD;
  double shadeOf(_Face f) {
    final d = nvs[f.value]!.dot(_lightDir);
    return 0.5 + 0.5 * (d > 0 ? d : 0);
  }

  final draw = <_Face>[];
  for (final f in _faces) {
    if (glass || front(f)) draw.add(f);
  }
  draw.sort((a, b) => nzOf(a).compareTo(nzOf(b)));

  // لبهٔ گرد و پرکردن گوشه‌ها
  if (!glass) {
    for (final f in draw) {
      final q = rr(f, 0, 0, 0.93, 0.12);
      final ec = _shade(m.edge, shadeOf(f));
      canvas.drawPath(q, Paint()..color = ec);
      canvas.drawPath(
        q,
        Paint()
          ..color = ec
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.16
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  for (final f in draw) {
    final back = !front(f);
    final s = back ? 0.7 : shadeOf(f);
    final flat = rr(f, 0, 0, 0.84, 0.2);
    final pA = fp(f, -0.84, 0.84);
    final pB = fp(f, 0.84, -0.84);
    canvas.drawPath(
      flat,
      Paint()..shader = ui.Gradient.linear(pA, pB, <Color>[_shade(m.body, s), _shade(m.body2, s)]),
    );

    canvas.save();
    canvas.clipPath(flat);

    if (m.style == DiceStyle.wood) {
      final gp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = k * 0.03
        ..color = Colors.black.withAlpha(46);
      for (var i = 0; i < 9; i++) {
        final base = -0.8 + i * 0.2;
        final path = Path();
        for (var j = 0; j <= 12; j++) {
          final u = -0.9 + j * 0.15;
          final v = base + 0.05 * math.sin(u * 4 + i * 1.9 + f.value);
          final o = fp(f, u, v);
          if (j == 0) {
            path.moveTo(o.dx, o.dy);
          } else {
            path.lineTo(o.dx, o.dy);
          }
        }
        canvas.drawPath(path, gp);
      }
    } else if (m.style == DiceStyle.gem) {
      final cc = fp(f, 0, 0);
      final pts = <Offset>[fp(f, -0.84, 0.84), fp(f, 0.84, 0.84), fp(f, 0.84, -0.84), fp(f, -0.84, -0.84)];
      final cols = <Color>[Colors.white.withAlpha(52), Colors.black.withAlpha(34), Colors.black.withAlpha(66), Colors.white.withAlpha(18)];
      for (var i = 0; i < 4; i++) {
        final tri = Path()
          ..moveTo(cc.dx, cc.dy)
          ..lineTo(pts[i].dx, pts[i].dy)
          ..lineTo(pts[(i + 1) % 4].dx, pts[(i + 1) % 4].dy)
          ..close();
        canvas.drawPath(tri, Paint()..color = cols[i]);
        canvas.drawLine(cc, pts[i], Paint()
          ..color = Colors.white.withAlpha(60)
          ..strokeWidth = k * 0.014);
      }
    }

    final sa = back ? 0 : _sheenAlpha(m.style);
    if (sa > 0) {
      canvas.drawPath(
        flat,
        Paint()..shader = ui.Gradient.linear(fp(f, -0.84, 0.84), fp(f, 0.2, -0.3), <Color>[Colors.white.withAlpha(sa), Colors.white.withAlpha(0)]),
      );
    }
    canvas.restore();

    // حاشیهٔ نور
    if (m.style == DiceStyle.neon) {
      canvas.drawPath(
        flat,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.12
          ..color = m.edge.withAlpha(150)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, k * 0.12),
      );
      canvas.drawPath(
        flat,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.04
          ..color = m.edge,
      );
    } else if (glass) {
      canvas.drawPath(
        rr(f, 0, 0, 1.0, 0.16),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.03
          ..color = m.edge.withAlpha(back ? 70 : 200),
      );
    } else {
      canvas.drawPath(
        flat,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.02
          ..color = Colors.white.withAlpha((52 * s).round()),
      );
    }

    // نقطه‌ها
    final r = f.value == 1 ? 0.24 : 0.17;
    final pipBase = _shade(m.pip, 0.72 + 0.28 * s);
    final pipCol = back ? pipBase.withAlpha(110) : pipBase;
    for (final uv in _pipUv(f.value)) {
      final cu = uv[0];
      final cv = uv[1];
      Path path;
      var stroke = false;
      switch (m.pipShape) {
        case PipShape.ring:
          path = circle(f, cu, cv, r * 0.82);
          stroke = true;
          break;
        case PipShape.square:
          path = rr(f, cu, cv, r * 0.92, r * 0.3);
          break;
        case PipShape.diamond:
          path = poly(f, <List<double>>[
            <double>[cu, cv + r * 1.2],
            <double>[cu + r * 1.2, cv],
            <double>[cu, cv - r * 1.2],
            <double>[cu - r * 1.2, cv],
          ]);
          break;
        case PipShape.circle:
          path = circle(f, cu, cv, r);
          break;
      }
      final b = path.getBounds();
      if (m.glow && !back) {
        canvas.drawPath(
          path,
          Paint()
            ..color = m.pip.withAlpha(170)
            ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = b.width * 0.32
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, b.width * 0.45),
        );
      }
      if (!back && m.style != DiceStyle.neon) {
        // سایهٔ فرورفتگی
        canvas.drawPath(
          path.shift(Offset(-b.width * 0.07, -b.height * 0.07)),
          Paint()
            ..color = Colors.black.withAlpha(48)
            ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = b.width * 0.32,
        );
      }
      final paint = Paint();
      if (stroke) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = b.width * 0.32
          ..color = pipCol;
      } else {
        paint.shader = ui.Gradient.radial(
          b.center + Offset(-b.width * 0.16, -b.height * 0.16),
          b.longestSide * 0.75,
          <Color>[_light(pipCol, 0.28), pipCol],
        );
      }
      canvas.drawPath(path, paint);
    }
  }
}

// ============================================================ بوم تاس‌اندازی

class _Roll {
  _Roll(this.value, this.axis, this.turns, this.yaw, this.phase, this.delay);
  final int value;
  final _V axis;
  final double turns;
  final double yaw;
  final double phase;
  final double delay;
}

List<Offset> _centers(int count) {
  switch (count) {
    case 2:
      return const <Offset>[Offset(0.46, 0.29), Offset(0.54, 0.71)];
    case 3:
      return const <Offset>[Offset(0.43, 0.18), Offset(0.57, 0.5), Offset(0.43, 0.82)];
    default:
      return const <Offset>[Offset(0.5, 0.5)];
  }
}

double _kFor(int count, Size s) {
  switch (count) {
    case 2:
      return math.min(s.width * 0.235, s.height * 0.135);
    case 3:
      return math.min(s.width * 0.195, s.height * 0.108);
    default:
      return math.min(s.width * 0.30, s.height * 0.19);
  }
}

class _ArenaPainter extends CustomPainter {
  _ArenaPainter({required this.anim, required this.rolls, required this.count, required this.mat}) : super(repaint: anim);

  final Animation<double> anim;
  final List<_Roll> rolls;
  final int count;
  final _Mat mat;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(28));
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.1),
          radius: 1.0,
          colors: <Color>[Color(0xff14566a), Color(0xff0a2c3a), Color(0xff04111a)],
          stops: <double>[0, 0.55, 1],
        ).createShader(rect),
    );
    // حلقه‌های ظریف میز
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white.withAlpha(14);
    canvas.drawCircle(rect.center, size.width * 0.46, ring);
    canvas.drawCircle(rect.center, size.width * 0.30, ring);

    final t = anim.value;
    final cs = _centers(count);
    final k = _kFor(count, size);
    for (var i = 0; i < count; i++) {
      final ro = rolls[i];
      final tt = math.min(1.0, math.max(0.0, (t - ro.delay) / (1 - ro.delay)));
      final e = Curves.easeOutCubic.transform(tt);
      final ang = ro.turns * 2 * math.pi * (1 - e);
      final rot = _M.rx(_tilt) * _M.axis(ro.axis, ang) * _M.ry(ro.yaw) * _rtop(ro.value);
      final hop = tt >= 1 ? 0.0 : math.sin(tt * math.pi * 3.2).abs() * math.pow(1 - tt, 1.4).toDouble();
      final dx = tt >= 1 ? 0.0 : math.sin(tt * math.pi * 2 + ro.phase) * (1 - tt) * k * 0.45;
      _drawDie(canvas, Offset(cs[i].dx * size.width + dx, cs[i].dy * size.height), k, rot, hop, mat);
    }
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = gLine,
    );
  }

  @override
  bool shouldRepaint(covariant _ArenaPainter oldDelegate) => true;
}

/// پیش‌نمایش ثابت یک تاس (برگهٔ تنظیمات)
class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.mat, {this.value = 5});
  final _Mat mat;
  final int value;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide * 0.26;
    final rot = _M.rx(_tilt) * _M.ry(0.55) * _rtop(value);
    _drawDie(canvas, size.center(Offset.zero), k, rot, 0, mat);
  }

  @override
  bool shouldRepaint(covariant _PreviewPainter oldDelegate) => true;
}

// ============================================================ صفحه

const List<Color> _bodyColors = <Color>[
  Color(0xfffffbf0),
  Color(0xffe53935),
  Color(0xfffb8c00),
  Color(0xfffdd835),
  Color(0xff43a047),
  Color(0xff26c6a2),
  Color(0xff00acc1),
  Color(0xff1e88e5),
  Color(0xff3949ab),
  Color(0xff8e24aa),
  Color(0xffec407a),
  Color(0xff8d5a2b),
  Color(0xfff2c14e),
  Color(0xffb0bec5),
  Color(0xff23262f),
];

const List<Color> _pipColors = <Color>[
  Color(0xff1b1b1b),
  Color(0xfffdfdfd),
  Color(0xffffd54a),
  Color(0xffff5252),
  Color(0xff39f0ff),
  Color(0xff69f0ae),
  Color(0xffb388ff),
];

class _DiceRollerPageState extends State<DiceRollerPage> with SingleTickerProviderStateMixin {
  static const String _pCount = 'cyrus_dt_count';
  static const String _pStyle = 'cyrus_dt_style';
  static const String _pShape = 'cyrus_dt_shape';
  static const String _pColor = 'cyrus_dt_color';
  static const String _pPip = 'cyrus_dt_pip';

  final math.Random _rnd = math.Random();
  late final AnimationController _ctrl;
  late List<_Roll> _rolls;
  bool _rolling = false;
  int _count = 1;
  _Look _look = const _Look(style: DiceStyle.glossy, pipShape: PipShape.circle, color: Color(0xffe53935));

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700), value: 1);
    const start = <int>[5, 3, 6];
    _rolls = List<_Roll>.generate(3, (i) => _newRoll(start[i], i));
    GameFx.load().then((_) {
      if (mounted) setState(() {});
    });
    DiceSkins.load();
    _loadPrefs();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  _Roll _newRoll(int value, int i) {
    final ax = _V(_rnd.nextDouble() * 2 - 1, _rnd.nextDouble() * 2 - 1, _rnd.nextDouble() * 2 - 1).unit();
    return _Roll(
      value,
      ax,
      2.5 + _rnd.nextDouble() * 2.2 + i * 0.4,
      (_rnd.nextDouble() - 0.5) * 1.3,
      _rnd.nextDouble() * math.pi * 2,
      i * 0.07,
    );
  }

  Future<void> _loadPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      final cnt = p.getInt(_pCount) ?? 1;
      final st = p.getInt(_pStyle) ?? DiceStyle.glossy.index;
      final sh = p.getInt(_pShape) ?? PipShape.circle.index;
      final col = p.getInt(_pColor) ?? 0xffe53935;
      final pip = p.getInt(_pPip);
      if (!mounted) return;
      setState(() {
        _count = math.min(3, math.max(1, cnt));
        _look = _Look(
          style: DiceStyle.values[math.min(DiceStyle.values.length - 1, math.max(0, st))],
          pipShape: PipShape.values[math.min(PipShape.values.length - 1, math.max(0, sh))],
          color: Color(col),
          pipColor: pip == null ? null : Color(pip),
        );
      });
    } catch (_) {}
  }

  Future<void> _savePrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_pCount, _count);
      await p.setInt(_pStyle, _look.style.index);
      await p.setInt(_pShape, _look.pipShape.index);
      await p.setInt(_pColor, _look.color.toARGB32());
      final pc = _look.pipColor;
      if (pc == null) {
        await p.remove(_pPip);
      } else {
        await p.setInt(_pPip, pc.toARGB32());
      }
    } catch (_) {}
  }

  void _roll() {
    if (_rolling) return;
    setState(() {
      _rolling = true;
      _rolls = List<_Roll>.generate(3, (i) => _newRoll(1 + _rnd.nextInt(6), i));
    });
    GameFx.roll();
    _ctrl.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() => _rolling = false);
      HapticFeedback.mediumImpact();
    });
  }

  void _setCount(int n) {
    if (n == _count) return;
    setState(() => _count = n);
    _savePrefs();
  }

  String _fd(int n) {
    if (!GameT.fa) return '$n';
    const d = '۰۱۲۳۴۵۶۷۸۹';
    return '$n'.split('').map((ch) => d[int.parse(ch)]).join();
  }

  String _resultText() {
    final vals = _rolls.take(_count).map((r) => r.value).toList();
    if (_count == 1) return _fd(vals.first);
    final sum = vals.fold<int>(0, (a, b) => a + b);
    return '${vals.map(_fd).join(' + ')} = ${_fd(sum)}';
  }

  // ------------------------------------------------------------ رابط

  Widget _topBar(bool fa) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          Expanded(
            child: Text(
              fa ? '🎲 تاس' : '🎲 Dice',
              textAlign: TextAlign.center,
              style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 19),
            ),
          ),
          IconButton(
            tooltip: fa ? 'صدا' : 'Sound',
            onPressed: () async {
              await GameFx.toggle();
              if (mounted) setState(() {});
            },
            icon: Icon(GameFx.on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: GameFx.on ? gTeal : gMuted),
          ),
          IconButton(
            tooltip: fa ? 'تنظیمات' : 'Settings',
            onPressed: _openSettings,
            icon: const Icon(Icons.tune_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _countBar(bool fa) {
    Widget tile(int n) {
      final sel = _count == n;
      return Expanded(
        child: GestureDetector(
          onTap: () => _setCount(n),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: sel ? gTeal.withAlpha(36) : gPanel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: sel ? gTeal : gLine, width: sel ? 2.2 : 1),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('🎲' * n, style: const TextStyle(fontSize: 17)),
                const SizedBox(height: 2),
                Text(
                  fa ? '${_fd(n)} تاس' : (n == 1 ? '1 die' : '$n dice'),
                  style: TextStyle(color: sel ? gTeal : Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(children: [tile(1), tile(2), tile(3)]),
    );
  }

  Widget _bottomBar(bool fa) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Container(
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gLine)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    _rolling ? '…' : _resultText(),
                    style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 24),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: SizedBox(
              height: 58,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: gTeal,
                  foregroundColor: gBg,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                onPressed: _rolling ? null : _roll,
                icon: const Icon(Icons.casino_rounded, size: 26),
                label: Text(fa ? 'بنداز' : 'Roll', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    final mat = _resolve(_look);
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        body: SafeArea(
          child: Column(
            children: [
              _topBar(fa),
              _countBar(fa),
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, bc) {
                    var w = bc.maxWidth - 24;
                    var h = w * 16 / 9;
                    if (h > bc.maxHeight) {
                      h = bc.maxHeight;
                      w = h * 9 / 16;
                    }
                    return Center(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _roll,
                        onPanEnd: (d) {
                          if (d.velocity.pixelsPerSecond.distance > 600) _roll();
                        },
                        child: SizedBox(
                          width: w,
                          height: h,
                          child: CustomPaint(painter: _ArenaPainter(anim: _ctrl, rolls: _rolls, count: _count, mat: mat)),
                        ),
                      ),
                    );
                  },
                ),
              ),
              _bottomBar(fa),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ تنظیمات

  static const Map<DiceStyle, List<String>> _styleNames = <DiceStyle, List<String>>{
    DiceStyle.classic: <String>['ساده', 'Classic'],
    DiceStyle.glossy: <String>['براق', 'Glossy'],
    DiceStyle.glass: <String>['شیشه‌ای', 'Glass'],
    DiceStyle.wood: <String>['چوبی', 'Wood'],
    DiceStyle.gem: <String>['جواهر', 'Gem'],
    DiceStyle.neon: <String>['نئون', 'Neon'],
  };

  static const Map<PipShape, List<String>> _shapeNames = <PipShape, List<String>>{
    PipShape.circle: <String>['● گرد', '● Round'],
    PipShape.ring: <String>['◯ حلقه', '◯ Ring'],
    PipShape.square: <String>['■ مربع', '■ Square'],
    PipShape.diamond: <String>['◆ لوزی', '◆ Diamond'],
  };

  Widget _secTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
        child: Text(t, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
      );

  Widget _chip(String label, bool sel, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: sel ? gTeal.withAlpha(36) : gBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? gTeal : gLine, width: sel ? 2 : 1),
        ),
        child: Text(label, style: TextStyle(color: sel ? gTeal : Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
      ),
    );
  }

  Widget _swatch(Color c, bool sel, VoidCallback onTap, {Widget? child}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(color: sel ? gTeal : Colors.white54, width: sel ? 3 : 1),
        ),
        child: sel ? Icon(Icons.check_rounded, size: 20, color: c.computeLuminance() > 0.5 ? Colors.black87 : Colors.white) : child,
      ),
    );
  }

  Future<void> _openSettings() {
    final fa = GameT.fa;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setS) {
          void apply(_Look l) {
            setState(() => _look = l);
            setS(() {});
            _savePrefs();
          }

          final owned = DiceSkins.all.where((s) => s.price == 0 || GameWallet.instance.owned.contains(s.key)).toList();
          return Directionality(
            textDirection: gDir,
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.88,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (c, scroll) => Column(
                children: [
                  Expanded(
                    child: ListView(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      children: [
                        Text(fa ? '⚙️ تنظیمات تاس' : '⚙️ Dice settings', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
                        const SizedBox(height: 10),
                        Center(
                          child: Container(
                            width: 190,
                            height: 190,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              gradient: const RadialGradient(colors: <Color>[Color(0xff14566a), Color(0xff04111a)]),
                              border: Border.all(color: gLine),
                            ),
                            child: CustomPaint(painter: _PreviewPainter(_resolve(_look))),
                          ),
                        ),
                        _secTitle(fa ? 'مدل تاس' : 'Dice model'),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final st in DiceStyle.values)
                              GestureDetector(
                                onTap: () => apply(_look.copy(style: st)),
                                child: Container(
                                  width: 92,
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  decoration: BoxDecoration(
                                    color: gBg,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: _look.style == st ? gTeal : gLine, width: _look.style == st ? 2.2 : 1),
                                  ),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        width: 70,
                                        height: 70,
                                        child: CustomPaint(painter: _PreviewPainter(_resolve(_look.copy(style: st)), value: 6)),
                                      ),
                                      Text(_styleNames[st]![fa ? 0 : 1], style: TextStyle(color: _look.style == st ? gTeal : Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        _secTitle(fa ? 'رنگ تاس' : 'Dice color'),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final col in _bodyColors) _swatch(col, _look.color.toARGB32() == col.toARGB32(), () => apply(_look.copy(color: col))),
                          ],
                        ),
                        _secTitle(fa ? 'رنگ نقطه‌ها' : 'Pip color'),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _chip(fa ? 'خودکار' : 'Auto', _look.pipColor == null, () => apply(_look.copy(autoPip: true))),
                            for (final col in _pipColors) _swatch(col, _look.pipColor?.toARGB32() == col.toARGB32(), () => apply(_look.copy(pipColor: col))),
                          ],
                        ),
                        _secTitle(fa ? 'شکل نقطه‌ها' : 'Pip shape'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final sp in PipShape.values) _chip(_shapeNames[sp]![fa ? 0 : 1], _look.pipShape == sp, () => apply(_look.copy(pipShape: sp))),
                          ],
                        ),
                        _secTitle(fa ? 'تاس‌های آمادهٔ شما' : 'Your ready-made dice'),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final sk in owned)
                              GestureDetector(
                                onTap: () {
                                  final base = sk.style == DiceStyle.neon ? sk.edge : sk.face;
                                  apply(_Look(
                                    style: sk.style,
                                    pipShape: sk.pipShape,
                                    color: Color(0xff000000 | (base.toARGB32() & 0xffffff)),
                                    pipColor: Color(0xff000000 | (sk.pip.toARGB32() & 0xffffff)),
                                  ));
                                },
                                child: Column(
                                  children: [
                                    sharedDieSkin(sk.code, size: 46, v: 5),
                                    const SizedBox(height: 4),
                                    Text(fa ? sk.faName : sk.enName, style: const TextStyle(color: gMuted, fontSize: 11.5)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        _secTitle(fa ? 'صدا' : 'Sound'),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: gLine),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: () async {
                            await showGameSoundSheet(ctx, onChanged: () {
                              if (mounted) setState(() {});
                            });
                            if (mounted) setS(() {});
                          },
                          icon: const Icon(Icons.graphic_eq_rounded, color: gTeal),
                          label: Text(fa ? 'صدای تاس، بلندی صدا و لرزش' : 'Dice sound, volume & vibration', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: gTeal, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 14)),
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        icon: const Icon(Icons.check_circle_rounded),
                        label: Text(fa ? 'تأیید' : 'Done', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
