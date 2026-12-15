import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  کندل‌شناسی: انواع کندل، الگوهای کندلی و الگوهای نموداری با نقاشی آموزشی رنگی
// ─────────────────────────────────────────────────────────────────────────────

const Color _kGreen = Color(0xff22c55e);
const Color _kRed = Color(0xffef4444);
const Color _kInk = Color(0xff04101a);

enum _Sig { bull, bear, neutral }

String _sigText(_Sig s) => s == _Sig.bull ? 'صعودی' : (s == _Sig.bear ? 'نزولی' : 'خنثی');
Color _sigColor(_Sig s) => s == _Sig.bull ? _kGreen : (s == _Sig.bear ? _kRed : gGold);

/// یک کندل: باز، بالاترین، پایین‌ترین، بسته (مقیاس ۰ تا ۱۰۰؛ عدد بزرگ‌تر یعنی قیمت بالاتر)
class _K {
  const _K(this.o, this.h, this.l, this.c);
  final double o;
  final double h;
  final double l;
  final double c;
}

/// خط راهنمای خط‌چین روی نمودار
class _G {
  const _G(this.x1, this.y1, this.x2, this.y2, this.c);
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final Color c;
}

/// برچسب روی یک نقطه‌ی نمودار
class _L {
  const _L(this.x, this.y, this.t, {this.above = true});
  final double x;
  final double y;
  final String t;
  final bool above;
}

class _Chart {
  _Chart({required this.pts, this.guides = const <_G>[], this.labels = const <_L>[], this.smooth = false});
  final List<Offset> pts; // x: ۰ تا ۱ ، y: ۰ تا ۱۰۰
  final List<_G> guides;
  final List<_L> labels;
  final bool smooth;

  static Color _swap(Color c) => c == _kRed ? _kGreen : (c == _kGreen ? _kRed : c);

  /// نسخه‌ی آینه‌ای (سقف ↔ کف، مقاومت ↔ حمایت)
  _Chart flip(List<String> texts) {
    final ls = <_L>[];
    for (var i = 0; i < labels.length; i++) {
      final l = labels[i];
      ls.add(_L(l.x, 100 - l.y, texts.isEmpty ? l.t : texts[i], above: !l.above));
    }
    return _Chart(
      pts: [for (final p in pts) Offset(p.dx, 100 - p.dy)],
      guides: [for (final g in guides) _G(g.x1, 100 - g.y1, g.x2, 100 - g.y2, _swap(g.c))],
      labels: ls,
      smooth: smooth,
    );
  }
}

class _Lesson {
  _Lesson({
    required this.fa,
    required this.en,
    required this.sig,
    required this.short,
    required this.how,
    required this.use,
    this.candles = const <_K>[],
    this.hi,
    this.chart,
  });
  final String fa;
  final String en;
  final _Sig sig;
  final String short;
  final String how;
  final String use;
  final List<_K> candles;
  final List<int>? hi;
  final _Chart? chart;
}

/// چند کندل روندِ ساده از قیمت a تا b (برای نشان دادن روند قبل از الگو)
List<_K> _trend(double a, double b, int n) {
  final out = <_K>[];
  final step = (b - a) / n;
  for (var i = 0; i < n; i++) {
    final o = a + step * i;
    final c = o + step;
    final extra = 2.0 + (i % 2) * 2.0;
    out.add(_K(o, math.max(o, c) + extra, math.min(o, c) - extra, c));
  }
  return out;
}

// ─────────────────────────────── نقاشی ───────────────────────────────

void _dash(Canvas canvas, Path p, Paint paint, {double dash = 6, double gap = 4}) {
  for (final m in p.computeMetrics()) {
    var d = 0.0;
    while (d < m.length) {
      canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
      d += dash + gap;
    }
  }
}

void _arrow(Canvas canvas, Offset a, Offset b, Color col, double w) {
  final p = Paint()
    ..color = col
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  canvas.drawLine(a, b, p);
  final ang = math.atan2(b.dy - a.dy, b.dx - a.dx);
  final sz = 7.0 + w * 1.3;
  final head = Path()
    ..moveTo(b.dx, b.dy)
    ..lineTo(b.dx - sz * math.cos(ang - 0.45), b.dy - sz * math.sin(ang - 0.45))
    ..lineTo(b.dx - sz * math.cos(ang + 0.45), b.dy - sz * math.sin(ang + 0.45))
    ..close();
  canvas.drawPath(head, Paint()..color = col);
}

double _textW(String t, double size, TextDirection dir) {
  final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800)), textDirection: dir)..layout();
  return tp.width;
}

void _text(Canvas canvas, String t, Offset a, {TextAlign align = TextAlign.left, double size = 12, Color color = Colors.white, bool bold = false, TextDirection dir = TextDirection.rtl}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
    textDirection: dir,
  )..layout();
  final dx = align == TextAlign.right ? a.dx - tp.width : (align == TextAlign.center ? a.dx - tp.width / 2 : a.dx);
  tp.paint(canvas, Offset(dx, a.dy - tp.height / 2));
}

void _pill(Canvas canvas, Size size, String text, Offset anchor, bool above) {
  final tp = TextPainter(
    text: const TextSpan(text: '', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
    textDirection: TextDirection.rtl,
  );
  tp.text = TextSpan(text: text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800));
  tp.layout();
  final w = tp.width + 14;
  final h = tp.height + 6;
  final maxLeft = math.max(2.0, size.width - w - 2);
  final left = (anchor.dx - w / 2).clamp(2.0, maxLeft).toDouble();
  final top = above ? anchor.dy - h - 7 : anchor.dy + 7;
  final r = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, h), const Radius.circular(9));
  canvas.drawRRect(r, Paint()..color = const Color(0xdd06121d));
  canvas.drawRRect(
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..color = gGold.withValues(alpha: 0.7)
      ..strokeWidth = 1,
  );
  tp.paint(canvas, Offset(left + 7, top + 3));
}

