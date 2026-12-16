import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_draft.dart';
import 'trade_draw.dart';
import 'trade_indicators.dart';
import 'trade_models.dart';
import 'trade_theme.dart';

Color get _up => TradeTheme.i.up;
Color get _down => TradeTheme.i.down;
const double _chartH = 260;
const double _axisW = 52;
const double _chartRightGap = 14; // فاصله‌ی نمودار از لبهٔ راست کارت
const int _minVisible = 15;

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
  if (lo == double.infinity) {
    lo = 0;
    hi = 1;
  }
  final cLo = lo, cHi = hi;
  for (final l in lines) {
    // خطی که خیلی دور از قیمت‌هاست (مثلاً وسط تایپ) مقیاس نمودار را بهم نمی‌ریزد
    final span = (cHi - cLo) * 0.6 + cHi * 0.002;
    if (l.price > 0 && l.price >= cLo - span && l.price <= cHi + span) {
      if (l.price < lo) lo = l.price;
      if (l.price > hi) hi = l.price;
    }
  }
  if (hi <= lo) hi = lo + 1;
  final pad = (hi - lo) * 0.06;
  return _Scale(lo - pad, hi + pad);
}

double _plotH(bool vol, double ch) => ch - (vol ? ch * 0.16 : 0.0) - 4;

/// پنجره‌ی دیده‌شده‌ی نمودار: [from, to)
class _Win {
  const _Win(this.from, this.to, [this.pad = 0]);
  final int from, to;
  final int pad; // تعداد خانه‌ی خالی سمت راست (برای کشیدن نمودار به چپ)
}

/// وضعیت نما (زوم و جابه‌جایی). نقاش‌ها مستقیم به این شنونده وصل‌اند؛
/// پس هنگام لمس فقط نمودار دوباره کشیده می‌شود و کل صفحه بازسازی نمی‌شود (بدون هنگ).
class _ViewState extends ChangeNotifier {
  double visible = 60; // تعداد شمع دیده‌شده
  double offset = 0; // تعداد شمع از آخر (۰ = آخرین)
  _Scale? frozen; // مقیاس قیمت هنگام کشیدن خط SL/TP ثابت می‌ماند
  double yZoom = 1; // بزرگ‌نمایی عمودی (با کشیدن اعداد قیمت بالا و پایین)
  double yPan = 0; // جابه‌جایی عمودی نما، به نسبت ارتفاع بازه

  void set(double v, double o) {
    visible = v;
    offset = o;
    notifyListeners();
  }

  void ping() => notifyListeners();

  void zoomY(double factor) {
    yZoom = (yZoom * factor).clamp(0.35, 12.0).toDouble();
    notifyListeners();
  }

  void panY(double frac) {
    yPan = (yPan + frac).clamp(-3.0, 3.0).toDouble();
    notifyListeners();
  }

  void resetY() {
    yZoom = 1;
    yPan = 0;
    notifyListeners();
  }

  /// مقیاس خودکار + زوم و جابه‌جایی عمودی کاربر
  _Scale calc(List<Candle> c, int from, int to, List<ChartLine> lines) {
    final b = _calcScale(c, from, to, lines);
    final mid = (b.hi + b.lo) / 2 + yPan * (b.hi - b.lo);
    final half = (b.hi - b.lo) / 2 / yZoom;
    return _Scale(mid - half, mid + half);
  }

  _Scale scaleFor(List<Candle> c, int from, int to, List<ChartLine> lines) => frozen ?? calc(c, from, to, lines);

  /// بیشترین فضای خالی سمت راست؛ آخرین شمع می‌تواند تا حدود نیمه‌ی صفحه به چپ کشیده شود
  static double maxPad(double vis) => (vis * 0.5).floorToDouble();

  _Win win(int n) {
    final vis = visible.round().clamp(1, math.max(1, n)).toInt();
    final mp = maxPad(vis.toDouble()).toInt();
    final off = offset.round().clamp(-mp, math.max(0, n - vis)).toInt();
    final pad = off < 0 ? -off : 0;
    final to = (n - math.max(off, 0)).clamp(1, math.max(1, n)).toInt();
    final from = (to - (vis - pad)).clamp(0, to - 1).toInt();
    return _Win(from, to, pad);
  }
}

