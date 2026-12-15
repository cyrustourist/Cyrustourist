import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'trade_models.dart';
import 'trade_texts.dart';
import 'trade_theme.dart';

/// عرض نوار ابزار ترسیم در سمت چپ نمودار
const double kDrawBarW = 40;

enum DrawTool { pan, select, trend, ray, hline, vline, channel, fib, rect, measure, eraser }

enum DrawKind { trend, ray, hline, vline, channel, fib, rect, measure }

const List<Color> kDrawColors = <Color>[
  Color(0xff00e676), // سبز
  Color(0xff00e5ff), // فیروزه‌ای
  Color(0xffff1744), // قرمز
  Color(0xffffd600), // زرد پررنگ
  Color(0xffffffff), // سفید
  Color(0xffff9100), // نارنجی
  Color(0xffd500f9), // بنفش
  Color(0xff2979ff), // آبی
];

const List<double> kFibLevels = <double>[0, 0.236, 0.382, 0.5, 0.618, 0.786, 1];

DrawKind? _kindOf(DrawTool t) {
  switch (t) {
    case DrawTool.trend:
      return DrawKind.trend;
    case DrawTool.ray:
      return DrawKind.ray;
    case DrawTool.hline:
      return DrawKind.hline;
    case DrawTool.vline:
      return DrawKind.vline;
    case DrawTool.channel:
      return DrawKind.channel;
    case DrawTool.fib:
      return DrawKind.fib;
    case DrawTool.rect:
      return DrawKind.rect;
    case DrawTool.measure:
      return DrawKind.measure;
    default:
      return null;
  }
}

String _toolKey(DrawTool t) {
  switch (t) {
    case DrawTool.pan:
      return 'd_pan';
    case DrawTool.select:
      return 'd_select';
    case DrawTool.trend:
      return 'd_trend';
    case DrawTool.ray:
      return 'd_ray';
    case DrawTool.hline:
      return 'd_hline';
    case DrawTool.vline:
      return 'd_vline';
    case DrawTool.channel:
      return 'd_channel';
    case DrawTool.fib:
      return 'd_fib';
    case DrawTool.rect:
      return 'd_rect';
    case DrawTool.measure:
      return 'd_measure';
    case DrawTool.eraser:
      return 'd_eraser';
  }
}

/// وضعیت رابط ترسیم (ابزار فعال و رنگ خط) که بین نمودار عادی و تمام‌صفحه مشترک است.
class DrawUi extends ChangeNotifier {
  DrawUi._();
  static final DrawUi i = DrawUi._();
  static const String _pref = 'cyrus_trade_draw_color_v1';

  DrawTool tool = DrawTool.pan;
  int color = 0xff00e676;
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final c = p.getInt(_pref);
      if (c != null) {
        color = c;
        notifyListeners();
      }
    } catch (_) {}
  }

  void setTool(DrawTool t) {
    tool = t;
    notifyListeners();
  }

  Future<void> setColor(int c) async {
    color = c;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_pref, c);
    } catch (_) {}
  }
}

/// یک ترسیم. زمان (t) و قیمت (p) مطلق‌اند؛ پس با عوض شدن بازه‌ی زمانی هم سر جای خود می‌مانند.
class DrawObj {
  DrawObj({
    required this.id,
    required this.kind,
    required this.color,
    this.t1 = 0,
    this.p1 = 0,
    this.t2 = 0,
    this.p2 = 0,
    this.off = 0,
  });

  final String id;
  final DrawKind kind;
  int color;
  double t1, p1, t2, p2;

  /// فقط کانال: فاصله‌ی قیمتی خط موازی از خط اصلی
  double off;

  Map<String, dynamic> toJson() => <String, dynamic>{'i': id, 'k': kind.index, 'c': color, 't1': t1, 'p1': p1, 't2': t2, 'p2': p2, 'o': off};

