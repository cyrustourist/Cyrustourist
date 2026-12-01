import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tool_ui.dart';

/// ===============================================================
/// ماشین حساب حرفه‌ای — جعبه ابزار سایروس توریست
///
/// • بدون هیچ پکیج اضافه (پارسر اختصاصی) → حجم بسیار کم
/// • علمی: sin cos tan (و معکوس‌ها)، ln، log، √، ³√، توان، فاکتوریل، π، e
/// • درجه/رادیان، درصد هوشمند (200+10% = 220)، پرانتز خودکار
/// • حافظه (MC MR M+ M−)، Ans، تاریخچهٔ ماندگار، کپی نتیجه
/// ===============================================================

class _CalcError implements Exception {
  const _CalcError(this.syntax);

  /// true = عبارت ناقص/نادرست، false = خطای ریاضی (تقسیم بر صفر و ...)
  final bool syntax;
}

class _Val {
  const _Val(this.v, [this.pct = false]);

  final double v;
  final bool pct;
}

class _CalcParser {
  _CalcParser(this.src, {required this.deg, required this.ans}) {
    _tokenize();
  }

  final String src;
  final bool deg;
  final double ans;
  final List<String> _t = <String>[];
  int _i = 0;

  static bool _isDigit(String c) {
    final u = c.codeUnitAt(0);
    return u >= 48 && u <= 57;
  }

  static bool _isLetter(String c) {
    final u = c.toLowerCase().codeUnitAt(0);
    return u >= 97 && u <= 122;
  }

  static bool _isNum(String t) => _isDigit(t[0]) || t[0] == '.';

  void _tokenize() {
    const ops = '+-×÷^!%()π√';
    var i = 0;
    while (i < src.length) {
      final c = src[i];
      if (c == ' ') {
        i++;
        continue;
      }
      if (_isDigit(c) || c == '.') {
        var j = i;
        var dots = 0;
        while (j < src.length && (_isDigit(src[j]) || src[j] == '.')) {
          if (src[j] == '.') dots++;
          j++;
        }
        if (dots > 1) throw const _CalcError(true);
        _t.add(src.substring(i, j));
        i = j;
        continue;
      }
      if (_isLetter(c)) {
        var j = i;
        while (j < src.length && _isLetter(src[j])) {
          j++;
        }
        _t.add(src.substring(i, j).toLowerCase());
        i = j;
        continue;
      }
      if (c == '−') {
        _t.add('-');
      } else if (c == '*') {
        _t.add('×');
      } else if (c == '/') {
        _t.add('÷');
      } else if (ops.contains(c)) {
        _t.add(c);
      } else {
        throw const _CalcError(true);
      }
      i++;
    }
  }

  String? get _peek => _i < _t.length ? _t[_i] : null;

  String? _next() => _i < _t.length ? _t[_i++] : null;

  double parse() {
    if (_t.isEmpty) throw const _CalcError(true);
    final r = _expr();
    if (_i != _t.length) throw const _CalcError(true);
    if (r.v.isNaN || r.v.isInfinite) throw const _CalcError(false);
    return r.v;
  }

  _Val _expr() {
    var l = _term();
    while (_peek == '+' || _peek == '-') {
      final op = _next();
      final r = _term();
      // درصد هوشمند: a + b% = a + a×b/100
      final rv = r.pct ? l.v * r.v : r.v;
      l = _Val(op == '+' ? l.v + rv : l.v - rv);
    }
    return l;
  }

  bool _startsPrimary(String? p) {
    if (p == null) return false;
    return _isNum(p) || p == '(' || p == 'π' || p == '√' || _isLetter(p[0]);
  }

  _Val _term() {
    var l = _unary();
    while (true) {
      final p = _peek;
      if (p == '×' || p == '÷') {
        _i++;
        final r = _unary();
        if (p == '÷') {
          if (r.v == 0) throw const _CalcError(false);
          l = _Val(l.v / r.v);
        } else {
          l = _Val(l.v * r.v);
        }
      } else if (_startsPrimary(p)) {
        // ضرب ضمنی: 2π ، 3(4+1) ، 2sin(30)
        final r = _unary();
        l = _Val(l.v * r.v);
      } else {
        break;
      }
    }
    return l;
  }