Path _smoothPath(List<Offset> p) {
  final path = Path()..moveTo(p[0].dx, p[0].dy);
  for (var i = 0; i < p.length - 1; i++) {
    final p0 = i == 0 ? p[0] : p[i - 1];
    final p1 = p[i];
    final p2 = p[i + 1];
    final p3 = i + 2 < p.length ? p[i + 2] : p[i + 1];
    final c1 = p1 + (p2 - p0) / 6;
    final c2 = p2 - (p3 - p1) / 6;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return path;
}

class _CandlePainter extends CustomPainter {
  _CandlePainter(this.k, this.sig, {this.hi, this.mini = false});
  final List<_K> k;
  final _Sig sig;
  final List<int>? hi;
  final bool mini;

  @override
  void paint(Canvas canvas, Size s) {
    if (k.isEmpty) return;
    var lo = k.first.l;
    var hg = k.first.h;
    for (final c in k) {
      if (c.l < lo) lo = c.l;
      if (c.h > hg) hg = c.h;
    }
    final range = math.max(hg - lo, 1.0);
    final withArrow = !mini && hi != null && sig != _Sig.neutral;
    final padX = mini ? 6.0 : 14.0;
    final padT = mini ? 9.0 : 30.0;
    final padB = mini ? 9.0 : 22.0;
    final extraR = withArrow ? s.width * 0.12 : 0.0;
    final slot = (s.width - padX * 2 - extraR) / k.length;
    final bodyW = math.min(slot * 0.52, mini ? 14.0 : 30.0);
    final plotH = s.height - padT - padB;
    double yOf(double v) => padT + (hg - v) / range * plotH;
    double xOf(int i) => padX + slot * (i + 0.5);

    if (!mini) {
      final grid = Paint()
        ..color = Colors.white.withValues(alpha: 0.05)
        ..strokeWidth = 1;
      for (var i = 1; i <= 3; i++) {
        final y = padT + plotH * i / 4;
        canvas.drawLine(Offset(0, y), Offset(s.width, y), grid);
      }
    }

    final sw = mini ? 1.5 : 2.4;
    for (var i = 0; i < k.length; i++) {
      final c = k[i];
      final up = c.c >= c.o;
      final col = up ? _kGreen : _kRed;
      final x = xOf(i);
      final on = hi != null && i >= hi![0] && i <= hi![1];
      canvas.drawLine(
        Offset(x, yOf(c.h)),
        Offset(x, yOf(c.l)),
        Paint()
          ..color = col
          ..strokeWidth = sw
          ..strokeCap = StrokeCap.round,
      );
      var top = yOf(math.max(c.o, c.c));
      var bot = yOf(math.min(c.o, c.c));
      if (bot - top < 2.5) {
        final m = (top + bot) / 2;
        top = m - 1.25;
        bot = m + 1.25;
      }
      final rr = RRect.fromRectAndRadius(Rect.fromLTRB(x - bodyW / 2, top, x + bodyW / 2, bot), const Radius.circular(2.5));
      if (on && !mini) {
        canvas.drawRRect(
          rr,
          Paint()
            ..color = col.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
      }
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(col, Colors.white, 0.25)!, Color.lerp(col, Colors.black, 0.3)!],
          ).createShader(rr.outerRect),
      );
    }

    final h = hi;
    if (h != null) {
      var top = double.infinity;
      var bot = -double.infinity;
      for (var i = h[0]; i <= h[1]; i++) {
        top = math.min(top, yOf(k[i].h));
        bot = math.max(bot, yOf(k[i].l));
      }
      final rect = Rect.fromLTRB(xOf(h[0]) - slot * 0.5 + 1, top - 7, xOf(h[1]) + slot * 0.5 - 1, bot + 7);
      _dash(
        canvas,
        Path()..addOval(rect),
        Paint()
          ..color = gGold
          ..style = PaintingStyle.stroke
          ..strokeWidth = mini ? 1.2 : 1.8,
        dash: mini ? 4 : 6,
        gap: 3.5,
      );
      if (withArrow) {
        final bull = sig == _Sig.bull;
        _arrow(canvas, Offset(rect.right + 2, rect.center.dy), Offset(s.width - 8, bull ? 14.0 : s.height - 14.0), gSky, 3);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CandlePainter old) => old.k != k || old.hi != hi || old.mini != mini || old.sig != sig;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.c, this.sig, {this.mini = false});
  final _Chart c;
  final _Sig sig;
  final bool mini;

  @override
  void paint(Canvas canvas, Size s) {
    final padX = mini ? 6.0 : 16.0;
    final padT = mini ? 9.0 : 36.0;
    final padB = mini ? 9.0 : 36.0;
    Offset pos(double x, double y) => Offset(padX + x * (s.width - padX * 2), padT + (1 - y / 100) * (s.height - padT - padB));

    if (!mini) {
      final grid = Paint()
        ..color = Colors.white.withValues(alpha: 0.05)
        ..strokeWidth = 1;
      for (var i = 1; i <= 3; i++) {
        final y = padT + (s.height - padT - padB) * i / 4;
        canvas.drawLine(Offset(0, y), Offset(s.width, y), grid);
      }
    }

    for (final g in c.guides) {
      final a = pos(g.x1, g.y1);
      final b = pos(g.x2, g.y2);
      _dash(
        canvas,
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy),
        Paint()
          ..color = g.c.withValues(alpha: 0.95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = mini ? 1.1 : 1.8,
        dash: mini ? 4 : 7,
        gap: 4,
      );
    }

    final pts = [for (final p in c.pts) pos(p.dx, p.dy)];
    if (pts.length < 2) return;
    Path path;
    if (c.smooth) {
      path = _smoothPath(pts);
    } else {
      path = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
    }
    if (!mini) {
      canvas.drawPath(
        path,
        Paint()
          ..color = gGold.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = gGold
        ..style = PaintingStyle.stroke
        ..strokeWidth = mini ? 2 : 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final endCol = sig == _Sig.neutral ? gSky : _sigColor(sig);
    _arrow(canvas, pts[pts.length - 2], pts[pts.length - 1], endCol, mini ? 2.2 : 3.4);

    if (!mini) {
      for (final l in c.labels) {
        final p = pos(l.x, l.y);
        canvas.drawCircle(p, 5.5, Paint()..color = _kInk);
        canvas.drawCircle(p, 3.6, Paint()..color = gGold);
        _pill(canvas, s, l.t, p, l.above);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.c != c || old.mini != mini || old.sig != sig;
}

/// نقاشی ساختار کندل (بدنه، سایه‌ها، قیمت‌های باز و بسته)
class _AnatomyPainter extends CustomPainter {
  _AnatomyPainter(this.bull);
  final bool bull;

  @override
  void paint(Canvas canvas, Size s) {
    final col = bull ? _kGreen : _kRed;
    final cx = s.width / 2;
    final yH = s.height * 0.07;
    final yT = s.height * 0.31;
    final yB = s.height * 0.70;
    final yL = s.height * 0.93;
    final ys = <double>[yH, yT, yB, yL];
    final en = <String>['High', bull ? 'Close' : 'Open', bull ? 'Open' : 'Close', 'Low'];
    final fa = <String>['بالاترین قیمت', bull ? 'قیمت پایانی' : 'قیمت بازشدن', bull ? 'قیمت بازشدن' : 'قیمت پایانی', 'پایین‌ترین قیمت'];

    final lp = Paint()
      ..color = gMuted.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 4; i++) {
      final inner = (i == 0 || i == 3) ? 8.0 : 34.0;
      final enW = _textW(en[i], 12, TextDirection.ltr);
      final faW = _textW(fa[i], 12, TextDirection.rtl);
      final leftEnd = 10 + enW + 8;
      final rightStart = s.width - 10 - faW - 8;
      if (cx - inner > leftEnd) {
        _dash(
          canvas,
          Path()
            ..moveTo(cx - inner, ys[i])
            ..lineTo(leftEnd, ys[i]),
          lp,
          dash: 4,
          gap: 3,
        );
      }
      if (rightStart > cx + inner) {
        _dash(
          canvas,
          Path()
            ..moveTo(cx + inner, ys[i])
            ..lineTo(rightStart, ys[i]),
          lp,
          dash: 4,
          gap: 3,
        );
      }
      _text(canvas, en[i], Offset(10, ys[i]), size: 12, color: gMuted, bold: true, dir: TextDirection.ltr);
      _text(canvas, fa[i], Offset(s.width - 10, ys[i]), align: TextAlign.right, size: 12, color: gGold, bold: true);
    }

    canvas.drawLine(
      Offset(cx, yH),
      Offset(cx, yL),
      Paint()
        ..color = col
        ..strokeWidth = 3.6
        ..strokeCap = StrokeCap.round,
    );
    final body = RRect.fromRectAndRadius(Rect.fromLTRB(cx - 28, yT, cx + 28, yB), const Radius.circular(7));
    canvas.drawRRect(
      body,
      Paint()
        ..color = col.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(col, Colors.white, 0.28)!, Color.lerp(col, Colors.black, 0.3)!],
        ).createShader(body.outerRect),
    );
    _text(canvas, 'بدنه', Offset(cx, (yT + yB) / 2), align: TextAlign.center, size: 13, bold: true);
    _text(canvas, 'سایه‌ی بالا', Offset(cx + 12, (yH + yT) / 2), size: 11.5, color: Colors.white70);
    _text(canvas, 'سایه‌ی پایین', Offset(cx + 12, (yB + yL) / 2), size: 11.5, color: Colors.white70);
    _text(canvas, 'Upper shadow', Offset(cx - 12, (yH + yT) / 2), align: TextAlign.right, size: 11, color: gMuted, dir: TextDirection.ltr);
    _text(canvas, 'Lower shadow', Offset(cx - 12, (yB + yL) / 2), align: TextAlign.right, size: 11, color: gMuted, dir: TextDirection.ltr);
  }

  @override
  bool shouldRepaint(covariant _AnatomyPainter old) => old.bull != bull;
}

CustomPainter _painterFor(_Lesson l, {required bool mini}) {
  final ch = l.chart;
  if (ch != null) return _ChartPainter(ch, l.sig, mini: mini);
  return _CandlePainter(l.candles, l.sig, hi: l.hi, mini: mini);
}

// ─────────────────────────── نشان کوچک برای کلید ───────────────────────────

const List<_K> _badgeCandles = <_K>[
  _K(62, 72, 40, 46),
  _K(46, 78, 42, 72),
  _K(70, 94, 66, 90),
];

/// تصویر کوچک سه کندل برای کلید «کندل‌شناسی» در صفحه آموزش
class CyrCandleBadge extends StatelessWidget {
  const CyrCandleBadge({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 70,
      height: 64,
      decoration: BoxDecoration(color: _kInk, borderRadius: BorderRadius.circular(16), border: Border.all(color: gGold.withValues(alpha: 0.5))),
      child: CustomPaint(painter: _CandlePainter(_badgeCandles, _Sig.neutral, mini: true)),
    );
  }
}

// ─────────────────────────────── صفحه‌ها ───────────────────────────────

class CyrCandlePage extends StatelessWidget {
  const CyrCandlePage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Directionality(
        textDirection: gDir,
        child: Scaffold(
          backgroundColor: gBg,
          appBar: AppBar(
            backgroundColor: gBg,
            elevation: 0,
            centerTitle: true,
            iconTheme: const IconThemeData(color: gGold),
            title: const Text('کندل‌شناسی', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
            bottom: const TabBar(
              indicatorColor: gGold,
              labelColor: gGold,
              unselectedLabelColor: gMuted,
              labelStyle: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
              unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              tabs: [Tab(text: 'انواع کندل'), Tab(text: 'الگوهای کندلی'), Tab(text: 'الگوهای نموداری')],
            ),
          ),
          body: TabBarView(
            children: [
              _LessonList(
                lessons: _typeLessons,
                header: const [_AnatomyCard(), SizedBox(height: 10), _Hint('روی هر کندل بزن تا نام، معنی و نحوه‌ی استفاده‌ی آن را ببینی. سبز یعنی قیمت بالا بسته شده و قرمز یعنی پایین بسته شده.')],
              ),
              _LessonList(
                lessons: _patternLessons,
                header: const [_Hint('هر الگو از چند کندل ساخته می‌شود. دایره‌ی خط‌چین طلایی محل الگو و فلش آبی حرکت محتمل قیمت بعد از آن است. روی هر الگو بزن تا تصویر بزرگ‌تر و توضیح کامل را ببینی.')],
              ),
              _LessonList(
                lessons: _chartLessons,
                header: const [_Hint('الگوهای نموداری از مجموعه‌ی قله‌ها و کف‌های قیمت ساخته می‌شوند، مثل فنجان، سر و شانه، دوقلو و مثلث. روی هر الگو بزن تا توضیح کامل را ببینی.')],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.t);
  final String t;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.lightbulb_rounded, color: gGold, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.8))),
      ]),
    );
  }
}