  static DrawObj? fromJson(dynamic j) {
    if (j is! Map) return null;
    final k = (j['k'] as num?)?.toInt() ?? -1;
    if (k < 0 || k >= DrawKind.values.length) return null;
    double d(dynamic x) => (x as num?)?.toDouble() ?? 0;
    return DrawObj(
      id: (j['i'] ?? '').toString(),
      kind: DrawKind.values[k],
      color: (j['c'] as num?)?.toInt() ?? 0xff00e676,
      t1: d(j['t1']),
      p1: d(j['p1']),
      t2: d(j['t2']),
      p2: d(j['p2']),
      off: d(j['o']),
    );
  }
}

/// ترسیم‌های هر نماد (ذخیره‌شده در گوشی)
class DrawStore extends ChangeNotifier {
  DrawStore._(this.sym);
  final String sym;
  static final Map<String, DrawStore> _all = <String, DrawStore>{};

  static DrawStore of(String sym) {
    var s = _all[sym];
    if (s == null) {
      s = DrawStore._(sym);
      _all[sym] = s;
      s._load();
    }
    return s;
  }

  final List<DrawObj> items = <DrawObj>[];
  String? selected;
  DrawObj? preview;
  final List<String> _undo = <String>[];
  int _seq = 0;

  String get _key => 'cyrus_trade_draw_v1_$sym';

  String newId() => '${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  DrawObj? get sel {
    final id = selected;
    if (id == null) return null;
    for (final o in items) {
      if (o.id == id) return o;
    }
    return null;
  }

  bool get canUndo => _undo.isNotEmpty;

  String _dump() => jsonEncode(<dynamic>[for (final o in items) o.toJson()]);

  void _restore(String s) {
    items.clear();
    try {
      final j = jsonDecode(s);
      if (j is List) {
        for (final e in j) {
          final o = DrawObj.fromJson(e);
          if (o != null) items.add(o);
        }
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      if (s != null && s.isNotEmpty) {
        _restore(s);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, _dump());
    } catch (_) {}
  }

  void beginEdit() {
    _undo.add(_dump());
    if (_undo.length > 30) _undo.removeAt(0);
  }

  void add(DrawObj o) {
    beginEdit();
    items.add(o);
    selected = o.id;
    save();
    notifyListeners();
  }

  void remove(String id) {
    beginEdit();
    items.removeWhere((o) => o.id == id);
    if (selected == id) selected = null;
    save();
    notifyListeners();
  }

  void clear() {
    if (items.isEmpty) return;
    beginEdit();
    items.clear();
    selected = null;
    save();
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _restore(_undo.removeLast());
    selected = null;
    save();
    notifyListeners();
  }

  void changed() => notifyListeners();

  void select(String? id) {
    if (selected == id) return;
    selected = id;
    notifyListeners();
  }

  void setPreview(DrawObj? o) {
    preview = o;
    notifyListeners();
  }
}

/// تبدیل بین (زمان، قیمت) و مختصات صفحه، دقیقاً مطابق نقاش نمودار
class DrawGeo {
  DrawGeo({required this.c, required this.from, required this.to, required this.w, required this.h, required this.lo, required this.hi});
  final List<Candle> c;
  final int from, to;
  final double w, h, lo, hi;

  double get step => w / math.max(1, to - from);
  double get dt => c.length > 1 ? (c.last.t - c.first.t) / (c.length - 1) : 60000.0;

  double idxOfTime(double t) {
    final n = c.length;
    if (n == 0) return 0;
    if (n == 1 || t <= c.first.t) return (t - c.first.t) / dt;
    if (t >= c.last.t) return (n - 1) + (t - c.last.t) / dt;
    var a = 0, b = n - 1;
    while (b - a > 1) {
      final m = (a + b) >> 1;
      if (c[m].t <= t) {
        a = m;
      } else {
        b = m;
      }
    }
    final span = (c[b].t - c[a].t).toDouble();
    return a + (span <= 0 ? 0.0 : (t - c[a].t) / span);
  }