/// نمودار شمعی/خطی با میانگین متحرک، حجم، RSI و MACD.
/// یک انگشت = جابه‌جایی چپ و راست، دو انگشت = بزرگ‌نمایی و کوچک‌نمایی (حول نقطه‌ی بین انگشت‌ها)،
/// دکمه‌های +/- و بازنشانی هم هست. اگر draft داده شود، حد ضرر و حد سود با دسته‌ی کشیدنی روی نمودار نمایش داده می‌شوند.
class TradeChart extends StatefulWidget {
  const TradeChart({
    super.key,
    required this.candles,
    this.line = false,
    this.showMa = false,
    this.showVol = true,
    this.showRsi = false,
    this.showMacd = false,
    this.showEma = false,
    this.showBb = false,
    this.lines = const <ChartLine>[],
    this.draft,
    this.price,
    this.onTouch,
    this.height = _chartH,
    this.onFullscreen,
    this.symbol,
  });

  /// نماد (برای نگه‌داشتن ترسیم‌های هر نماد)
  final String? symbol;

  /// ارتفاع بخش اصلی نمودار (بدون RSI/MACD)
  final double height;

  /// اگر داده شود، دکمه‌ی تمام‌صفحه نشان داده می‌شود
  final VoidCallback? onFullscreen;

  final List<Candle> candles;
  final bool line, showMa, showVol, showRsi, showMacd, showEma, showBb;
  final List<ChartLine> lines;
  final TradeDraft? draft;

  /// قیمت لحظه‌ای؛ با خط‌چین و برچسب روی محور قیمت نشان داده می‌شود
  final double? price;

  /// هنگام لمس نمودار true می‌شود تا صفحه‌ی پشتش اسکرول نکند
  final ValueChanged<bool>? onTouch;

  @override
  State<TradeChart> createState() => _TradeChartState();
}

class _TradeChartState extends State<TradeChart> {
  final _ViewState _view = _ViewState();
  late DrawStore _store;

  String? _drag; // 'sl' | 'tp' هنگام کشیدن دسته
  double _dragStartPrice = 0;
  double _dragAcc = 0;

  // کش اندیکاتورها: فقط وقتی داده‌ی شمع‌ها عوض شود دوباره حساب می‌شوند، نه با هر حرکت انگشت
  List<Candle>? _cRef;
  int _cLen = -1;
  double _cLast = 0;
  int _ver = 0;
  List<double?> _ma20 = const <double?>[];
  List<double?> _ma50 = const <double?>[];
  List<double?> _ema9 = const <double?>[];
  List<double?> _ema21 = const <double?>[];
  BollResult _bb = BollResult(const <double?>[], const <double?>[], const <double?>[]);
  int _emaVer = -1;
  int _bbVer = -1;
  List<double?> _rs = const <double?>[];
  int _rsVer = -1;
  MacdResult _mc = MacdResult(<double>[], <double>[], <double>[]);
  int _mcVer = -1;

  // لمس
  final Map<int, Offset> _ptrs = <int, Offset>{};
  double _plotW = 300;
  bool _active = false; // این لمس نمودار را کنترل می‌کند
  bool _ignored = false; // لمس عمودی است؛ اسکرول صفحه
  Offset _firstDown = Offset.zero;
  double _anchorIdx = 0; // شماره‌ی شمعی که زیر نقطه‌ی کانونی بود
  double _startVisible = 60;
  double _startDist = 1;

  @override
  void initState() {
    super.initState();
    _store = DrawStore.of(widget.symbol ?? '_');
    DrawUi.i.load();
  }

  @override
  void didUpdateWidget(covariant TradeChart old) {
    super.didUpdateWidget(old);
    if (old.symbol != widget.symbol) _store = DrawStore.of(widget.symbol ?? '_');
  }

  @override
  void dispose() {
    if (_active) widget.onTouch?.call(false);
    _view.dispose();
    super.dispose();
  }