  _Val _unary() {
    final p = _peek;
    if (p == '-') {
      _i++;
      return _Val(-_unary().v);
    }
    if (p == '+') {
      _i++;
      return _unary();
    }
    return _power();
  }

  _Val _power() {
    final base = _postfix();
    if (_peek == '^') {
      _i++;
      final ex = _unary();
      final p = math.pow(base.v, ex.v).toDouble();
      if (p.isNaN || p.isInfinite) throw const _CalcError(false);
      return _Val(p);
    }
    return base;
  }

  _Val _postfix() {
    var v = _primary();
    while (_peek == '!' || _peek == '%') {
      if (_next() == '!') {
        v = _Val(_fact(v.v));
      } else {
        v = _Val(v.v / 100, true);
      }
    }
    return v;
  }

  double _fact(double x) {
    if (x < 0 || x != x.roundToDouble() || x > 170) {
      throw const _CalcError(false);
    }
    var r = 1.0;
    final n = x.toInt();
    for (var k = 2; k <= n; k++) {
      r *= k;
    }
    return r;
  }

  double _arg() {
    if (_peek == '(') {
      _i++;
      final v = _expr();
      if (_peek == ')') {
        _i++;
      } else {
        throw const _CalcError(true);
      }
      return v.v;
    }
    return _postfix().v;
  }

  static const Set<String> _funcs = <String>{
    'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'ln', 'log', //
    'sqrt', 'cbrt', 'abs', 'exp',
  };

  _Val _primary() {
    final t = _next();
    if (t == null) throw const _CalcError(true);
    if (_isNum(t)) {
      var s = t;
      if (s.startsWith('.')) s = '0$s';
      if (s.endsWith('.')) s = '${s}0';
      final d = double.tryParse(s);
      if (d == null) throw const _CalcError(true);
      return _Val(d);
    }
    if (t == '(') {
      final v = _expr();
      if (_peek == ')') {
        _i++;
      } else {
        throw const _CalcError(true);
      }
      return _Val(v.v);
    }
    if (t == 'π' || t == 'pi') return const _Val(math.pi);
    if (t == 'e') return const _Val(math.e);
    if (t == 'ans') return _Val(ans);
    if (t == '√') return _Val(_apply('sqrt', _arg()));
    if (_funcs.contains(t)) return _Val(_apply(t, _arg()));
    throw const _CalcError(true);
  }

  static double _tiny(double v) => v.abs() < 1e-12 ? 0.0 : v;

  double _apply(String n, double x) {
    double d2r(double v) => deg ? v * math.pi / 180 : v;
    double r2d(double v) => deg ? v * 180 / math.pi : v;
    switch (n) {
      case 'sin':
        return _tiny(math.sin(d2r(x)));
      case 'cos':
        return _tiny(math.cos(d2r(x)));
      case 'tan':
        final d = deg ? x : x * 180 / math.pi;
        final k = (d - 90) / 180;
        if ((k - k.roundToDouble()).abs() < 1e-12) {
          throw const _CalcError(false);
        }
        return _tiny(math.tan(d2r(x)));
      case 'asin':
        if (x < -1 || x > 1) throw const _CalcError(false);
        return r2d(math.asin(x));
      case 'acos':
        if (x < -1 || x > 1) throw const _CalcError(false);
        return r2d(math.acos(x));
      case 'atan':
        return r2d(math.atan(x));
      case 'ln':
        if (x <= 0) throw const _CalcError(false);
        return math.log(x);
      case 'log':
        if (x <= 0) throw const _CalcError(false);
        return math.log(x) / math.ln10;
      case 'sqrt':
        if (x < 0) throw const _CalcError(false);
        return math.sqrt(x);
      case 'cbrt':
        final r = math.pow(x.abs(), 1 / 3).toDouble();
        final rr = r.roundToDouble();
        final fixed = (rr * rr * rr - x.abs()).abs() < 1e-9 ? rr : r;
        return x < 0 ? -fixed : fixed;
      case 'abs':
        return x.abs();
      case 'exp':
        final e = math.exp(x);
        if (e.isInfinite) throw const _CalcError(false);
        return e;
    }
    throw const _CalcError(true);
  }
}