  double timeOfIdx(double idx) {
    final n = c.length;
    if (n == 0) return 0;
    if (n == 1 || idx <= 0) return c.first.t + idx * dt;
    if (idx >= n - 1) return c.last.t + (idx - (n - 1)) * dt;
    final i = idx.floor();
    final f = idx - i;
    return c[i].t + (c[i + 1].t - c[i].t) * f;
  }

  double xOf(double t) => step * (idxOfTime(t) - from) + step / 2;
  double yOf(double p) => h - (p - lo) / (hi - lo) * h;
  double tOfX(double x) => timeOfIdx(from + (x - step / 2) / step);
  double pOfY(double y) => lo + (h - y) / h * (hi - lo);
}

Offset _pa(DrawGeo g, DrawObj o) => Offset(g.xOf(o.t1), g.yOf(o.p1));
Offset _pb(DrawGeo g, DrawObj o) => Offset(g.xOf(o.t2), g.yOf(o.p2));
Offset _ca(DrawGeo g, DrawObj o) => Offset(g.xOf(o.t1), g.yOf(o.p1 + o.off));
Offset _cb(DrawGeo g, DrawObj o) => Offset(g.xOf(o.t2), g.yOf(o.p2 + o.off));

Offset _rayEnd(DrawGeo g, Offset a, Offset b) {
  final dx = b.dx - a.dx;
  if (dx.abs() < 0.5) return b;
  final ex = dx > 0 ? g.w : 0.0;
  final k = (ex - a.dx) / dx;
  return Offset(ex, a.dy + (b.dy - a.dy) * k);
}

/// دسته‌های ویرایش (نقاط قابل کشیدن) یک ترسیم
List<Offset> drawAnchors(DrawGeo g, DrawObj o) {
  if (o.kind == DrawKind.hline) return <Offset>[Offset(g.w - 26, g.yOf(o.p1))];
  if (o.kind == DrawKind.vline) return <Offset>[Offset(g.xOf(o.t1), 26)];
  if (o.kind == DrawKind.channel) {
    final a2 = _ca(g, o), b2 = _cb(g, o);
    return <Offset>[_pa(g, o), _pb(g, o), Offset((a2.dx + b2.dx) / 2, (a2.dy + b2.dy) / 2)];
  }
  return <Offset>[_pa(g, o), _pb(g, o)];
}

