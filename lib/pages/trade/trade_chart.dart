import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_draft.dart';
import 'trade_indicators.dart';
import 'trade_models.dart';

const Color _up = Color(0xff29e0ad);
const Color _down = Color(0xffff5b6e);
const double _chartH = 260;

/// خط افقی روی نمودار (ورود، حد ضرر، حد سود، لیکوییدیشن)
class ChartLine {
  const ChartLine(this.price, this.color, this.label, {this.thick = false, this.zoneFrom});
  final double price;
  final Color color;
  final String label;
  final bool thick; // خط پیش‌نویس کشیدنی
  final double? zoneFrom; // اگر داده شود، فاصله‌ی این قیمت تا خط، کمرنگ رنگ می‌شود
}

class _Scale {
  const _Scale(this.lo, this.hi);
  final double lo, hi;
}

_Scale _calcScale(List<Candle> c, int from, int to, List<ChartLine> lines) {
  var lo = double.infinity, hi = -double.infinity;
  for (var i = from; i < to; i++) {
    if (c[i].l < lo) lo = c[i].l;
    if (c[i].h > hi) hi = c[i].h;
  }
  final cLo = lo, cHi = hi;
  for (final l in lines) {
    // خطی که خیلی دور از قیمت‌هاست (مثلاً وسط تایپ) مقیاس نمودار را بهم نمی‌ریزد
    if (l.price > 0 && l.price >= cLo * 0.7 && l.price <= cHi * 1.3) {
      if (l.price < lo) lo = l.price;
      if (l.price > hi) hi = l.price;
    }
  }
  if (hi <= lo) hi = lo + 1;
  final pad = (hi - lo) * 0.06;
  return _Scale(lo - pad, hi + pad);
}

double _plotH(bool vol) => _chartH - (vol ? _chartH * 0.16 : 0.0) - 4;

/// نمودار شمعی/خطی با میانگین متحرک، حجم، RSI و MACD؛ کشیدن = جابه‌جایی، دکمه‌های +/- = بزرگ‌نمایی.
/// اگر draft داده شود، حد ضرر (قرمز) و حد سود (سبز) با دسته‌ی کشیدنی روی نمودار نمایش داده می‌شوند.
class TradeChart extends StatefulWidget {
  const TradeChart({
    super.key,
    required this.candles,
    this.line = false,
    this.showMa = false,
    this.showVol = true,
    this.showRsi = false,
    this.showMacd = false,
    this.lines = const <ChartLine>[],
    this.draft,
  });

  final List<Candle> candles;
  final bool line, showMa, showVol, showRsi, showMacd;
  final List<ChartLine> lines;
  final TradeDraft? draft;

  @override
  State<TradeChart> createState() => _TradeChartState();
}

class _TradeChartState extends State<TradeChart> {
  int _visible = 60;
  double _offset = 0; // تعداد شمع از آخر (۰ = آخرین)
  String? _drag; // 'sl' | 'tp' هنگام کشیدن دسته
  _Scale? _frozen; // مقیاس قیمت در حال کشیدن ثابت می‌ماند تا خط زیر انگشت نلرزد
  double _dragStartPrice = 0;
  double _dragAcc = 0;

  void _zoom(int delta) {
    setState(() {
      _visible = (_visible + delta).clamp(20, 200).toInt();
      _clamp();
    });
  }

  void _clamp() {
    final n = widget.candles.length;
    final maxOff = (n - _visible).clamp(0, n).toDouble();
    _offset = _offset.clamp(0.0, maxOff).toDouble();
  }

  List<ChartLine> _draftLines() {
    final d = widget.draft;
    if (d == null) return const <ChartLine>[];
    final e = d.entry;
    final out = <ChartLine>[];
    if (d.sl != null) out.add(ChartLine(d.sl!, _down, 'SL', thick: true, zoneFrom: e));
    if (d.tp != null) out.add(ChartLine(d.tp!, _up, 'TP', thick: true, zoneFrom: e));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    if (d == null) return _body(context);
    return AnimatedBuilder(animation: d, builder: (c, _) => _body(c));
  }