class _AnatomyCard extends StatefulWidget {
  const _AnatomyCard();
  @override
  State<_AnatomyCard> createState() => _AnatomyCardState();
}

class _AnatomyCardState extends State<_AnatomyCard> {
  bool bull = true;

  Widget _tog(String t, bool v, Color c) {
    final on = bull == v;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => bull = v),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: on ? c.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? c : gLine),
        ),
        child: Text(t, style: TextStyle(color: on ? c : gMuted, fontWeight: FontWeight.w800, fontSize: 12.5)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff0f2c40), Color(0xff08202f)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: gGold.withValues(alpha: 0.55)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('ساختار یک کندل', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16))),
          _tog('صعودی (سبز)', true, _kGreen),
          const SizedBox(width: 6),
          _tog('نزولی (قرمز)', false, _kRed),
        ]),
        const SizedBox(height: 8),
        Container(
          height: 230,
          width: double.infinity,
          decoration: BoxDecoration(color: _kInk, borderRadius: BorderRadius.circular(14)),
          child: CustomPaint(painter: _AnatomyPainter(bull)),
        ),
        const SizedBox(height: 10),
        const Text(
          'هر کندل چهار قیمت را در یک بازه‌ی زمانی (مثلاً ۱ دقیقه، ۱ ساعت یا ۱ روز) نشان می‌دهد: بازشدن (Open)، پایانی (Close)، بالاترین (High) و پایین‌ترین (Low). بدنه فاصله‌ی قیمت بازشدن تا پایانی است و سایه‌ها بالاترین و پایین‌ترین قیمتی هستند که دیده شده‌اند.',
          style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.9),
        ),
      ]),
    );
  }
}

class _SigChip extends StatelessWidget {
  const _SigChip(this.sig);
  final _Sig sig;
  @override
  Widget build(BuildContext context) {
    final c = _sigColor(sig);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: 0.7))),
      child: Text(_sigText(sig), style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 11.5)),
    );
  }
}

class _LessonList extends StatefulWidget {
  const _LessonList({required this.lessons, this.header = const <Widget>[]});
  final List<_Lesson> lessons;
  final List<Widget> header;
  @override
  State<_LessonList> createState() => _LessonListState();
}

class _LessonListState extends State<_LessonList> {
  _Sig? f;

  Widget _chip(String t, _Sig? v) {
    final on = f == v;
    return ChoiceChip(
      label: Text(t, style: TextStyle(color: on ? gBg : Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
      selected: on,
      selectedColor: gGold,
      backgroundColor: gPanel,
      showCheckmark: false,
      side: BorderSide(color: on ? gGold : gLine),
      onSelected: (_) => setState(() => f = v),
    );
  }

  Widget _card(_Lesson l) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _LessonPage(l))),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xff0d2b3d), Color(0xff0a2030)]),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gLine),
          ),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 116,
                height: 90,
                color: _kInk,
                child: CustomPaint(painter: _painterFor(l, mini: true)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.fa, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
                const SizedBox(height: 1),
                Text(l.en, textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(l.short, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.6)),
                const SizedBox(height: 6),
                _SigChip(l.sig),
              ]),
            ),
            const Icon(Icons.chevron_left_rounded, color: gGold),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.lessons.where((l) => f == null || l.sig == f).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
      children: [
        ...widget.header,
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _chip('همه', null),
          _chip('صعودی', _Sig.bull),
          _chip('نزولی', _Sig.bear),
          _chip('خنثی', _Sig.neutral),
        ]),
        const SizedBox(height: 10),
        for (final l in list) _card(l),
        if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: Text('موردی پیدا نشد.', style: TextStyle(color: gMuted)))),
      ],
    );
  }
}

class _LessonPage extends StatelessWidget {
  const _LessonPage(this.l);
  final _Lesson l;

  Widget _section(IconData icon, String title, String body) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: gGold, size: 20),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 14.5)),
        ]),
        const SizedBox(height: 8),
        Text(body, style: const TextStyle(color: Colors.white, fontSize: 14, height: 2)),
      ]),
    );
  }

  Widget _dot(Color c, String t) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: 5),
      Text(t, style: const TextStyle(color: gMuted, fontSize: 11.5)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isChart = l.chart != null;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          iconTheme: const IconThemeData(color: gGold),
          title: Text(l.fa, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _kInk,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: gGold.withValues(alpha: 0.6), width: 1.2),
                boxShadow: [BoxShadow(color: gGold.withValues(alpha: 0.12), blurRadius: 18)],
              ),
              child: SizedBox(height: 270, width: double.infinity, child: CustomPaint(painter: _painterFor(l, mini: false))),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 14, runSpacing: 4, alignment: WrapAlignment.center, children: [
              if (!isChart) _dot(_kGreen, 'کندل صعودی'),
              if (!isChart) _dot(_kRed, 'کندل نزولی'),
              if (!isChart && l.hi != null) _dot(gGold, 'محل الگو'),
              if (isChart) _dot(gGold, 'مسیر قیمت'),
              if (isChart) _dot(_kRed, 'مقاومت'),
              if (isChart) _dot(_kGreen, 'حمایت'),
              _dot(gSky, 'جهت محتمل بعدی'),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Text(l.en, textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 14, fontWeight: FontWeight.w700))),
              _SigChip(l.sig),
            ]),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gGold)),
              child: Text(l.short, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15, height: 1.8)),
            ),
            _section(Icons.menu_book_rounded, 'چطور شکل می‌گیرد؟', l.how),
            _section(Icons.check_circle_rounded, 'چطور از آن استفاده کنیم؟', l.use),
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xff2a1a12), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xff8a5a2b))),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber_rounded, color: Color(0xffffb454), size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'هشدار آموزشی: هیچ الگویی ۱۰۰٪ درست نیست. همیشه آن را با حجم معاملات، اندیکاتور و حد ضرر ترکیب کن و اول در «بازار زنده» با موجودی مجازی تمرین کن.',
                    style: TextStyle(color: Color(0xffffd9a8), fontSize: 12.5, height: 1.8),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── داده‌ی آموزشی ─────────────────────────────