double _segDist(Offset p, Offset a, Offset b) {
  final dx = b.dx - a.dx, dy = b.dy - a.dy;
  final l2 = dx * dx + dy * dy;
  if (l2 < 1e-6) return (p - a).distance;
  var t = ((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / l2;
  t = t.clamp(0.0, 1.0).toDouble();
  return (p - Offset(a.dx + dx * t, a.dy + dy * t)).distance;
}

/// فاصله‌ی نقطه‌ی لمس تا نزدیک‌ترین بخش ترسیم (برای انتخاب و پاک‌کن)
double drawDist(DrawGeo g, DrawObj o, Offset pt) {
  final a = _pa(g, o), b = _pb(g, o);
  switch (o.kind) {
    case DrawKind.trend:
    case DrawKind.measure:
      return _segDist(pt, a, b);
    case DrawKind.ray:
      return _segDist(pt, a, _rayEnd(g, a, b));
    case DrawKind.hline:
      return (pt.dy - g.yOf(o.p1)).abs();
    case DrawKind.vline:
      return (pt.dx - g.xOf(o.t1)).abs();
    case DrawKind.channel:
      return math.min(_segDist(pt, a, b), _segDist(pt, _ca(g, o), _cb(g, o)));
    case DrawKind.fib:
      var best = _segDist(pt, a, b);
      final left = math.min(a.dx, b.dx) - 10;
      if (pt.dx >= left) {
        for (final l in kFibLevels) {
          final y = g.yOf(o.p2 + (o.p1 - o.p2) * l);
          best = math.min(best, (pt.dy - y).abs());
        }
      }
      return best;
    case DrawKind.rect:
      final r = Rect.fromPoints(a, b);
      final tl = r.topLeft, tr = r.topRight, bl = r.bottomLeft, br = r.bottomRight;
      var d = math.min(math.min(_segDist(pt, tl, tr), _segDist(pt, tr, br)), math.min(_segDist(pt, br, bl), _segDist(pt, bl, tl)));
      if (r.contains(pt)) d = math.min(d, 12.0);
      return d;
  }
}

void _setAnchor(DrawObj o, int idx, Offset pt, DrawGeo g) {
  final t = g.tOfX(pt.dx), p = g.pOfY(pt.dy);
  if (o.kind == DrawKind.hline) {
    o.p1 = p;
  } else if (o.kind == DrawKind.vline) {
    o.t1 = t;
  } else if (o.kind == DrawKind.channel && idx == 2) {
    o.off = p - (o.p1 + o.p2) / 2;
  } else if (idx == 0) {
    o.t1 = t;
    o.p1 = p;
  } else {
    o.t2 = t;
    o.p2 = p;
  }
}

void _shiftObj(DrawObj o, Offset d, DrawGeo g) {
  final dIdx = d.dx / g.step;
  final dp = -d.dy / g.h * (g.hi - g.lo);
  if (o.kind == DrawKind.hline) {
    o.p1 += dp;
    return;
  }
  o.t1 = g.timeOfIdx(g.idxOfTime(o.t1) + dIdx);
  if (o.kind == DrawKind.vline) return;
  o.t2 = g.timeOfIdx(g.idxOfTime(o.t2) + dIdx);
  o.p1 += dp;
  o.p2 += dp;
}

// ---------------------------------------------------------------------------
// نقاش
// ---------------------------------------------------------------------------

void _dash(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 7, double gap = 5}) {
  final len = (b - a).distance;
  if (len < 1) return;
  final dir = (b - a) / len;
  var d = 0.0;
  while (d < len) {
    final e = math.min(d + dash, len);
    canvas.drawLine(a + dir * d, a + dir * e, paint);
    d += dash + gap;
  }
}

void _label(Canvas canvas, String s, Offset at, Color bg, {double size = 10.5, bool alignRight = false}) {
  final fg = bg.computeLuminance() > 0.4 ? const Color(0xff04160f) : Colors.white;
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(color: fg, fontSize: size, fontWeight: FontWeight.w800)),
    textDirection: TextDirection.ltr,
  )..layout();
  final left = alignRight ? at.dx - tp.width - 8 : at.dx;
  final r = Rect.fromLTWH(left, at.dy, tp.width + 8, tp.height + 4);
  canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)), Paint()..color = bg);
  tp.paint(canvas, Offset(r.left + 4, r.top + 2));
}

void _plain(Canvas canvas, String s, Offset at, Color color, {double size = 10}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, at);
}

class DrawPainter extends CustomPainter {
  DrawPainter({required this.store, required this.geoOf, required Listenable repaint}) : super(repaint: repaint);