// ---------------------------------------------------------------- قالب‌بندی عدد

double _round12(double v) => double.parse(v.toStringAsPrecision(12));

String _trimZeros(String s) {
  if (!s.contains('.')) return s;
  var r = s;
  while (r.endsWith('0')) {
    r = r.substring(0, r.length - 1);
  }
  if (r.endsWith('.')) r = r.substring(0, r.length - 1);
  return r;
}

/// نمایشی (با جداکنندهٔ هزارگان)
String _fmt(double v, {bool group = true}) {
  if (v.isNaN || v.isInfinite) return 'خطا';
  final r = _round12(v);
  if (r == 0) return '0';
  final a = r.abs();
  if (a >= 1e15 || a < 1e-9) {
    final parts = r.toStringAsExponential(8).split('e');
    final exp = parts[1].startsWith('+') ? parts[1].substring(1) : parts[1];
    return '${_trimZeros(parts[0])}e$exp';
  }
  var s = r.toString();
  if (s.contains('e')) s = r.toStringAsFixed(12);
  s = _trimZeros(s);
  if (!group) return s;
  final parts = s.split('.');
  parts[0] = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return parts.join('.');
}

/// ساده (برای درج در عبارت؛ بدون نماد علمی)
String _plain(double v) {
  final r = _round12(v);
  if (r == 0) return '0';
  var s = r.toString();
  if (!s.contains('e')) return _trimZeros(s);
  final a = r.abs();
  if (a >= 1) return r.toStringAsFixed(0);
  final digits = (12 - (math.log(a) / math.ln10).floor() - 1).clamp(1, 20).toInt();
  return _trimZeros(r.toStringAsFixed(digits));
}

// ---------------------------------------------------------------- صفحه

const Color _kNum = Color(0xff122b3b);
const Color _kOp = Color(0xff1d3a4a);
const Color _kFn = Color(0xff0d2230);
const Color _kTeal = Color(0xff73e0a0);
const Color _kViolet = Color(0xffb9a7ff);
const Color _kRed = Color(0xffff8585);

class ProCalculatorScreen extends StatefulWidget {
  const ProCalculatorScreen({super.key});

  @override
  State<ProCalculatorScreen> createState() => _ProCalculatorScreenState();
}

class _ProCalculatorScreenState extends State<ProCalculatorScreen> {
  static const String _kHistKey = 'pro_calc_history';
  static const String _kMemKey = 'pro_calc_mem';

  String _expr = '';
  String _pv = '0';
  bool _justEvaluated = false;
  bool _isError = false;
  double _ans = 0;
  double _mem = 0;
  bool _hasMem = false;
  bool _deg = true;
  bool _sci = true;
  bool _inv = false;
  List<String> _history = <String>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final h = p.getStringList(_kHistKey);
      final m = p.getDouble(_kMemKey);
      if (!mounted) return;
      setState(() {
        if (h != null) _history = h;
        if (m != null) {
          _mem = m;
          _hasMem = true;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_kHistKey, _history);
    } catch (_) {}
  }