  Widget _body(BuildContext context) {
    final cs = widget.candles;
    if (cs.isEmpty) {
      return const SizedBox(height: _chartH, child: Center(child: CircularProgressIndicator(color: gGold)));
    }
    _clamp();
    final n = cs.length;
    final to = (n - _offset.round()).clamp(1, n).toInt();
    final from = (to - _visible).clamp(0, to - 1).toInt();
    final closes = <double>[for (final c in cs) c.c];
    final ma20 = sma(closes, 20);
    final ma50 = sma(closes, 50);
    final rs = widget.showRsi ? rsi(closes) : const <double?>[];
    final mc = widget.showMacd ? macd(closes) : MacdResult(<double>[], <double>[], <double>[]);
    final allLines = <ChartLine>[...widget.lines, ..._draftLines()];
    final scale = _frozen ?? _calcScale(cs, from, to, allLines);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove_circle_outline, color: gMuted, size: 20), onPressed: () => _zoom(20)),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_circle_outline, color: gMuted, size: 20), onPressed: () => _zoom(-20)),
          ],
        ),
        LayoutBuilder(
          builder: (context, box) {
            final step = box.maxWidth / (to - from).clamp(1, 1000).toInt();
            return SizedBox(
              height: _chartH,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onHorizontalDragUpdate: (dd) => setState(() {
                        _offset += dd.delta.dx / step;
                        _clamp();
                      }),
                      child: CustomPaint(
                        painter: _MainPainter(cs, from, to, widget.line, widget.showMa, widget.showVol, ma20, ma50, allLines, scale),
                      ),
                    ),
                  ),
                  if (widget.draft != null) ..._handles(scale),
                ],
              ),
            );
          },
        ),
        if (widget.showRsi)
          SizedBox(height: 70, width: double.infinity, child: CustomPaint(painter: _RsiPainter(rs, from, to))),
        if (widget.showMacd)
          SizedBox(height: 80, width: double.infinity, child: CustomPaint(painter: _MacdPainter(mc, from, to))),
      ],
    );
  }

  List<Widget> _handles(_Scale sc) {
    final d = widget.draft!;
    final out = <Widget>[];
    if (d.sl != null) out.add(_handle('sl', d.sl!, _down, sc));
    if (d.tp != null) out.add(_handle('tp', d.tp!, _up, sc));
    return out;
  }

  Widget _handle(String kind, double price, Color color, _Scale sc) {
    final d = widget.draft!;
    final h = _plotH(widget.showVol);
    final y = h - (price - sc.lo) / (sc.hi - sc.lo) * h;
    final e = d.entry;
    final pct = (e == null || e <= 0) ? null : (price - e) / e * 100;
    final label = '${kind == 'sl' ? 'SL' : 'TP'} ${fmtPrice(price)}${pct == null ? '' : '  ${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%'}';
    final locked = d.locked;
    return Positioned(
      left: 2,
      top: (y - 15).clamp(0.0, _chartH - 30).toDouble(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: locked
            ? null
            : (_) {
                final cs = widget.candles;
                final n = cs.length;
                final to = (n - _offset.round()).clamp(1, n).toInt();
                final from = (to - _visible).clamp(0, to - 1).toInt();
                final cur = _calcScale(cs, from, to, <ChartLine>[...widget.lines, ..._draftLines()]);
                setState(() {
                  _frozen = cur;
                  _drag = kind;
                  _dragStartPrice = price;
                  _dragAcc = 0;
                });
              },
        onVerticalDragUpdate: locked
            ? null
            : (dd) {
                final fz = _frozen;
                if (fz == null || _drag != kind) return;
                _dragAcc += dd.delta.dy;
                var p = _dragStartPrice - _dragAcc / h * (fz.hi - fz.lo);
                p = kind == 'sl' ? d.clampSl(p) : d.clampTp(p);
                if (kind == 'sl') {
                  d.setSl(p);
                } else {
                  d.setTp(p);
                }
              },
        onVerticalDragEnd: (_) => setState(() {
          _drag = null;
          _frozen = null;
        }),
        onVerticalDragCancel: () => setState(() {
          _drag = null;
          _frozen = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: _drag == kind ? 0.95 : 0.78),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x66000000), blurRadius: 6)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(locked ? Icons.lock : Icons.unfold_more, size: 16, color: const Color(0xff04160f)),
              const SizedBox(width: 3),
              Text(label, style: const TextStyle(color: Color(0xff04160f), fontSize: 11, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }
}

void _text(Canvas canvas, String s, Offset o, Color color, {double size = 10, bool right = false}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, right ? Offset(o.dx - tp.width, o.dy) : o);
}

class _MainPainter extends CustomPainter {
  _MainPainter(this.c, this.from, this.to, this.line, this.ma, this.vol, this.ma20, this.ma50, this.lines, this.scale);

  final List<Candle> c;
  final int from, to;
  final bool line, ma, vol;
  final List<double?> ma20, ma50;
  final List<ChartLine> lines;
  final _Scale scale;

  @override
  void paint(Canvas canvas, Size size) {
    const axisW = 52.0;
    final w = size.width - axisW;
    final volH = vol ? size.height * 0.16 : 0.0;
    final h = size.height - volH - 4;
    var vmax = 0.0;
    for (var i = from; i < to; i++) {
      if (c[i].v > vmax) vmax = c[i].v;
    }
    final lo = scale.lo, hi = scale.hi;
    double y(double p) => h - (p - lo) / (hi - lo) * h;

    final grid = Paint()..color = gLine..strokeWidth = 0.6;
    for (var i = 0; i <= 4; i++) {
      final gy = h * i / 4;
      canvas.drawLine(Offset(0, gy), Offset(w, gy), grid);
      _text(canvas, fmtPrice(hi - (hi - lo) * i / 4), Offset(size.width, gy + 1), gMuted, right: true);
    }

    final n = to - from;
    final step = w / n;
    final path = Path();
    for (var i = 0; i < n; i++) {
      final k = c[from + i];
      final x = step * i + step / 2;
      final up = k.c >= k.o;
      final col = up ? _up : _down;
      if (vol && vmax > 0) {
        final vh = k.v / vmax * volH;
        canvas.drawRect(Rect.fromLTWH(x - step * 0.3, size.height - vh, step * 0.6, vh), Paint()..color = col.withValues(alpha: 0.30));
      }
      if (line) {
        final py = y(k.c);
        if (i == 0) {
          path.moveTo(x, py);
        } else {
          path.lineTo(x, py);
        }
      } else {
        final p = Paint()..color = col..strokeWidth = 1;
        canvas.drawLine(Offset(x, y(k.h)), Offset(x, y(k.l)), p);
        final top = y(up ? k.c : k.o), bot = y(up ? k.o : k.c);
        canvas.drawRect(Rect.fromLTRB(x - step * 0.3, top, x + step * 0.3, bot < top + 1 ? top + 1 : bot), p..style = PaintingStyle.fill);
      }
    }
    if (line) {
      canvas.drawPath(path, Paint()..color = gGold..style = PaintingStyle.stroke..strokeWidth = 1.6);
    }
    if (ma) {
      _drawMa(canvas, ma20, y, step, const Color(0xff66d9ff));
      _drawMa(canvas, ma50, y, step, const Color(0xffffd36a));
    }
    for (final l in lines) {
      if (l.price <= 0) continue;
      final ly = y(l.price);
      if (l.zoneFrom != null) {
        final zy = y(l.zoneFrom!);
        canvas.drawRect(Rect.fromLTRB(0, ly < zy ? ly : zy, w, ly < zy ? zy : ly), Paint()..color = l.color.withValues(alpha: 0.10));
      }
      canvas.drawLine(Offset(0, ly), Offset(w, ly), Paint()..color = l.color..strokeWidth = l.thick ? 1.8 : 1);
      if (!l.thick) _text(canvas, l.label, Offset(4, ly - 12), l.color, size: 9.5);
      if (l.thick) _text(canvas, fmtPrice(l.price), Offset(size.width, ly - 5), l.color, size: 9.5, right: true);
    }
  }

  void _drawMa(Canvas canvas, List<double?> m, double Function(double) y, double step, Color color) {
    final p = Path();
    var started = false;
    for (var i = from; i < to; i++) {
      final v = m[i];
      if (v == null) continue;
      final x = step * (i - from) + step / 2;
      if (!started) {
        p.moveTo(x, y(v));
        started = true;
      } else {
        p.lineTo(x, y(v));
      }
    }
    canvas.drawPath(p, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(covariant _MainPainter o) => true;
}

class _RsiPainter extends CustomPainter {
  _RsiPainter(this.r, this.from, this.to);
  final List<double?> r;
  final int from, to;

  @override
  void paint(Canvas canvas, Size size) {
    const axisW = 52.0;
    final w = size.width - axisW;
    final grid = Paint()..color = gLine..strokeWidth = 0.6;
    double y(double v) => size.height - v / 100 * size.height;
    for (final v in <double>[30, 70]) {
      canvas.drawLine(Offset(0, y(v)), Offset(w, y(v)), grid);
      _text(canvas, v.toStringAsFixed(0), Offset(size.width, y(v) - 6), gMuted, right: true);
    }
    _text(canvas, 'RSI 14', const Offset(4, 0), gMuted);
    final n = (to - from).clamp(1, 100000).toInt();
    final step = w / n;
    final p = Path();
    var started = false;
    for (var i = from; i < to; i++) {
      final v = i < r.length ? r[i] : null;
      if (v == null) continue;
      final x = step * (i - from) + step / 2;
      if (!started) {
        p.moveTo(x, y(v));
        started = true;
      } else {
        p.lineTo(x, y(v));
      }
    }
    canvas.drawPath(p, Paint()..color = const Color(0xffb28cff)..style = PaintingStyle.stroke..strokeWidth = 1.4);
  }

  @override
  bool shouldRepaint(covariant _RsiPainter o) => true;
}

class _MacdPainter extends CustomPainter {
  _MacdPainter(this.m, this.from, this.to);
  final MacdResult m;
  final int from, to;

  @override
  void paint(Canvas canvas, Size size) {
    if (m.macd.isEmpty) return;
    const axisW = 52.0;
    final w = size.width - axisW;
    var amp = 0.0;
    for (var i = from; i < to && i < m.macd.length; i++) {
      for (final v in <double>[m.macd[i], m.signal[i], m.hist[i]]) {
        if (v.abs() > amp) amp = v.abs();
      }
    }
    if (amp == 0) amp = 1;
    final mid = size.height / 2;
    double y(double v) => mid - v / amp * (size.height / 2 - 2);
    canvas.drawLine(Offset(0, mid), Offset(w, mid), Paint()..color = gLine..strokeWidth = 0.6);
    _text(canvas, 'MACD 12·26·9', const Offset(4, 0), gMuted);
    final n = (to - from).clamp(1, 100000).toInt();
    final step = w / n;
    final pm = Path(), ps = Path();
    for (var i = from; i < to && i < m.macd.length; i++) {
      final x = step * (i - from) + step / 2;
      final hv = m.hist[i];
      canvas.drawRect(
        Rect.fromLTRB(x - step * 0.3, hv >= 0 ? y(hv) : mid, x + step * 0.3, hv >= 0 ? mid : y(hv)),
        Paint()..color = (hv >= 0 ? _up : _down).withValues(alpha: 0.55),
      );
      if (i == from) {
        pm.moveTo(x, y(m.macd[i]));
        ps.moveTo(x, y(m.signal[i]));
      } else {
        pm.lineTo(x, y(m.macd[i]));
        ps.lineTo(x, y(m.signal[i]));
      }
    }
    canvas.drawPath(pm, Paint()..color = const Color(0xff66d9ff)..style = PaintingStyle.stroke..strokeWidth = 1.2);
    canvas.drawPath(ps, Paint()..color = const Color(0xffffd36a)..style = PaintingStyle.stroke..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(covariant _MacdPainter o) => true;
}