  final DrawStore store;
  final DrawGeo Function() geoOf;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geoOf();
    if (g.c.length < 2 || g.hi <= g.lo || g.to <= g.from) return;
    final all = <DrawObj>[...store.items];
    final pv = store.preview;
    if (pv != null) all.add(pv);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, g.w, size.height));
    for (final o in all) {
      _paintObj(canvas, g, o, o.id == store.selected && !identical(o, pv), size);
    }
    canvas.restore();

    // برچسب قیمت خط افقی روی محور
    for (final o in all) {
      if (o.kind != DrawKind.hline) continue;
      final y = g.yOf(o.p1);
      if (y < 0 || y > g.h) continue;
      _label(canvas, fmtPrice(o.p1), Offset(size.width, y - 9), Color(o.color), size: 10, alignRight: true);
    }
  }

  void _paintObj(Canvas canvas, DrawGeo g, DrawObj o, bool selected, Size size) {
    final col = Color(o.color);
    final stroke = Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 2.8 : 2.0
      ..strokeCap = StrokeCap.round;
    final a = _pa(g, o), b = _pb(g, o);

    switch (o.kind) {
      case DrawKind.trend:
        canvas.drawLine(a, b, stroke);
        break;
      case DrawKind.ray:
        canvas.drawLine(a, _rayEnd(g, a, b), stroke);
        break;
      case DrawKind.hline:
        final y = g.yOf(o.p1);
        canvas.drawLine(Offset(0, y), Offset(g.w, y), stroke);
        break;
      case DrawKind.vline:
        final x = g.xOf(o.t1);
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), stroke);
        break;
      case DrawKind.channel:
        final a2 = _ca(g, o), b2 = _cb(g, o);
        final fill = Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b2.dx, b2.dy)
          ..lineTo(a2.dx, a2.dy)
          ..close();
        canvas.drawPath(fill, Paint()..color = col.withValues(alpha: 0.12));
        canvas.drawLine(a, b, stroke);
        canvas.drawLine(a2, b2, stroke);
        _dash(canvas, Offset((a.dx + a2.dx) / 2, (a.dy + a2.dy) / 2), Offset((b.dx + b2.dx) / 2, (b.dy + b2.dy) / 2), Paint()..color = col.withValues(alpha: 0.7)..strokeWidth = 1.2);
        break;
      case DrawKind.fib:
        final left = math.min(a.dx, b.dx);
        _dash(canvas, a, b, Paint()..color = col.withValues(alpha: 0.7)..strokeWidth = 1.2);
        double? prevY;
        for (var i = 0; i < kFibLevels.length; i++) {
          final l = kFibLevels[i];
          final price = o.p2 + (o.p1 - o.p2) * l;
          final y = g.yOf(price);
          if (prevY != null) {
            canvas.drawRect(Rect.fromLTRB(left, math.min(prevY, y), g.w, math.max(prevY, y)), Paint()..color = col.withValues(alpha: i.isOdd ? 0.05 : 0.10));
          }
          prevY = y;
          canvas.drawLine(Offset(left, y), Offset(g.w, y), Paint()..color = col.withValues(alpha: 0.9)..strokeWidth = selected ? 1.8 : 1.3);
          _plain(canvas, '${l == 0 ? '0' : (l == 1 ? '1' : l.toString())}  ${fmtPrice(price)}', Offset(left + 4, y - 13), col, size: 10);
        }
        break;
      case DrawKind.rect:
        final r = Rect.fromPoints(a, b);
        canvas.drawRect(r, Paint()..color = col.withValues(alpha: 0.14));
        canvas.drawRect(r, stroke);
        break;
      case DrawKind.measure:
        final dp = o.p2 - o.p1;
        final mc = dp >= 0 ? const Color(0xff00e676) : const Color(0xffff1744);
        final ms = Paint()
          ..color = mc
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 2.8 : 2.0
          ..strokeCap = StrokeCap.round;
        canvas.drawRect(Rect.fromPoints(a, b), Paint()..color = mc.withValues(alpha: 0.10));
        canvas.drawLine(a, b, ms);
        // سر پیکان
        final len = (b - a).distance;
        if (len > 10) {
          final dir = (b - a) / len;
          final n = Offset(-dir.dy, dir.dx);
          final tip = b;
          final p1 = tip - dir * 10 + n * 5;
          final p2 = tip - dir * 10 - n * 5;
          canvas.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(p1.dx, p1.dy)..lineTo(p2.dx, p2.dy)..close(), Paint()..color = mc);
        }
        final pct = o.p1 == 0 ? 0.0 : dp / o.p1 * 100;
        final bars = (g.idxOfTime(o.t2) - g.idxOfTime(o.t1)).abs().round();
        final txt = '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%   ${dp >= 0 ? '+' : '-'}${fmtPrice(dp.abs())}   $bars ${TT.t('d_bars')}';
        final ly = (b.dy + (dp >= 0 ? -30 : 8)).clamp(2.0, size.height - 24).toDouble();
        final lx = (b.dx - 60).clamp(2.0, math.max(2.0, g.w - 150)).toDouble();
        _label(canvas, txt, Offset(lx, ly), mc, size: 10.5);
        break;
    }

    if (selected) {
      for (final h in drawAnchors(g, o)) {
        canvas.drawCircle(h, 9, Paint()..color = const Color(0xff06121d));
        canvas.drawCircle(h, 9, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 2.6);
        canvas.drawCircle(h, 3.2, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant DrawPainter o) => true;
}

// ---------------------------------------------------------------------------
// لایه‌ی لمس (فقط وقتی یک ابزار ترسیم/انتخاب/پاک‌کن فعال است)
// ---------------------------------------------------------------------------

class DrawTouchLayer extends StatefulWidget {
  const DrawTouchLayer({
    super.key,
    required this.store,
    required this.geoOf,
    required this.onTouch,
    required this.freeze,
    required this.unfreeze,
  });

  final DrawStore store;
  final DrawGeo Function() geoOf;
  final void Function(bool) onTouch;
  final VoidCallback freeze;
  final VoidCallback unfreeze;

  @override
  State<DrawTouchLayer> createState() => _DrawTouchLayerState();
}

class _DrawTouchLayerState extends State<DrawTouchLayer> {
  int? _ptr;
  int _mode = 0; // 0 هیچ، 1 ساخت، 2 جابه‌جایی دسته، 3 جابه‌جایی کل ترسیم
  int _anchor = -1;
  Offset _start = Offset.zero;
  Offset _last = Offset.zero;
  bool _moved = false;
  DrawObj? _cur;

  @override
  void dispose() {
    if (_ptr != null) {
      widget.store.setPreview(null);
      widget.unfreeze();
      widget.onTouch(false);
    }
    super.dispose();
  }

  DrawObj? _pick(DrawGeo g, Offset pt) {
    DrawObj? best;
    var bd = 24.0;
    for (final o in widget.store.items.reversed) {
      final d = drawDist(g, o, pt);
      if (d < bd) {
        bd = d;
        best = o;
      }
    }
    return best;
  }

  void _down(PointerDownEvent e) {
    if (_ptr != null) return;
    _ptr = e.pointer;
    _moved = false;
    _start = e.localPosition;
    _last = e.localPosition;
    _mode = 0;
    _anchor = -1;
    _cur = null;
    widget.onTouch(true);
    widget.freeze();

    final ui = DrawUi.i;
    final st = widget.store;
    final g = widget.geoOf();
    final pt = e.localPosition;

    if (ui.tool == DrawTool.select) {
      final s = st.sel;
      if (s != null) {
        final hs = drawAnchors(g, s);
        for (var i = 0; i < hs.length; i++) {
          if ((hs[i] - pt).distance <= 30) {
            _anchor = i;
            _mode = 2;
            return;
          }
        }
      }
      final hit = _pick(g, pt);
      if (hit != null) {
        st.select(hit.id);
        _mode = 3;
      } else {
        st.select(null);
      }
    } else if (ui.tool == DrawTool.eraser) {
      final hit = _pick(g, pt);
      if (hit != null) st.remove(hit.id);
    } else {
      final kind = _kindOf(ui.tool);
      if (kind != null) {
        final t = g.tOfX(pt.dx), p = g.pOfY(pt.dy);
        _cur = DrawObj(id: st.newId(), kind: kind, color: ui.color, t1: t, p1: p, t2: t, p2: p);
        _mode = 1;
        st.setPreview(_cur);
      }
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _ptr) return;
    final pt = e.localPosition;
    if (!_moved && (pt - _start).distance < 3) return;
    final st = widget.store;
    final g = widget.geoOf();
    if (_mode == 1) {
      final c = _cur;
      if (c == null) return;
      _moved = true;
      c.t2 = g.tOfX(pt.dx);
      c.p2 = g.pOfY(pt.dy);
      st.changed();
    } else if (_mode == 2) {
      final s = st.sel;
      if (s == null) return;
      if (!_moved) {
        st.beginEdit();
        _moved = true;
      }
      _setAnchor(s, _anchor, pt, g);
      st.changed();
    } else if (_mode == 3) {
      final s = st.sel;
      if (s == null) return;
      if (!_moved) {
        st.beginEdit();
        _moved = true;
      }
      _shiftObj(s, pt - _last, g);
      st.changed();
    }
    _last = pt;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _ptr) return;
    final st = widget.store;
    if (_mode == 1) {
      final c = _cur;
      final g = widget.geoOf();
      st.setPreview(null);
      if (c != null) {
        final single = c.kind == DrawKind.hline || c.kind == DrawKind.vline;
        final len = (g.xOf(c.t2) - g.xOf(c.t1)).abs() + (g.yOf(c.p2) - g.yOf(c.p1)).abs();
        if (single || len > 14) {
          if (c.kind == DrawKind.channel) c.off = (g.hi - g.lo) * 0.12;
          st.add(c);
          DrawUi.i.setTool(DrawTool.select);
        }
      }
    } else if ((_mode == 2 || _mode == 3) && _moved) {
      st.save();
    }
    _ptr = null;
    _mode = 0;
    _cur = null;
    _anchor = -1;
    widget.unfreeze();
    widget.onTouch(false);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
    );
  }
}