  Future<void> _saveMem() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (_hasMem) {
        await p.setDouble(_kMemKey, _mem);
      } else {
        await p.remove(_kMemKey);
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------ محاسبه

  String _closed(String e) {
    var open = 0;
    for (final c in e.split('')) {
      if (c == '(') open++;
      if (c == ')') open--;
    }
    return open > 0 ? e + (')' * open) : e;
  }

  double _eval(String e) => _CalcParser(_closed(e), deg: _deg, ans: _ans).parse();

  void _recompute() {
    if (_justEvaluated) return; // نتیجهٔ ثبت‌شده با '=' دوباره محاسبه نمی‌شود
    if (_expr.isEmpty) {
      _pv = '0';
      _isError = false;
      return;
    }
    try {
      _pv = _fmt(_eval(_expr));
      _isError = false;
    } on _CalcError catch (e) {
      if (!e.syntax) {
        _pv = 'خطا';
        _isError = true;
      }
      // عبارت ناقص → آخرین پیش‌نمایش معتبر می‌ماند
    }
  }

  void _apply(VoidCallback f) {
    setState(() {
      f();
      _recompute();
    });
  }

  // ------------------------------------------------------------ ورودی

  static const String _ops = '+-×÷^';

  void _startFresh() {
    if (_justEvaluated) {
      _expr = '';
      _justEvaluated = false;
    }
    _isError = false;
  }

  void _append(String s) {
    _startFresh();
    _expr += s;
  }

  void _digit(String d) {
    _startFresh();
    if (d == '.') {
      var i = _expr.length - 1;
      var seg = '';
      while (i >= 0 && (RegExp(r'[0-9.]').hasMatch(_expr[i]))) {
        seg = _expr[i] + seg;
        i--;
      }
      if (seg.contains('.')) return;
      _expr += seg.isEmpty ? '0.' : '.';
      return;
    }
    _expr += d;
  }

  void _operator(String op) {
    if (_justEvaluated) {
      if (_isError) return;
      _expr = _plain(_ans);
      _justEvaluated = false;
    }
    if (_expr.isEmpty) {
      if (op == '-') _expr = '-';
      return;
    }
    final last = _expr[_expr.length - 1];
    if (last == '(') {
      if (op == '-') _expr += op;
      return;
    }
    if (_ops.contains(last)) {
      if (op == '-' && (last == '×' || last == '÷' || last == '^')) {
        _expr += op;
      } else if (_expr.length == 1) {
        if (op == '-') _expr = '-';
      } else {
        _expr = _expr.substring(0, _expr.length - 1) + op;
      }
      return;
    }
    _expr += op;
  }

  void _postfixKey(String s) {
    if (_justEvaluated && !_isError) {
      _expr = _plain(_ans);
      _justEvaluated = false;
    }
    if (_expr.isEmpty) return;
    final last = _expr[_expr.length - 1];
    if (_ops.contains(last) || last == '(') return;
    _expr += s;
  }

  void _backspace() {
    _justEvaluated = false;
    _isError = false;
    if (_expr.isEmpty) return;
    final m = RegExp(r'(asin|acos|atan|sin|cos|tan|ln|log|sqrt|cbrt|abs|exp|√)\($').firstMatch(_expr);
    if (m != null) {
      _expr = _expr.substring(0, m.start);
    } else if (_expr.endsWith('ans')) {
      _expr = _expr.substring(0, _expr.length - 3);
    } else {
      _expr = _expr.substring(0, _expr.length - 1);
    }
  }

  void _negate() {
    if (_justEvaluated && _isError) return;
    _justEvaluated = false;
    if (_expr.isEmpty) {
      _expr = '-';
      return;
    }
    if (_expr.startsWith('-(') && _expr.endsWith(')')) {
      _expr = _expr.substring(2, _expr.length - 1);
    } else {
      _expr = '-(${_closed(_expr)})';
    }
  }

  void _equals() {
    if (_expr.isEmpty || _justEvaluated) return;
    try {
      final r = _eval(_expr);
      final text = _fmt(r);
      _history.insert(0, '${_closed(_expr)}\t$text');
      if (_history.length > 60) _history = _history.sublist(0, 60);
      _ans = r;
      _pv = text;
      _isError = false;
      _justEvaluated = true;
      _saveHistory();
    } on _CalcError {
      _pv = 'خطا';
      _isError = true;
      _justEvaluated = true;
    }
  }

  double _currentValue() {
    if (_justEvaluated) return _isError ? 0 : _ans;
    if (_expr.isEmpty) return 0;
    try {
      return _eval(_expr);
    } on _CalcError {
      return 0;
    }
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    _apply(() {
      switch (k) {
        case 'AC':
          _expr = '';
          _justEvaluated = false;
          _isError = false;
          return;
        case '⌫':
          _backspace();
          return;
        case '=':
          _equals();
          return;
        case '±':
          _negate();
          return;
        case '%':
        case '!':
          _postfixKey(k);
          return;
        case '+':
        case '-':
        case '×':
        case '÷':
        case '^':
          _operator(k);
          return;
        case 'MC':
          _hasMem = false;
          _mem = 0;
          _saveMem();
          return;
        case 'MR':
          if (_hasMem) _append(_plain(_mem));
          return;
        case 'M+':
          _mem = (_hasMem ? _mem : 0) + _currentValue();
          _hasMem = true;
          _saveMem();
          return;
        case 'M−':
          _mem = (_hasMem ? _mem : 0) - _currentValue();
          _hasMem = true;
          _saveMem();
          return;
        case 'DEG':
          _deg = !_deg;
          return;
        case 'INV':
          _inv = !_inv;
          return;
      }
      if (k == '.' || (k.length == 1 && RegExp(r'[0-9]').hasMatch(k))) {
        _digit(k);
      } else {
        _append(k); // توابع، ثابت‌ها، پرانتز
      }
    });
  }

  // ------------------------------------------------------------ کپی و تاریخچه

  void _copyResult() {
    if (_isError) return;
    final v = _justEvaluated ? _ans : _currentValue();
    Clipboard.setData(ClipboardData(text: _fmt(v, group: false)));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 1),
          content: Text('نتیجه کپی شد', textAlign: TextAlign.center),
        ),
      );
  }

  void _openHistory() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kToolCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (ctx, setS) {
              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'تاریخچهٔ محاسبات',
                                style: TextStyle(color: kToolGold, fontWeight: FontWeight.w900, fontSize: 17),
                              ),
                            ),
                            if (_history.isNotEmpty)
                              TextButton.icon(
                                onPressed: () {
                                  setState(() => _history = <String>[]);
                                  _saveHistory();
                                  setS(() {});
                                },
                                icon: const Icon(Icons.delete_outline_rounded, color: _kRed, size: 20),
                                label: const Text('پاک کردن', style: TextStyle(color: _kRed)),
                              ),
                          ],
                        ),
                      ),
                      if (_history.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Text('هنوز محاسبه‌ای ثبت نشده است', style: TextStyle(color: Colors.white54)),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                            itemCount: _history.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                            itemBuilder: (_, i) {
                              final parts = _history[i].split('\t');
                              final e = parts.first;
                              final r = parts.length > 1 ? parts[1] : '';
                              return InkWell(
                                onTap: () {
                                  Navigator.of(sheetCtx).pop();
                                  _apply(() {
                                    _expr = e;
                                    _justEvaluated = false;
                                    _isError = false;
                                  });
                                },
                                onLongPress: () {
                                  Clipboard.setData(ClipboardData(text: r.replaceAll(',', '')));
                                },
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(e, style: const TextStyle(color: Colors.white60, fontSize: 14)),
                                        const SizedBox(height: 2),
                                        Text(
                                          '= $r',
                                          style: const TextStyle(color: kToolGold, fontSize: 20, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------ ساختار

  Widget _btn(
    String label, {
    String? send,
    Color bg = _kNum,
    Color fg = Colors.white,
    double size = 22,
    FontWeight weight = FontWeight.w600,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _key(send ?? label),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(label, style: TextStyle(color: fg, fontSize: size, fontWeight: weight)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(List<Widget> kids) => Expanded(child: Row(children: kids));

  Widget _fn(String label, {String? send}) => _btn(label, send: send, bg: _kFn, fg: _kTeal, size: 16);

  Widget _display() {
    final bigColor = _isError ? _kRed : (_justEvaluated ? kToolGold : Colors.white);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: toolCardDecoration(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              _badge(_deg ? 'DEG' : 'RAD', _kViolet),
              const SizedBox(width: 6),
              if (_hasMem) _badge('M', _kTeal),
            ],
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Text(
                  _expr.isEmpty ? ' ' : _expr,
                  maxLines: 1,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 22),
                ),
              ),
            ),
          ),
          GestureDetector(
            onLongPress: _copyResult,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                _justEvaluated ? '= $_pv' : _pv,
                maxLines: 1,
                style: TextStyle(color: bigColor, fontSize: 40, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String t, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = _inv;
    return ToolScaffold(
      title: 'ماشین حساب حرفه‌ای',
      actions: [
        IconButton(
          tooltip: 'تاریخچه',
          icon: const Icon(Icons.history_rounded),
          onPressed: _openHistory,
        ),
        IconButton(
          tooltip: _sci ? 'حالت ساده' : 'حالت علمی',
          icon: Icon(_sci ? Icons.unfold_less_rounded : Icons.functions_rounded),
          onPressed: () => setState(() => _sci = !_sci),
        ),
      ],
      body: Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
          child: Column(
            children: [
              Expanded(flex: 3, child: _display()),
              const SizedBox(height: 6),
              _row([
                _btn('MC', bg: _kFn, fg: _kViolet, size: 15),
                _btn('MR', bg: _kFn, fg: _kViolet, size: 15),
                _btn('M+', bg: _kFn, fg: _kViolet, size: 15),
                _btn('M−', bg: _kFn, fg: _kViolet, size: 15),
                _btn(_deg ? 'DEG' : 'RAD', send: 'DEG', bg: _kFn, fg: kToolGold, size: 15, weight: FontWeight.w800),
              ]),
              if (_sci) ...[
                _row([
                  _fn(inv ? 'sin⁻¹' : 'sin', send: inv ? 'asin(' : 'sin('),
                  _fn(inv ? 'cos⁻¹' : 'cos', send: inv ? 'acos(' : 'cos('),
                  _fn(inv ? 'tan⁻¹' : 'tan', send: inv ? 'atan(' : 'tan('),
                  _fn(inv ? 'eˣ' : 'ln', send: inv ? 'exp(' : 'ln('),
                  _fn(inv ? '10ˣ' : 'log', send: inv ? '10^' : 'log('),
                ]),
                _row([
                  _fn(inv ? '³√' : '√', send: inv ? 'cbrt(' : '√('),
                  _fn(inv ? 'x³' : 'x²', send: inv ? '^3' : '^2'),
                  inv ? _fn('|x|', send: 'abs(') : _fn('xʸ', send: '^'),
                  _fn('n!', send: '!'),
                  _fn('Ans', send: 'ans'),
                ]),
                _row([
                  _btn('INV', bg: inv ? kToolGold : _kFn, fg: inv ? kToolBg : kToolGold, size: 15, weight: FontWeight.w800),
                  _fn('π'),
                  _fn('e'),
                  _fn('('),
                  _fn(')'),
                ]),
              ],
              _row([
                _btn('AC', bg: _kOp, fg: _kRed, weight: FontWeight.w800),
                _btn('⌫', bg: _kOp, fg: kToolGold),
                _btn('%', bg: _kOp, fg: kToolGold),
                _btn('÷', bg: _kOp, fg: kToolGold, size: 26),
              ]),
              _row([_btn('7'), _btn('8'), _btn('9'), _btn('×', bg: _kOp, fg: kToolGold, size: 26)]),
              _row([_btn('4'), _btn('5'), _btn('6'), _btn('−', send: '-', bg: _kOp, fg: kToolGold, size: 26)]),
              _row([_btn('1'), _btn('2'), _btn('3'), _btn('+', bg: _kOp, fg: kToolGold, size: 26)]),
              _row([
                _btn('±', bg: _kNum, fg: kToolGold),
                _btn('0'),
                _btn('.'),
                _btn('=', bg: kToolGold, fg: kToolBg, size: 28, weight: FontWeight.w900),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