  void _ensure() {
    final cs = widget.candles;
    final last = cs.isEmpty ? 0.0 : cs.last.c;
    if (!identical(cs, _cRef) || cs.length != _cLen || last != _cLast) {
      _cRef = cs;
      _cLen = cs.length;
      _cLast = last;
      _ver++;
      final closes = <double>[for (final c in cs) c.c];
      _ma20 = sma(closes, 20);
      _ma50 = sma(closes, 50);
    }
    if (widget.showEma && _emaVer != _ver) {
      final cl = <double>[for (final c in cs) c.c];
      _ema9 = emaLine(cl, 9);
      _ema21 = emaLine(cl, 21);
      _emaVer = _ver;
    }
    if (widget.showBb && _bbVer != _ver) {
      _bb = bollinger(<double>[for (final c in cs) c.c]);
      _bbVer = _ver;
    }
    if (widget.showRsi && _rsVer != _ver) {
      _rs = rsi(<double>[for (final c in widget.candles) c.c]);
      _rsVer = _ver;
    }
    if (widget.showMacd && _mcVer != _ver) {
      _mc = macd(<double>[for (final c in widget.candles) c.c]);
      _mcVer = _ver;
    }
  }

  void _zoom(double delta) {
    final n = widget.candles.length;
    if (n == 0) return;
    final maxV = math.max(_minVisible, n).toDouble();
    final v = (_view.visible + delta).clamp(_minVisible.toDouble(), maxV).toDouble();
    _view.set(v, _view.offset.clamp(-_ViewState.maxPad(v), math.max(0, n - v)).toDouble());
  }

  void _reset() {
    _view.yZoom = 1;
    _view.yPan = 0;
    _view.set(60, 0);
  }

  DrawGeo _geo(List<ChartLine> lines) {
    final cs = widget.candles;
    final w = _view.win(cs.length);
    final sc = _view.scaleFor(cs, w.from, w.to, lines);
    return DrawGeo(c: cs, from: w.from, to: w.to + w.pad, w: _plotW, h: _plotH(widget.showVol, widget.height), lo: sc.lo, hi: sc.hi);
  }

  void _freeze(List<ChartLine> lines) {
    final cs = widget.candles;
    final w = _view.win(cs.length);
    _view.frozen = _view.calc(cs, w.from, w.to, lines);
    _view.ping();
  }

  void _unfreeze() {
    _view.frozen = null;
    _view.ping();
  }

  double _priceStep() {
    final cs = widget.candles;
    if (cs.isEmpty) return 0;
    final w = _view.win(cs.length);
    final sc = _view.scaleFor(cs, w.from, w.to, const <ChartLine>[]);
    return (sc.hi - sc.lo) * 0.01;
  }

  List<ChartLine> _draftLines() {
    final d = widget.draft;
    if (d == null) return const <ChartLine>[];
    final e = d.entry;
    final out = <ChartLine>[];
    if (d.sl != null) out.add(ChartLine(d.sl!, _down, 'SL', thick: true, zoneFrom: e));
    if (d.tp != null) out.add(ChartLine(d.tp!, _up, 'TP', thick: true, zoneFrom: e));
    if (d.limitEntry != null) out.add(ChartLine(d.limitEntry!, Colors.white, 'ORDER', thick: true));
    return out;
  }

  // ---------------- لمس: بدون شنونده‌ی مسابقه‌ای، پس هیچ تأخیری در شروع حرکت نیست ----------------

  void _setActive(bool v) {
    if (_active == v) return;
    _active = v;
    widget.onTouch?.call(v);
  }

  void _rebase() {
    // نقطه‌ی مرجع را از نو می‌گیرد (وقتی تعداد انگشت‌ها عوض شد)
    if (_ptrs.isEmpty) return;
    final n = widget.candles.length;
    final w = _view.win(n);
    final focal = _focal();
    final f = (focal.dx / _plotW).clamp(0.0, 1.0).toDouble();
    _startVisible = _view.visible;
    _anchorIdx = w.from + f * (w.to - w.from + w.pad);
    _startDist = _dist();
  }

  Offset _focal() {
    var sx = 0.0, sy = 0.0;
    for (final p in _ptrs.values) {
      sx += p.dx;
      sy += p.dy;
    }
    return Offset(sx / _ptrs.length, sy / _ptrs.length);
  }

  double _dist() {
    if (_ptrs.length < 2) return 1;
    final l = _ptrs.values.take(2).toList();
    return math.max(8.0, (l[0] - l[1]).distance);
  }