// ---------------------------------------------------------------------------
// نوار ابزار سمت چپ
// ---------------------------------------------------------------------------

Future<void> showDrawColorPicker(BuildContext context, {DrawStore? store, DrawObj? target}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: gPanel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => Directionality(
      textDirection: gDir,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(TT.t('d_color'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final c in kDrawColors)
                  GestureDetector(
                    onTap: () {
                      final v = c.toARGB32();
                      DrawUi.i.setColor(v);
                      final tg = target;
                      final st = store;
                      if (tg != null && st != null) {
                        st.beginEdit();
                        tg.color = v;
                        st.changed();
                        st.save();
                      }
                      Navigator.of(ctx).pop();
                    },
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(color: (target?.color ?? DrawUi.i.color) == c.toARGB32() ? Colors.white : const Color(0xff3d7391), width: 3),
                      ),
                    ),
                  ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );
}

class DrawToolbar extends StatelessWidget {
  const DrawToolbar({super.key, required this.store, required this.height});
  final DrawStore store;
  final double height;

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          content: Text(TT.t('d_clear_q'), style: const TextStyle(color: Colors.white, height: 1.7)),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(TT.t('d_no'), style: const TextStyle(color: gMuted))),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(TT.t('d_yes'), style: const TextStyle(color: Color(0xffff5b6e), fontWeight: FontWeight.w900))),
          ],
        ),
      ),
    );
    if (ok == true) store.clear();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[DrawUi.i, store, TradeTheme.i]),
      builder: (context, _) {
        final ui = DrawUi.i;
        final th = TradeTheme.i;

        Widget tool(DrawTool t, IconData icon, {bool rotate = false, bool tilt = false}) {
          final on = ui.tool == t;
          final c = on ? th.onKey : Colors.white;
          Widget ic = Icon(icon, size: 22, color: c);
          if (rotate) ic = RotatedBox(quarterTurns: 1, child: ic);
          if (tilt) ic = Transform.rotate(angle: -0.45, child: ic);
          return _TBtn(on: on, tip: TT.t(_toolKey(t)), onTap: () => ui.setTool(t), child: ic);
        }

        Widget div() => const Divider(height: 8, thickness: 1, color: gLine);

        return Container(
          width: kDrawBarW,
          height: height,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(color: const Color(0xff0a2030), borderRadius: BorderRadius.circular(12), border: Border.all(color: gLine)),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: [
              tool(DrawTool.pan, Icons.pan_tool_alt_outlined),
              tool(DrawTool.select, Icons.touch_app_outlined),
              div(),
              tool(DrawTool.trend, Icons.show_chart_rounded),
              tool(DrawTool.ray, Icons.trending_up_rounded),
              tool(DrawTool.hline, Icons.horizontal_rule_rounded),
              tool(DrawTool.vline, Icons.horizontal_rule_rounded, rotate: true),
              tool(DrawTool.channel, Icons.view_stream_outlined, tilt: true),
              tool(DrawTool.fib, Icons.format_line_spacing_rounded),
              tool(DrawTool.rect, Icons.crop_square_rounded),
              tool(DrawTool.measure, Icons.straighten_rounded),
              div(),
              _TBtn(
                on: false,
                tip: TT.t('d_color'),
                onTap: () => showDrawColorPicker(context, store: store, target: store.sel),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: Color(ui.color), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                ),
              ),
              tool(DrawTool.eraser, Icons.cleaning_services_rounded),
              _TBtn(
                on: false,
                tip: TT.t('d_undo'),
                onTap: store.canUndo ? store.undo : () {},
                child: Icon(Icons.undo_rounded, size: 22, color: store.canUndo ? Colors.white : Colors.white24),
              ),
              _TBtn(
                on: false,
                tip: TT.t('d_clear'),
                onTap: () => _confirmClear(context),
                child: Icon(Icons.delete_sweep_rounded, size: 22, color: store.items.isEmpty ? Colors.white24 : const Color(0xffff5b6e)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TBtn extends StatelessWidget {
  const _TBtn({required this.on, required this.onTap, required this.tip, required this.child});
  final bool on;
  final VoidCallback onTap;
  final String tip;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? TradeTheme.i.key : Colors.transparent, borderRadius: BorderRadius.circular(9)),
          child: child,
        ),
      ),
    );
  }
}