final List<_Lesson> _typeLessons = <_Lesson>[
  _Lesson(
    fa: 'کندل صعودی (سبز)',
    en: 'Bullish Candle',
    sig: _Sig.bull,
    short: 'قیمت پایانی بالاتر از قیمت بازشدن است؛ خریداران برنده‌ی این بازه بوده‌اند.',
    how: 'در کندل صعودی قیمت از پایین بدنه شروع می‌شود و در بالای آن بسته می‌شود. هرچه بدنه بلندتر و سایه‌ها کوتاه‌تر باشند، قدرت خریداران بیشتر بوده است.',
    use: 'یک کندل صعودی به‌تنهایی سیگنال خرید نیست. وقتی بعد از چند کندل نزولی بیاید یا بالای یک مقاومت بسته شود، ارزش بیشتری دارد.',
    candles: [..._trend(30, 40, 2), const _K(40, 64, 38, 62)],
    hi: [2, 2],
  ),
  _Lesson(
    fa: 'کندل نزولی (قرمز)',
    en: 'Bearish Candle',
    sig: _Sig.bear,
    short: 'قیمت پایانی پایین‌تر از قیمت بازشدن است؛ فروشندگان برنده‌ی این بازه بوده‌اند.',
    how: 'در کندل نزولی قیمت از بالای بدنه شروع می‌شود و در پایین آن بسته می‌شود. بدنه‌ی بلند و سایه‌ی کوتاه یعنی فروشندگان تا آخر بازه کنترل را داشته‌اند.',
    use: 'اگر این کندل زیر یک حمایت مهم بسته شود، هشدار ادامه‌ی نزول است. در وسط یک روند صعودی ممکن است فقط یک استراحت کوتاه باشد.',
    candles: [..._trend(70, 60, 2), const _K(60, 62, 36, 38)],
    hi: [2, 2],
  ),
  _Lesson(
    fa: 'ماروبوزو صعودی',
    en: 'Bullish Marubozu',
    sig: _Sig.bull,
    short: 'کندل سبز کامل و بدون سایه؛ خریداران از اول تا آخر کنترل بازار را داشتند.',
    how: 'قیمت دقیقاً در پایین‌ترین نقطه باز می‌شود و در بالاترین نقطه بسته می‌شود. یعنی فروشنده‌ها فرصت نکرده‌اند قیمت را پایین بکشند.',
    use: 'بعد از یک محدوده‌ی خنثی یا بعد از شکست مقاومت، نشانه‌ی قدرت صعود است. اگر در انتهای یک رشد طولانی بیاید می‌تواند نشانه‌ی خستگی باشد.',
    candles: [..._trend(36, 40, 2), const _K(40, 80, 40, 80)],
    hi: [2, 2],
  ),
  _Lesson(
    fa: 'ماروبوزو نزولی',
    en: 'Bearish Marubozu',
    sig: _Sig.bear,
    short: 'کندل قرمز کامل و بدون سایه؛ فروشندگان از اول تا آخر کنترل بازار را داشتند.',
    how: 'قیمت در بالاترین نقطه باز می‌شود و در پایین‌ترین نقطه بسته می‌شود؛ بدون هیچ مقاومتی از طرف خریداران.',
    use: 'بعد از شکست حمایت یا بعد از خبر منفی دیده می‌شود. معمولاً نشانه‌ی فشار فروش شدید است.',
    candles: [..._trend(70, 62, 2), const _K(62, 62, 22, 22)],
    hi: [2, 2],
  ),
  _Lesson(
    fa: 'دوجی',
    en: 'Doji',
    sig: _Sig.neutral,
    short: 'قیمت بازشدن و پایانی تقریباً برابر است؛ تردید بین خریدار و فروشنده.',
    how: 'بدنه تقریباً صفر است و فقط سایه دارد. یعنی قیمت بالا و پایین رفته ولی در نهایت به همان نقطه‌ی شروع برگشته است.',
    use: 'دوجی بعد از یک روند بلند هشدار احتمال تغییر جهت است، اما باید با کندل بعدی تأیید شود. به‌تنهایی سیگنال ورود نیست.',
    candles: [..._trend(40, 60, 3), const _K(61, 74, 48, 61)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'دوجی پابلند',
    en: 'Long-Legged Doji',
    sig: _Sig.neutral,
    short: 'سایه‌های بالا و پایین هر دو بلند و بدنه تقریباً صفر؛ نوسان زیاد و بی‌تصمیمی کامل.',
    how: 'در طول بازه خریداران و فروشندگان هر دو قیمت را خیلی دور بردند ولی هیچ‌کدام برنده نشدند و قیمت به نقطه‌ی شروع برگشت.',
    use: 'اغلب نزدیک نقاط عطف بازار یا قبل از خبرهای مهم دیده می‌شود. منتظر جهتِ کندل بعدی بمان.',
    candles: [..._trend(40, 58, 2), const _K(58, 88, 28, 59)],
    hi: [2, 2],
  ),
  _Lesson(
    fa: 'دوجی سنجاقک',
    en: 'Dragonfly Doji',
    sig: _Sig.bull,
    short: 'سایه‌ی پایینی بلند و بدون سایه‌ی بالا؛ در کف قیمت نشانه‌ی بازگشت صعودی است.',
    how: 'فروشندگان قیمت را خیلی پایین بردند ولی خریداران آن را تا نقطه‌ی بازشدن برگرداندند. مثل حرف T است.',
    use: 'در پایان روند نزولی و روی یک حمایت، به‌خصوص با حجم بالا، معتبرتر است. تأیید: کندل سبز بعدی.',
    candles: [..._trend(80, 50, 3), const _K(50, 52, 22, 51)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'دوجی سنگ قبر',
    en: 'Gravestone Doji',
    sig: _Sig.bear,
    short: 'سایه‌ی بالایی بلند و بدون سایه‌ی پایین؛ در سقف قیمت نشانه‌ی بازگشت نزولی است.',
    how: 'خریداران قیمت را بالا بردند ولی فروشندگان آن را تا نقطه‌ی بازشدن پایین کشیدند. شبیه حرف T وارونه است.',
    use: 'بعد از روند صعودی و نزدیک مقاومت هشدار می‌دهد که خریداران خسته شده‌اند. با کندل قرمز بعدی تأیید می‌شود.',
    candles: [..._trend(30, 60, 3), const _K(60, 92, 59, 60.5)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'چکش',
    en: 'Hammer',
    sig: _Sig.bull,
    short: 'بدنه‌ی کوچک بالای کندل و سایه‌ی پایینی بلند در انتهای روند نزولی؛ سیگنال برگشت صعودی.',
    how: 'فروشندگان قیمت را به‌شدت پایین بردند ولی خریداران وارد شدند و قیمت را تقریباً تا بالای بازه برگرداندند. سایه‌ی پایین حداقل دو برابر بدنه است.',
    use: 'فقط بعد از یک روند نزولی معنی دارد. ورود بعد از کندل تأییدکننده، حد ضرر زیر انتهای سایه‌ی چکش.',
    candles: [..._trend(85, 52, 3), const _K(50, 53, 26, 52)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'چکش معکوس',
    en: 'Inverted Hammer',
    sig: _Sig.bull,
    short: 'بدنه‌ی کوچک پایین کندل و سایه‌ی بالایی بلند در انتهای روند نزولی؛ احتمال برگشت صعودی.',
    how: 'خریداران برای اولین بار قیمت را بالا بردند ولی فروشندگان قیمت را برگرداندند. چون خریداران وارد شده‌اند، فشار فروش دارد کم می‌شود.',
    use: 'حتماً تأیید بگیر: کندل بعدی باید سبز باشد و بالاتر از بدنه‌ی چکش معکوس بسته شود. حد ضرر زیر کف کندل.',
    candles: [..._trend(85, 50, 3), const _K(36, 62, 35, 39)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'مرد به دار آویخته',
    en: 'Hanging Man',
    sig: _Sig.bear,
    short: 'شکل مثل چکش اما در انتهای روند صعودی؛ هشدار احتمال برگشت نزولی.',
    how: 'در اوج رشد، فروشندگان توانستند قیمت را پایین بکشند هرچند خریداران آن را برگرداندند. نشان می‌دهد فروشنده در بازار فعال شده است.',
    use: 'بدون تأیید نباید به آن اعتماد کرد. اگر کندل بعدی قرمز باشد و زیر بدنه بسته شود، هشدار قوی‌تر است.',
    candles: [..._trend(30, 62, 3), const _K(64, 65, 38, 62)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'ستاره‌ی دنباله‌دار',
    en: 'Shooting Star',
    sig: _Sig.bear,
    short: 'بدنه‌ی کوچک پایین و سایه‌ی بالایی بلند در اوج روند صعودی؛ سیگنال برگشت نزولی.',
    how: 'قیمت با شتاب بالا رفت ولی فروشندگان آن را تقریباً تا همان نقطه‌ی بازشدن برگرداندند؛ یعنی تلاش خریداران ناموفق بود.',
    use: 'روی مقاومت یا بعد از یک رشد طولانی معتبرتر است. تأیید: کندل قرمز بعدی. حد ضرر بالای سایه‌ی بلند.',
    candles: [..._trend(30, 62, 3), const _K(66, 92, 63, 64)],
    hi: [3, 3],
  ),
  _Lesson(
    fa: 'فرفره',
    en: 'Spinning Top',
    sig: _Sig.neutral,
    short: 'بدنه‌ی کوچک با سایه‌های تقریباً هم‌اندازه در بالا و پایین؛ بی‌تصمیمی بازار.',
    how: 'خریداران و فروشندگان هر دو تلاش کرده‌اند اما نتیجه تقریباً مساوی شده است. قدرت روند فعلی کم شده، ولی لزوماً برنمی‌گردد.',
    use: 'ادامه‌ی روند یا برگشت را کندل بعدی مشخص می‌کند. بیشتر برای شناخت «خستگی روند» کاربرد دارد.',
    candles: [..._trend(40, 55, 2), const _K(56, 72, 40, 59)],
    hi: [2, 2],
  ),
];

final List<_Lesson> _patternLessons = <_Lesson>[
  _Lesson(
    fa: 'الگوی پوشای صعودی',
    en: 'Bullish Engulfing',
    sig: _Sig.bull,
    short: 'یک کندل سبز بزرگ تمام بدنه‌ی کندل قرمز قبلی را می‌پوشاند.',
    how: 'بعد از روند نزولی، یک کندل نزولی کوچک می‌آید و بلافاصله کندل صعودی با بدنه‌ی بزرگ‌تر آن را کاملاً می‌پوشاند. یعنی خریداران ناگهان کنترل را از فروشندگان گرفته‌اند.',
    use: 'هرچه بدنه‌ی کندل دوم بزرگ‌تر و حجم آن بیشتر باشد سیگنال قوی‌تر است. ورود بالای سقف کندل دوم و حد ضرر زیر کف آن.',
    candles: [..._trend(86, 62, 3), const _K(60, 62, 52, 54), const _K(51, 70, 50, 68)],
    hi: [3, 4],
  ),
  _Lesson(
    fa: 'الگوی پوشای نزولی',
    en: 'Bearish Engulfing',
    sig: _Sig.bear,
    short: 'یک کندل قرمز بزرگ تمام بدنه‌ی کندل سبز قبلی را می‌پوشاند.',
    how: 'بعد از روند صعودی، کندل صعودی کوچکی می‌آید و بعد کندل نزولی بزرگ‌تر آن را می‌پوشاند. فروشندگان ناگهان کنترل را به دست می‌گیرند.',
    use: 'در اوج روند و نزدیک مقاومت معتبرتر است. ورود (فروش) زیر کف کندل دوم و حد ضرر بالای سقف آن.',
    candles: [..._trend(30, 56, 3), const _K(56, 66, 55, 64), const _K(66, 67, 50, 52)],
    hi: [3, 4],
  ),
  _Lesson(
    fa: 'الگوی هارامی صعودی',
    en: 'Bullish Harami',
    sig: _Sig.bull,
    short: 'کندل قرمز بلند و بعد کندل سبز کوچک داخل بدنه‌ی آن؛ ضعیف شدن فشار فروش.',
    how: 'کندل دوم کاملاً داخل بدنه‌ی کندل اول بسته می‌شود. فروشندگان قدرت قبل را ندارند، اما هنوز خریداران هم قاطع وارد نشده‌اند. «هارامی» یعنی باردار.',
    use: 'یک الگوی هشدار است نه سیگنال قطعی. تأیید با کندل سبز بعدی که بالاتر از سقف کندل اول بسته شود.',
    candles: [..._trend(92, 82, 2), const _K(82, 84, 50, 52), const _K(60, 70, 58, 68)],
    hi: [2, 3],
  ),
  _Lesson(
    fa: 'الگوی هارامی نزولی',
    en: 'Bearish Harami',
    sig: _Sig.bear,
    short: 'کندل سبز بلند و بعد کندل قرمز کوچک داخل بدنه‌ی آن؛ ضعیف شدن خریداران.',
    how: 'بعد از یک صعود قوی، کندل دوم کوچک می‌شود و داخل بدنه‌ی کندل اول می‌ماند. شتاب صعود کم شده و بازار مردد است.',
    use: 'تأیید: کندل قرمز بعدی که زیر کف کندل اول بسته شود. بدون تأیید ممکن است فقط یک استراحت باشد.',
    candles: [..._trend(28, 38, 2), const _K(38, 72, 36, 70), const _K(62, 68, 54, 58)],
    hi: [2, 3],
  ),
  _Lesson(
    fa: 'خط نافذ',
    en: 'Piercing Line',
    sig: _Sig.bull,
    short: 'بعد از کندل قرمز بلند، کندل سبز پایین‌تر باز می‌شود و بالاتر از نیمه‌ی آن بسته می‌شود.',
    how: 'کندل دوم با شکاف نزولی باز می‌شود ولی خریداران آن را بالا می‌برند و بیشتر از نصف بدنه‌ی کندل قرمز را پس می‌گیرند.',
    use: 'هرچه کندل سبز بیشتر از نصف بدنه‌ی قرمز را بپوشاند، سیگنال قوی‌تر است. اگر کامل بپوشاند، الگوی پوشای صعودی می‌شود.',
    candles: [..._trend(86, 70, 2), const _K(70, 72, 46, 48), const _K(40, 66, 38, 62)],
    hi: [2, 3],
  ),
  _Lesson(
    fa: 'ابر تیره',
    en: 'Dark Cloud Cover',
    sig: _Sig.bear,
    short: 'بعد از کندل سبز بلند، کندل قرمز بالاتر باز می‌شود و پایین‌تر از نیمه‌ی آن بسته می‌شود.',
    how: 'کندل دوم با شکاف صعودی باز می‌شود ولی فروشندگان قیمت را پایین می‌کشند و بخش بزرگی از کندل سبز را پس می‌گیرند. مثل ابری که روی بازار می‌افتد.',
    use: 'در اوج روند و نزدیک مقاومت معتبرتر است. تأیید با ادامه‌ی نزول در کندل بعدی.',
    candles: [..._trend(30, 44, 2), const _K(44, 70, 42, 68), const _K(74, 76, 50, 52)],
    hi: [2, 3],
  ),
  _Lesson(
    fa: 'ستاره‌ی صبحگاهی',
    en: 'Morning Star',
    sig: _Sig.bull,
    short: 'سه کندل: قرمز بلند، یک کندل کوچک (ستاره) و سبز بلند؛ برگشت صعودی در کف.',
    how: 'ابتدا فشار فروش شدید است، بعد ستاره‌ی کوچک نشان می‌دهد فروش متوقف شده و در پایان یک کندل سبز بلند خریداران را پیروز می‌کند.',
    use: 'اگر کندل سوم تا بالای نصف کندل اول بالا بیاید قوی‌تر است. حد ضرر زیر کف ستاره.',
    candles: [..._trend(92, 76, 2), const _K(76, 78, 50, 52), const _K(44, 48, 38, 46), const _K(50, 76, 48, 74)],
    hi: [2, 4],
  ),
  _Lesson(
    fa: 'ستاره‌ی عصرگاهی',
    en: 'Evening Star',
    sig: _Sig.bear,
    short: 'سه کندل: سبز بلند، یک کندل کوچک (ستاره) و قرمز بلند؛ برگشت نزولی در سقف.',
    how: 'ابتدا خریداران قوی‌اند، بعد ستاره‌ی کوچک نشان می‌دهد شتاب صعود تمام شده و کندل قرمز بلند فروشندگان را پیروز می‌کند.',
    use: 'برعکس ستاره‌ی صبحگاهی است. حد ضرر بالای سقف ستاره و ورود بعد از بسته شدن کندل سوم.',
    candles: [..._trend(28, 44, 2), const _K(44, 70, 42, 68), const _K(75, 79, 73, 77), const _K(72, 74, 46, 48)],
    hi: [2, 4],
  ),
  _Lesson(
    fa: 'سه سرباز سفید',
    en: 'Three White Soldiers',
    sig: _Sig.bull,
    short: 'سه کندل سبز پشت‌سرهم با بدنه‌ی بلند که هر کدام بالاتر از قبلی بسته می‌شود.',
    how: 'بعد از روند نزولی یا یک کف، خریداران سه روز یا سه کندل پیاپی قیمت را بالا می‌برند. هر کندل داخل بدنه‌ی قبلی باز می‌شود و در بالاترین حد بسته می‌شود.',
    use: 'اگر سایه‌ی بالایی کندل‌ها کوتاه باشد قوی‌تر است. بعد از رشد خیلی تند احتمال اصلاح هست.',
    candles: [..._trend(80, 48, 3), const _K(46, 58, 44, 56), const _K(54, 68, 52, 66), const _K(64, 80, 62, 78)],
    hi: [3, 5],
  ),
  _Lesson(
    fa: 'سه کلاغ سیاه',
    en: 'Three Black Crows',
    sig: _Sig.bear,
    short: 'سه کندل قرمز پشت‌سرهم با بدنه‌ی بلند که هر کدام پایین‌تر از قبلی بسته می‌شود.',
    how: 'بعد از روند صعودی، فروشندگان سه کندل متوالی قیمت را پایین می‌آورند و هر کدام نزدیک کف خودش بسته می‌شود.',
    use: 'نشانه‌ی قوی برگشت نزولی است، به‌خصوص در سقف قیمت. اگر بعد از ریزش زیاد بیاید ممکن است دیر شده باشد.',
    candles: [..._trend(30, 64, 3), const _K(66, 68, 54, 56), const _K(58, 60, 46, 48), const _K(50, 52, 38, 40)],
    hi: [3, 5],
  ),
  _Lesson(
    fa: 'روش‌های سه‌گانه‌ی صعودی',
    en: 'Rising Three Methods',
    sig: _Sig.bull,
    short: 'کندل سبز بلند، سه کندل اصلاحی کوچک داخل محدوده‌ی آن و دوباره کندل سبز بلند.',
    how: 'روند صعودی کمی استراحت می‌کند: سه کندل کوچک نزولی که بالاتر از کف کندل اول می‌مانند. بعد خریداران دوباره وارد می‌شوند و قیمت از سقف کندل اول بالاتر می‌رود.',
    use: 'الگوی ادامه‌دهنده است. شکست سقف کندل اول با حجم بالا، تأیید ادامه‌ی صعود است.',
    candles: [..._trend(20, 26, 2), const _K(26, 54, 24, 52), const _K(50, 52, 44, 45), const _K(46, 48, 40, 41), const _K(42, 44, 36, 37), const _K(40, 72, 38, 70)],
    hi: [2, 6],
  ),
  _Lesson(
    fa: 'روش‌های سه‌گانه‌ی نزولی',
    en: 'Falling Three Methods',
    sig: _Sig.bear,
    short: 'کندل قرمز بلند، سه کندل اصلاحی کوچک داخل محدوده‌ی آن و دوباره کندل قرمز بلند.',
    how: 'روند نزولی کمی نفس می‌گیرد: سه کندل کوچک سبز که از سقف کندل اول بالاتر نمی‌روند. بعد فروشندگان برمی‌گردند و قیمت از کف کندل اول پایین‌تر می‌رود.',
    use: 'الگوی ادامه‌دهنده است. شکست کف کندل اول با حجم بالا، تأیید ادامه‌ی نزول است.',
    candles: [..._trend(96, 90, 2), const _K(90, 92, 64, 66), const _K(68, 72, 66, 71), const _K(71, 75, 69, 74), const _K(74, 78, 72, 77), const _K(76, 78, 48, 50)],
    hi: [2, 6],
  ),
  _Lesson(
    fa: 'الگوی جزیره‌ی بازگشتی صعودی',
    en: 'Bullish Island Reversal',
    sig: _Sig.bull,
    short: 'چند کندل در کف که با یک شکاف نزولی و یک شکاف صعودی از بقیه جدا شده‌اند (مثل جزیره).',
    how: 'بعد از نزول، قیمت با شکاف پایین می‌آید و چند کندل در کف می‌سازد. سپس با یک شکاف صعودی بالا می‌پرد و کندل‌های جزیره تنها می‌مانند. یعنی همه‌ی فروشندگان کف را خالی کرده‌اند.',
    use: 'الگوی کمیاب ولی قدرتمند است. تأیید با ادامه‌ی صعود بعد از شکاف دوم و حد ضرر زیر کف جزیره.',
    candles: [const _K(88, 90, 80, 82), const _K(82, 84, 72, 74), const _K(72, 74, 62, 64), const _K(52, 56, 48, 50), const _K(50, 55, 47, 53), const _K(52, 56, 49, 51), const _K(66, 76, 64, 74), const _K(74, 84, 72, 82)],
    hi: [3, 5],
  ),
  _Lesson(
    fa: 'الگوی قلاب بازگشتی صعودی',
    en: 'Bullish Hook Reversal',
    sig: _Sig.bull,
    short: 'بعد از کندل‌های قرمز بلند، یک کندل سبز کوچک داخل بدنه‌ی آخرین کندل قرمز می‌آید و قیمت مثل قلاب بالا می‌رود.',
    how: 'فروشندگان در چند کندل پشت‌سرهم قیمت را پایین بردند. کندل کوچک سبز نشان می‌دهد فشار فروش تمام شده و کندل‌های بعد، قیمت را به سمت بالا می‌کشند.',
    use: 'ورود بعد از بسته شدن کندلی که بالاتر از سقف کندل قرمز آخر قرار بگیرد. حد ضرر زیر کف قلاب.',
    candles: [const _K(94, 96, 76, 78), const _K(78, 80, 56, 58), const _K(58, 60, 32, 34), const _K(38, 52, 36, 48), const _K(47, 64, 45, 62), const _K(60, 76, 58, 74)],
    hi: [2, 3],
  ),
  _Lesson(
    fa: 'الگوی سه شکاف (سن‌کو)',
    en: 'San-Ku Triple Gap',
    sig: _Sig.bear,
    short: 'سه شکاف صعودی پشت‌سرهم و بعد یک کندل قرمز بزرگ؛ نشانه‌ی خستگی روند صعودی.',
    how: 'قیمت چند بار با شکاف بالا می‌پرد و همه می‌خواهند بخرند. وقتی شکاف سوم هم پر می‌شود و کندل قرمز بزرگ می‌آید، خریداران خسته شده‌اند و فروشندگان وارد می‌شوند.',
    use: 'سه شکاف معمولاً نشانه‌ی طمع و اوج بازار است. بعد از کندل قرمز بزرگ، با حد ضرر بالای سقف آن به فکر خروج یا موضع فروش باش.',
    candles: [const _K(10, 14, 8, 13), const _K(18, 24, 17, 23), const _K(29, 37, 28, 36), const _K(42, 52, 41, 50), const _K(54, 56, 30, 32)],
    hi: [0, 4],
  ),
  _Lesson(
    fa: 'الگوی کیکر',
    en: 'Kicker Pattern',
    sig: _Sig.bull,
    short: 'شکاف شدید در جهت مخالف روند قبلی و ادامه‌ی همان جهت؛ از قوی‌ترین الگوهای بازگشتی.',
    how: 'کندل اول کوچک و در جهت روند است. کندل دوم با شکاف بزرگ در خلاف جهت باز می‌شود و تا پایان هم بر نمی‌گردد. معمولاً بعد از خبر یا اتفاق غیرمنتظره می‌افتد. اینجا نمونه‌ی صعودی را می‌بینی.',
    use: 'ورود در جهت کندل دوم و حد ضرر در شکاف. چون شکاف بزرگ است، ریسک را کم نگه دار.',
    candles: [..._trend(92, 60, 3), const _K(60, 62, 50, 52), const _K(64, 86, 63, 84)],
    hi: [3, 4],
  ),
  _Lesson(
    fa: 'انبرک کف',
    en: 'Tweezer Bottom',
    sig: _Sig.bull,
    short: 'دو کندل پشت‌سرهم با کف تقریباً برابر در انتهای روند نزولی.',
    how: 'قیمت دو بار به یک سطح یکسان می‌رسد و هر دو بار خریداران جلوی افت بیشتر را می‌گیرند. کندل اول قرمز و دوم سبز است.',
    use: 'هرچه این سطح قبلاً حمایت بوده باشد معتبرتر است. حد ضرر کمی زیر کف مشترک.',
    candles: [..._trend(80, 56, 3), const _K(54, 56, 40, 44), const _K(44, 58, 40, 56)],
    hi: [3, 4],
  ),
  _Lesson(
    fa: 'انبرک سقف',
    en: 'Tweezer Top',
    sig: _Sig.bear,
    short: 'دو کندل پشت‌سرهم با سقف تقریباً برابر در انتهای روند صعودی.',
    how: 'قیمت دو بار به یک سطح یکسان می‌رسد و هر دو بار فروشندگان مانع بالا رفتن بیشتر می‌شوند. کندل اول سبز و دوم قرمز است.',
    use: 'اگر این سطح قبلاً مقاومت بوده معتبرتر است. حد ضرر کمی بالای سقف مشترک.',
    candles: [..._trend(20, 50, 3), const _K(50, 66, 48, 62), const _K(62, 66, 46, 48)],
    hi: [3, 4],
  ),
];

// الگوهای نموداری ------------------------------------------------------------

final _Chart _hsChart = _Chart(
  pts: const [Offset(0, 28), Offset(0.12, 56), Offset(0.22, 42), Offset(0.38, 82), Offset(0.52, 42), Offset(0.66, 60), Offset(0.78, 40), Offset(0.9, 24), Offset(1, 10)],
  guides: const [_G(0.22, 42, 0.88, 42, gGold)],
  labels: const [_L(0.12, 56, 'شانه‌ی چپ'), _L(0.38, 82, 'سر'), _L(0.66, 60, 'شانه‌ی راست'), _L(0.37, 42, 'خط گردن', above: false)],
);

final _Chart _dtChart = _Chart(
  pts: const [Offset(0, 20), Offset(0.2, 72), Offset(0.4, 46), Offset(0.6, 72), Offset(0.78, 44), Offset(1, 18)],
  guides: const [_G(0.2, 72, 0.64, 72, _kRed), _G(0.2, 46, 0.9, 46, gGold)],
  labels: const [_L(0.2, 72, 'قله‌ی اول'), _L(0.6, 72, 'قله‌ی دوم'), _L(0.4, 46, 'خط گردن', above: false)],
);

final _Chart _ttChart = _Chart(
  pts: const [Offset(0, 15), Offset(0.14, 70), Offset(0.27, 44), Offset(0.42, 70), Offset(0.56, 44), Offset(0.7, 70), Offset(0.84, 42), Offset(1, 16)],
  guides: const [_G(0.14, 70, 0.74, 70, _kRed), _G(0.27, 44, 0.92, 44, gGold)],
  labels: const [_L(0.14, 70, 'قله ۱'), _L(0.42, 70, 'قله ۲'), _L(0.7, 70, 'قله ۳'), _L(0.41, 44, 'خط گردن', above: false)],
);

final _Chart _ascTriChart = _Chart(
  pts: const [Offset(0, 40), Offset(0.15, 80), Offset(0.3, 52), Offset(0.45, 80), Offset(0.6, 62), Offset(0.72, 80), Offset(0.82, 70), Offset(0.92, 86), Offset(1, 98)],
  guides: const [_G(0.15, 80, 0.8, 80, _kRed), _G(0, 42, 0.84, 70, _kGreen)],
  labels: const [_L(0.45, 80, 'مقاومت افقی'), _L(0.6, 62, 'کف‌های بالارونده', above: false), _L(1, 98, 'شکست')],
);

final _Chart _risingWedgeChart = _Chart(
  pts: const [Offset(0, 45), Offset(0.1, 60), Offset(0.2, 40), Offset(0.4, 72), Offset(0.55, 56), Offset(0.7, 84), Offset(0.82, 68), Offset(0.92, 48), Offset(1, 30)],
  guides: const [_G(0.1, 60, 0.74, 85, _kRed), _G(0.2, 40, 0.84, 69, _kGreen)],
  labels: const [_L(0.4, 72, 'خط بالایی'), _L(0.55, 56, 'خط پایینی', above: false), _L(1, 30, 'شکست به پایین', above: false)],
);

final _Chart _flagChart = _Chart(
  pts: const [Offset(0, 10), Offset(0.14, 36), Offset(0.26, 66), Offset(0.33, 57), Offset(0.4, 62), Offset(0.47, 52), Offset(0.54, 57), Offset(0.61, 47), Offset(0.66, 52), Offset(0.8, 68), Offset(1, 92)],
  guides: const [_G(0.26, 66, 0.7, 50.6, _kRed), _G(0.33, 57, 0.7, 44, _kGreen)],
  labels: const [_L(0.26, 66, 'میله'), _L(0.47, 52, 'پرچم', above: false), _L(1, 92, 'شکست')],
);

final List<_Lesson> _chartLessons = <_Lesson>[
  _Lesson(
    fa: 'الگوی فنجان و دسته',
    en: 'Cup and Handle',
    sig: _Sig.bull,
    short: 'شکل U (فنجان) و یک اصلاح کوچک (دسته)؛ الگوی ادامه‌دهنده‌ی صعودی.',
    how: 'قیمت به‌آرامی افت می‌کند، کفی گرد می‌سازد و دوباره به نزدیکی سقف قبلی برمی‌گردد (فنجان). بعد یک اصلاح کوچک و کم‌عمق می‌آید (دسته) که معمولاً کمتر از یک‌سوم عمق فنجان است.',
    use: 'ورود بعد از شکست خط مقاومت لبه‌ی فنجان همراه با افزایش حجم. حد ضرر زیر کف دسته. هدف تقریبی: عمق فنجان را به نقطه‌ی شکست اضافه کن.',
    chart: _Chart(
      pts: const [Offset(0, 80), Offset(0.08, 68), Offset(0.2, 45), Offset(0.36, 30), Offset(0.52, 32), Offset(0.66, 48), Offset(0.76, 70), Offset(0.82, 80), Offset(0.88, 69), Offset(0.93, 72), Offset(1, 94)],
      smooth: true,
      guides: const [_G(0, 80, 0.95, 80, _kRed)],
      labels: const [_L(0.36, 30, 'فنجان', above: false), _L(0.88, 69, 'دسته', above: false), _L(1, 94, 'شکست')],
    ),
  ),
  _Lesson(
    fa: 'الگوی سر و شانه',
    en: 'Head and Shoulders',
    sig: _Sig.bear,
    short: 'سه قله؛ قله‌ی وسط (سر) بلندتر از دو شانه است. الگوی بازگشتی نزولی.',
    how: 'بعد از روند صعودی، قیمت یک قله (شانه‌ی چپ)، سپس قله‌ی بلندتر (سر) و بعد قله‌ی پایین‌تر (شانه‌ی راست) می‌سازد. خطی که کف‌های بین قله‌ها را وصل می‌کند «خط گردن» است.',
    use: 'الگو با شکست رو به پایین خط گردن کامل می‌شود. هدف تقریبی: فاصله‌ی سر تا خط گردن را از نقطه‌ی شکست به سمت پایین جدا کن. حد ضرر بالای شانه‌ی راست.',
    chart: _hsChart,
  ),
  _Lesson(
    fa: 'الگوی سر و شانه‌ی معکوس',
    en: 'Inverse Head and Shoulders',
    sig: _Sig.bull,
    short: 'سه کف؛ کف وسط (سر) از دو شانه پایین‌تر است. الگوی بازگشتی صعودی.',
    how: 'بعد از روند نزولی، قیمت شانه‌ی چپ، سپس کف عمیق‌تر (سر) و بعد شانه‌ی راست را می‌سازد. خط گردن سقف‌های بین کف‌ها را وصل می‌کند.',
    use: 'با شکست رو به بالای خط گردن و حجم بیشتر تأیید می‌شود. هدف تقریبی: فاصله‌ی سر تا خط گردن را از نقطه‌ی شکست به بالا جدا کن. حد ضرر زیر شانه‌ی راست.',
    chart: _hsChart.flip(const []),
  ),
  _Lesson(
    fa: 'الگوی سقف دوقلو (M)',
    en: 'Double Top',
    sig: _Sig.bear,
    short: 'قیمت دو بار به یک سقف می‌رسد و نمی‌تواند از آن عبور کند؛ شکل حرف M.',
    how: 'خریداران دو بار قیمت را به یک سطح مقاومت می‌رسانند ولی هر دو بار فروشندگان آن را برمی‌گردانند. کف بین دو قله، خط گردن است.',
    use: 'ورود فروش با شکست خط گردن. هدف تقریبی: فاصله‌ی قله تا خط گردن به سمت پایین. حد ضرر بالای قله‌ها.',
    chart: _dtChart,
  ),
  _Lesson(
    fa: 'الگوی کف دوقلو (W)',
    en: 'Double Bottom',
    sig: _Sig.bull,
    short: 'قیمت دو بار به یک کف می‌رسد و بالا برمی‌گردد؛ شکل حرف W.',
    how: 'فروشندگان دو بار قیمت را به یک سطح حمایت می‌رسانند ولی هر دو بار خریداران جلوی افت را می‌گیرند. سقف بین دو کف، خط گردن است.',
    use: 'ورود خرید با شکست رو به بالای خط گردن. هدف تقریبی: فاصله‌ی کف تا خط گردن به سمت بالا. حد ضرر زیر کف‌ها.',
    chart: _dtChart.flip(const ['کف اول', 'کف دوم', 'خط گردن']),
  ),
  _Lesson(
    fa: 'الگوی سه سقف',
    en: 'Triple Top',
    sig: _Sig.bear,
    short: 'قیمت سه بار به یک سقف می‌رسد و نمی‌تواند عبور کند؛ مقاومت قوی‌تر از سقف دوقلو.',
    how: 'سه تلاش ناموفق برای شکستن یک مقاومت، فشار خریداران را فرسوده می‌کند. خط گردن کف‌های بین قله‌هاست.',
    use: 'با شکست خط گردن به پایین تأیید می‌شود. چون سه بار تست شده، این مقاومت معتبرتر است.',
    chart: _ttChart,
  ),
  _Lesson(
    fa: 'الگوی سه کف',
    en: 'Triple Bottom',
    sig: _Sig.bull,
    short: 'قیمت سه بار به یک کف می‌رسد و برمی‌گردد؛ حمایت بسیار قوی.',
    how: 'سه بار فروشندگان تلاش می‌کنند حمایت را بشکنند ولی ناموفق می‌مانند. خط گردن سقف‌های بین کف‌هاست.',
    use: 'با شکست خط گردن به بالا و افزایش حجم تأیید می‌شود. حد ضرر زیر کف‌ها.',
    chart: _ttChart.flip(const ['کف ۱', 'کف ۲', 'کف ۳', 'خط گردن']),
  ),
  _Lesson(
    fa: 'مثلث صعودی',
    en: 'Ascending Triangle',
    sig: _Sig.bull,
    short: 'سقف‌های هم‌سطح و کف‌های بالارونده؛ معمولاً رو به بالا شکسته می‌شود.',
    how: 'خریداران هر بار از سطح بالاتری وارد می‌شوند ولی فروشندگان در یک سطح ثابت مقاومت می‌کنند. فشار روی مقاومت زیاد می‌شود تا بشکند.',
    use: 'ورود بعد از بسته شدن کندل بالای مقاومت با حجم بالا. حد ضرر زیر آخرین کف. اگر به پایین شکست بخورد الگو شکست خورده است.',
    chart: _ascTriChart,
  ),
  _Lesson(
    fa: 'مثلث نزولی',
    en: 'Descending Triangle',
    sig: _Sig.bear,
    short: 'کف‌های هم‌سطح و سقف‌های پایین‌رونده؛ معمولاً رو به پایین شکسته می‌شود.',
    how: 'فروشندگان هر بار از سطح پایین‌تری وارد می‌شوند و خریداران فقط در یک سطح حمایت می‌ایستند. با هر تست، حمایت ضعیف‌تر می‌شود.',
    use: 'ورود فروش بعد از بسته شدن کندل زیر حمایت با حجم بالا. حد ضرر بالای آخرین سقف.',
    chart: _ascTriChart.flip(const ['حمایت افقی', 'سقف‌های پایین‌رونده', 'شکست']),
  ),
  _Lesson(
    fa: 'مثلث متقارن',
    en: 'Symmetrical Triangle',
    sig: _Sig.neutral,
    short: 'دو خط همگرا؛ فشردگی نوسان و آماده‌ی یک حرکت بزرگ.',
    how: 'سقف‌ها پایین‌تر و کف‌ها بالاتر می‌شوند و نوسان قیمت کم می‌شود. بازار انرژی جمع می‌کند تا در یکی از دو جهت بشکند.',
    use: 'جهت شکست معمولاً در جهت روند قبلی است ولی تضمینی نیست. منتظر بسته شدن کندل بیرون مثلث با حجم بالا بمان تا شکست کاذب نخوری.',
    chart: _Chart(
      pts: const [Offset(0, 50), Offset(0.1, 85), Offset(0.22, 35), Offset(0.36, 75), Offset(0.48, 43), Offset(0.6, 66), Offset(0.7, 50), Offset(0.78, 62), Offset(0.9, 80), Offset(1, 94)],
      guides: const [_G(0.1, 85, 0.74, 60.6, _kRed), _G(0.22, 35, 0.74, 51, _kGreen)],
      labels: const [_L(0.36, 75, 'مقاومت'), _L(0.48, 43, 'حمایت', above: false), _L(1, 94, 'شکست')],
    ),
  ),
  _Lesson(
    fa: 'گوه‌ی صعودی',
    en: 'Rising Wedge',
    sig: _Sig.bear,
    short: 'کانال بالارونده‌ی همگرا؛ با وجود صعود، قدرت خریداران کم می‌شود و معمولاً رو به پایین می‌شکند.',
    how: 'سقف‌ها و کف‌ها هر دو بالا می‌روند اما کف‌ها سریع‌تر بالا می‌آیند و دو خط به هم نزدیک می‌شوند. یعنی دامنه‌ی صعود کم می‌شود.',
    use: 'ورود فروش با شکست خط پایینی گوه. حد ضرر بالای آخرین سقف.',
    chart: _risingWedgeChart,
  ),
  _Lesson(
    fa: 'گوه‌ی نزولی',
    en: 'Falling Wedge',
    sig: _Sig.bull,
    short: 'کانال پایین‌رونده‌ی همگرا؛ با وجود نزول، فشار فروش کم می‌شود و معمولاً رو به بالا می‌شکند.',
    how: 'سقف‌ها و کف‌ها هر دو پایین می‌آیند اما سقف‌ها سریع‌تر پایین می‌آیند و دو خط به هم نزدیک می‌شوند. یعنی فروشندگان خسته می‌شوند.',
    use: 'ورود خرید با شکست خط بالایی گوه و حجم بیشتر. حد ضرر زیر آخرین کف.',
    chart: _risingWedgeChart.flip(const ['خط پایینی', 'خط بالایی', 'شکست به بالا']),
  ),
  _Lesson(
    fa: 'پرچم صعودی',
    en: 'Bull Flag',
    sig: _Sig.bull,
    short: 'حرکت سریع صعودی (میله) و بعد یک کانال کوچک نزولی (پرچم)؛ ادامه‌ی صعود.',
    how: 'بعد از جهش تند قیمت، بازار کمی استراحت می‌کند و در یک کانال باریک و کمی نزولی اصلاح می‌شود. بعد دوباره در جهت میله حرکت می‌کند.',
    use: 'ورود با شکست بالای کانال. هدف تقریبی: طول میله را به نقطه‌ی شکست اضافه کن. حد ضرر زیر کف پرچم.',
    chart: _flagChart,
  ),
  _Lesson(
    fa: 'پرچم نزولی',
    en: 'Bear Flag',
    sig: _Sig.bear,
    short: 'ریزش سریع (میله) و بعد یک کانال کوچک صعودی (پرچم)؛ ادامه‌ی نزول.',
    how: 'بعد از افت تند قیمت، بازار کمی بالا می‌آید و در یک کانال باریک و کمی صعودی نفس می‌گیرد. بعد دوباره در جهت ریزش ادامه می‌دهد.',
    use: 'ورود فروش با شکست پایین کانال. هدف تقریبی: طول میله به سمت پایین از نقطه‌ی شکست. حد ضرر بالای سقف پرچم.',
    chart: _flagChart.flip(const []),
  ),
  _Lesson(
    fa: 'پرچم سه‌گوش',
    en: 'Pennant',
    sig: _Sig.neutral,
    short: 'مثل پرچم، اما به شکل مثلث کوچک همگرا بعد از یک حرکت تند.',
    how: 'بعد از جهش یا ریزش ناگهانی (میله)، نوسان‌ها کم و کم‌تر می‌شود و یک مثلث کوچک می‌سازد. معمولاً قیمت در همان جهت میله ادامه می‌دهد. اینجا نمونه‌ی صعودی را می‌بینی.',
    use: 'ورود با شکست مثلث در جهت میله و حجم بیشتر. چون الگو کوتاه‌مدت است، حد ضرر را نزدیک نگه دار.',
    chart: _Chart(
      pts: const [Offset(0, 10), Offset(0.28, 74), Offset(0.34, 58), Offset(0.4, 69), Offset(0.46, 60), Offset(0.52, 65), Offset(0.57, 61), Offset(0.7, 76), Offset(1, 98)],
      guides: const [_G(0.28, 74, 0.6, 62.2, _kRed), _G(0.34, 58, 0.6, 61.5, _kGreen)],
      labels: const [_L(0.28, 74, 'میله'), _L(0.46, 60, 'مثلث کوچک', above: false), _L(1, 98, 'شکست')],
    ),
  ),
  _Lesson(
    fa: 'مستطیل (رنج)',
    en: 'Rectangle',
    sig: _Sig.neutral,
    short: 'قیمت بین یک حمایت و مقاومت افقی نوسان می‌کند؛ جهت شکست تصمیم می‌گیرد.',
    how: 'خریداران در حمایت و فروشندگان در مقاومت قدرت دارند و قیمت مدتی بین این دو سطح می‌چرخد. هرچه بیشتر تست شوند، شکست آن‌ها مهم‌تر است.',
    use: 'می‌توانی داخل رنج از حمایت تا مقاومت معامله کنی یا منتظر شکست بمانی. شکست معتبر یعنی بسته شدن کندل بیرون از رنج با حجم بالا.',
    chart: _Chart(
      pts: const [Offset(0, 25), Offset(0.12, 70), Offset(0.25, 40), Offset(0.38, 70), Offset(0.5, 40), Offset(0.62, 70), Offset(0.72, 42), Offset(0.85, 76), Offset(1, 92)],
      guides: const [_G(0.12, 70, 0.76, 70, _kRed), _G(0.25, 40, 0.76, 40, _kGreen)],
      labels: const [_L(0.38, 70, 'مقاومت'), _L(0.5, 40, 'حمایت', above: false), _L(1, 92, 'شکست')],
    ),
  ),
];