  void _onDown(PointerDownEvent e) {
    _ptrs[e.pointer] = e.localPosition;
    if (_ptrs.length == 1) {
      _firstDown = e.localPosition;
      _ignored = false;
    }
    if (_ptrs.length >= 2) {
      _ignored = false;
      _setActive(true);
    }
    _rebase();
  }

  void _onMove(PointerMoveEvent e) {
    if (!_ptrs.containsKey(e.pointer)) return;
    _ptrs[e.pointer] = e.localPosition;
    if (_ignored) return;
    final n = widget.candles.length;
    if (n < 2) return;
    if (_ptrs.length == 1 && !_active) {
      final d = e.localPosition - _firstDown;
      if (d.distance < 7) return;
      if (d.dx.abs() >= d.dy.abs()) {
        _setActive(true);
        _rebase();
      } else {
        _ignored = true; // حرکت عمودی: اسکرول صفحه
        return;
      }
    }
    if (!_active) return;
    final maxV = math.max(_minVisible, n).toDouble();
    var vis = _startVisible;
    if (_ptrs.length >= 2) vis = _startVisible * _startDist / _dist();
    vis = vis.clamp(_minVisible.toDouble(), maxV).toDouble();
    final f = (_focal().dx / _plotW).clamp(0.0, 1.0).toDouble();
    final newFrom = _anchorIdx - f * vis;
    final newTo = newFrom + vis;
    final off = (n - newTo).clamp(-_ViewState.maxPad(vis), math.max(0, n - vis)).toDouble();
    _view.set(vis, off);
  }