/// نوار کوچک بالای نمودار: راهنمای ابزار فعال، یا (وقتی ترسیمی انتخاب شده) بالا/پایین، رنگ و حذف
class DrawHud extends StatelessWidget {
  const DrawHud({super.key, required this.store, required this.priceStep});
  final DrawStore store;
  final double Function() priceStep;

  void _nudge(double dir) {
    final s = store.sel;
    if (s == null || s.kind == DrawKind.vline) return;
    final d = dir * priceStep();
    store.beginEdit();
    s.p1 += d;
    if (s.kind != DrawKind.hline) s.p2 += d;
    store.changed();
    store.save();
  }

  String _hint(DrawTool t) {
    switch (t) {
      case DrawTool.select:
        return TT.t('d_h_select');
      case DrawTool.eraser:
        return TT.t('d_h_erase');
      case DrawTool.hline:
      case DrawTool.vline:
        return TT.t('d_h_tap');
      default:
        return TT.t('d_h_drag');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[DrawUi.i, store]),
      builder: (context, _) {
        final ui = DrawUi.i;
        if (ui.tool == DrawTool.pan) return const SizedBox.shrink();
        final s = store.sel;
        if (ui.tool == DrawTool.select && s != null) {
          Widget b(IconData ic, VoidCallback f, {Color c = Colors.white}) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: f,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6), child: Icon(ic, size: 24, color: c)),
              );
          return Container(
            decoration: BoxDecoration(color: const Color(0xee0a2030), borderRadius: BorderRadius.circular(12), border: Border.all(color: gLine)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              b(Icons.keyboard_arrow_up_rounded, () => _nudge(1)),
              b(Icons.keyboard_arrow_down_rounded, () => _nudge(-1)),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showDrawColorPicker(context, store: store, target: s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  child: Container(width: 22, height: 22, decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
                ),
              ),
              b(Icons.delete_outline_rounded, () => store.remove(s.id), c: const Color(0xffff5b6e)),
            ]),
          );
        }
        return IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: const Color(0xcc0a2030), borderRadius: BorderRadius.circular(10)),
            child: Text(
              '${TT.t(_toolKey(ui.tool))} · ${_hint(ui.tool)}',
              style: TextStyle(color: TradeTheme.i.key, fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        );
      },
    );
  }
}