  void _onEnd(PointerEvent e) {
    _ptrs.remove(e.pointer);
    if (_ptrs.isEmpty) {
      _setActive(false);
      _ignored = false;
    } else {
      _rebase();
    }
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
      return SizedBox(height: widget.height, child: const Center(child: CircularProgressIndicator(color: gGold)));
    }
    _ensure();
    final allLines = <ChartLine>[...widget.lines, ..._draftLines()];

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (widget.onFullscreen != null) IconButton(visualDensity: VisualDensity.compact, tooltip: '[ ]', icon: const Icon(Icons.fullscreen_rounded, color: gGold, size: 24), onPressed: widget.onFullscreen),
            IconButton(visualDensity: VisualDensity.compact, tooltip: '⟲', icon: const Icon(Icons.fit_screen_rounded, color: gMuted, size: 20), onPressed: _reset),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove_circle_outline, color: gMuted, size: 20), onPressed: () => _zoom(15)),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_circle_outline, color: gMuted, size: 20), onPressed: () => _zoom(-15)),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DrawToolbar(store: _store, height: widget.height),
            Expanded(
              child: Padding(
              padding: const EdgeInsets.only(right: _chartRightGap),
              child: LayoutBuilder(
          builder: (context, box) {
            _plotW = math.max(50.0, box.maxWidth - _axisW);
            return SizedBox(
              height: widget.height,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _MainPainter(_view, cs, widget.line, widget.showMa, widget.showVol, _ma20, _ma50, allLines, widget.price, emaOn: widget.showEma, ema9: _ema9, ema21: _ema21, bbOn: widget.showBb, bb: _bb),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: DrawPainter(
                            store: _store,
                            geoOf: () => _geo(allLines),
                            repaint: Listenable.merge(<Listenable>[_view, _store, DrawUi.i]),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    right: _axisW,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _onDown,
                      onPointerMove: _onMove,
                      onPointerUp: _onEnd,
                      onPointerCancel: _onEnd,
                    ),
                  ),
                  // ستون اعداد قیمت: کشیدن بالا/پایین = بزرگ‌نمایی عمودی، دو بار لمس = بازنشانی
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: _axisW + 8,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragStart: (_) => widget.onTouch?.call(true),
                      onVerticalDragUpdate: (dd) => _view.zoomY(math.exp(dd.delta.dy / 120)),
                      onVerticalDragEnd: (_) => widget.onTouch?.call(false),
                      onVerticalDragCancel: () => widget.onTouch?.call(false),
                      onDoubleTap: _view.resetY,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    right: _axisW,
                    child: AnimatedBuilder(
                      animation: DrawUi.i,
                      builder: (context, _) {
                        if (DrawUi.i.tool == DrawTool.pan) return const SizedBox.shrink();
                        return DrawTouchLayer(
                          store: _store,
                          geoOf: () => _geo(allLines),
                          onTouch: (v) => widget.onTouch?.call(v),
                          freeze: () => _freeze(allLines),
                          unfreeze: _unfreeze,
                        );
                      },
                    ),
                  ),
                  Positioned(
                    left: 6,
                    top: 4,
                    right: _axisW + 8,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: DrawHud(store: _store, priceStep: _priceStep),
                    ),
                  ),
                  if (widget.draft != null)
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _view,
                        builder: (context, _) {
                          final w = _view.win(cs.length);
                          final sc = _view.scaleFor(cs, w.from, w.to, allLines);
                          return Stack(children: _handles(sc, allLines));
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
            ),
            ),
          ],
        ),
        if (widget.showRsi)
          Padding(padding: const EdgeInsets.only(left: kDrawBarW + 3, right: _chartRightGap), child: SizedBox(height: 70, width: double.infinity, child: RepaintBoundary(child: CustomPaint(painter: _RsiPainter(_view, _rs, cs.length))))),
        if (widget.showMacd)
          Padding(padding: const EdgeInsets.only(left: kDrawBarW + 3, right: _chartRightGap), child: SizedBox(height: 80, width: double.infinity, child: RepaintBoundary(child: CustomPaint(painter: _MacdPainter(_view, _mc, cs.length))))),
      ],
    );
  }

  List<Widget> _handles(_Scale sc, List<ChartLine> allLines) {
    final d = widget.draft!;
    final out = <Widget>[];
    if (d.sl != null) out.add(_handle('sl', d.sl!, _down, sc, allLines));
    if (d.tp != null) out.add(_handle('tp', d.tp!, _up, sc, allLines));
    if (d.limitEntry != null) out.add(_handle('lim', d.limitEntry!, Colors.white, sc, allLines));
    return out;
  }

  Widget _handle(String kind, double price, Color color, _Scale sc, List<ChartLine> allLines) {
    final d = widget.draft!;
    final h = _plotH(widget.showVol, widget.height);
    final y = h - (price - sc.lo) / (sc.hi - sc.lo) * h;
    final e = d.entry;
    final pct = (e == null || e <= 0) ? null : (price - e) / e * 100;
    final label = kind == 'lim' ? 'ORDER ${fmtPrice(price)}' : '${kind == 'sl' ? 'SL' : 'TP'} ${fmtPrice(price)}${pct == null ? '' : '  ${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%'}';
    final locked = kind == 'lim' ? false : d.locked; // خط اوردر همیشه قابل کشیدن است
    return Positioned(
      left: 2,
      top: (y - 15).clamp(0.0, widget.height - 30).toDouble(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: locked
            ? null
            : (_) {
                final cs = widget.candles;
                final w = _view.win(cs.length);
                _view.frozen = _view.calc(cs, w.from, w.to, allLines);
                _drag = kind;
                _dragStartPrice = price;
                _dragAcc = 0;
                _view.ping();
              },
        onVerticalDragUpdate: locked
            ? null
            : (dd) {
                final fz = _view.frozen;
                if (fz == null || _drag != kind) return;
                _dragAcc += dd.delta.dy;
                var p = _dragStartPrice - _dragAcc / h * (fz.hi - fz.lo);
                p = kind == 'sl' ? d.clampSl(p) : (kind == 'tp' ? d.clampTp(p) : d.clampLimit(p));
                if (kind == 'sl') {
                  d.setSl(p);
                } else if (kind == 'tp') {
                  d.setTp(p);
                } else {
                  d.setLimit(p);
                }
              },
        onVerticalDragEnd: (_) {
          _drag = null;
          _view.frozen = null;
          _view.ping();
        },
        onVerticalDragCancel: () {
          _drag = null;
          _view.frozen = null;
          _view.ping();
        },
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
  _MainPainter(this.view, this.c, this.line, this.ma, this.vol, this.ma20, this.ma50, this.lines, this.livePrice, {this.emaOn = false, this.ema9 = const <double?>[], this.ema21 = const <double?>[], this.bbOn = false, this.bb}) : super(repaint: view);

  final bool emaOn, bbOn;
  final List<double?> ema9, ema21;
  final BollResult? bb;

  final _ViewState view;
  final List<Candle> c;
  final bool line, ma, vol;
  final List<double?> ma20, ma50;
  final List<ChartLine> lines;
  final double? livePrice;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - _axisW;
    final volH = vol ? size.height * 0.16 : 0.0;
    final h = size.height - volH - 4;
    final win = view.win(c.length);
    final from = win.from, to = win.to;
    final scale = view.scaleFor(c, from, to, lines);
    var vmax = 0.0;
    for (var i = from; i < to; i++) {
      if (c[i].v > vmax) vmax = c[i].v;
    }
    final lo = scale.lo, hi = scale.hi;
    double y(double p) => h - (p - lo) / (hi - lo) * h;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));

    final grid = Paint()..color = gLine..strokeWidth = 0.6;
    for (var i = 0; i <= 4; i++) {
      final gy = h * i / 4;
      canvas.drawLine(Offset(0, gy), Offset(w, gy), grid);
      _text(canvas, fmtPrice(hi - (hi - lo) * i / 4), Offset(size.width, gy + 1), gMuted, right: true);
    }

    final n = to - from;
    final step = w / (n + win.pad);
    final path = Path();
    final wick = Paint()..strokeWidth = 1;
    final body = Paint()..style = PaintingStyle.fill;
    final volP = Paint();
    for (var i = 0; i < n; i++) {
      final k = c[from + i];
      final x = step * i + step / 2;
      final up = k.c >= k.o;
      final col = up ? _up : _down;
      if (vol && vmax > 0) {
        final vh = k.v / vmax * volH;
        volP.color = col.withValues(alpha: 0.30);
        canvas.drawRect(Rect.fromLTWH(x - step * 0.3, size.height - vh, step * 0.6, vh), volP);
      }
      if (line) {
        final py = y(k.c);
        if (i == 0) {
          path.moveTo(x, py);
        } else {
          path.lineTo(x, py);
        }
      } else {
        wick.color = col;
        body.color = col;
        canvas.drawLine(Offset(x, y(k.h)), Offset(x, y(k.l)), wick);
        final top = y(up ? k.c : k.o), bot = y(up ? k.o : k.c);
        canvas.drawRect(Rect.fromLTRB(x - step * 0.3, top, x + step * 0.3, bot < top + 1 ? top + 1 : bot), body);
      }
    }
    if (line) {
      canvas.drawPath(path, Paint()..color = gGold..style = PaintingStyle.stroke..strokeWidth = 1.6);
    }
    final b = bb;
    if (bbOn && b != null) {
      final up = Path(), dn = <Offset>[];
      var started = false;
      for (var i = from; i < to && i < b.up.length; i++) {
        final u = b.up[i], l = b.lo[i];
        if (u == null || l == null) continue;
        final x = step * (i - from) + step / 2;
        if (!started) {
          up.moveTo(x, y(u));
          started = true;
        } else {
          up.lineTo(x, y(u));
        }
        dn.add(Offset(x, y(l)));
      }
      if (started) {
        final fill = Path.from(up);
        for (final o in dn.reversed) {
          fill.lineTo(o.dx, o.dy);
        }
        fill.close();
        canvas.drawPath(fill, Paint()..color = const Color(0xffb28cff).withValues(alpha: 0.08));
        canvas.drawPath(up, Paint()..color = const Color(0xffb28cff)..style = PaintingStyle.stroke..strokeWidth = 1);
        final lowP = Path()..moveTo(dn.first.dx, dn.first.dy);
        for (final o in dn.skip(1)) {
          lowP.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(lowP, Paint()..color = const Color(0xffb28cff)..style = PaintingStyle.stroke..strokeWidth = 1);
      }
      _drawMa(canvas, b.mid, y, step, const Color(0xffb28cff).withValues(alpha: 0.7), from, to);
    }
    if (emaOn) {
      _drawMa(canvas, ema9, y, step, const Color(0xffff9f43), from, to);
      _drawMa(canvas, ema21, y, step, const Color(0xff2ee6a6), from, to);
    }
    if (ma) {
      _drawMa(canvas, ma20, y, step, const Color(0xff66d9ff), from, to);
      _drawMa(canvas, ma50, y, step, const Color(0xffffd36a), from, to);
    }

    // خط‌ها: برچسب‌ها با فاصله‌ی عمودی از هم جدا می‌شوند تا «SL» و «قیمت ورود» روی هم نیفتند
    final thin = <ChartLine>[];
    for (final l in lines) {
      if (l.price <= 0) continue;
      final ly = y(l.price);
      if (l.zoneFrom != null) {
        final zy = y(l.zoneFrom!);
        canvas.drawRect(Rect.fromLTRB(0, ly < zy ? ly : zy, w, ly < zy ? zy : ly), Paint()..color = l.color.withValues(alpha: 0.10));
      }
      canvas.drawLine(Offset(0, ly), Offset(w, ly), Paint()..color = l.color..strokeWidth = l.thick ? 1.8 : 1);
      if (l.thick) {
        _text(canvas, fmtPrice(l.price), Offset(size.width, ly - 5), l.color, size: 9.5, right: true);
      } else {
        thin.add(l);
      }
    }
    thin.sort((a, b) => y(a.price).compareTo(y(b.price)));
    var lastTop = -100.0;
    for (final l in thin) {
      var top = y(l.price) - 12;
      if (top < lastTop + 11) top = lastTop + 11;
      lastTop = top;
      _text(canvas, '${l.label}  ${fmtPrice(l.price)}', Offset(w - 4, top), l.color, size: 9.5, right: true);
    }

    // قیمت لحظه‌ای: خط‌چین و برچسب روی محور
    final lp = livePrice;
    if (lp != null && lp >= lo && lp <= hi) {
      final ly = y(lp);
      final dash = Paint()..color = Colors.white.withValues(alpha: 0.7)..strokeWidth = 0.9;
      for (double x = 0; x < w; x += 8) {
        canvas.drawLine(Offset(x, ly), Offset(math.min(x + 4, w), ly), dash);
      }
      final tp = TextPainter(
        text: TextSpan(text: fmtPrice(lp), style: const TextStyle(color: Color(0xff1a1300), fontSize: 10, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      final r = Rect.fromLTWH(size.width - tp.width - 6, ly - 8, tp.width + 6, 16);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = gGold);
      tp.paint(canvas, Offset(r.left + 3, r.top + 2));
    }
    canvas.restore();
  }

  void _drawMa(Canvas canvas, List<double?> m, double Function(double) y, double step, Color color, int from, int to) {
    final p = Path();
    var started = false;
    for (var i = from; i < to && i < m.length; i++) {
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
  _RsiPainter(this.view, this.r, this.n) : super(repaint: view);
  final _ViewState view;
  final List<double?> r;
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    final win = view.win(n);
    final from = win.from, to = win.to;
    final w = size.width - _axisW;
    final grid = Paint()..color = gLine..strokeWidth = 0.6;
    double y(double v) => size.height - v / 100 * size.height;
    for (final v in <double>[30, 70]) {
      canvas.drawLine(Offset(0, y(v)), Offset(w, y(v)), grid);
      _text(canvas, v.toStringAsFixed(0), Offset(size.width, y(v) - 6), gMuted, right: true);
    }
    _text(canvas, 'RSI 14', const Offset(4, 0), gMuted);
    final step = w / ((to - from).clamp(1, 100000).toInt() + win.pad);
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
  _MacdPainter(this.view, this.m, this.n) : super(repaint: view);
  final _ViewState view;
  final MacdResult m;
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    if (m.macd.isEmpty) return;
    final win = view.win(n);
    final from = win.from, to = win.to;
    final w = size.width - _axisW;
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
    final step = w / ((to - from).clamp(1, 100000).toInt() + win.pad);
    final pm = Path(), ps = Path();
    final bar = Paint();
    for (var i = from; i < to && i < m.macd.length; i++) {
      final x = step * (i - from) + step / 2;
      final hv = m.hist[i];
      bar.color = (hv >= 0 ? _up : _down).withValues(alpha: 0.55);
      canvas.drawRect(Rect.fromLTRB(x - step * 0.3, hv >= 0 ? y(hv) : mid, x + step * 0.3, hv >= 0 ? mid : y(hv)), bar);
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
