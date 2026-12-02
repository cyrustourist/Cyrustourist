import 'dart:math' as math;

/// ===============================================================
/// موتور ماشین‌حساب مهندسی پیشرفته — بدون وابستگی به Flutter و بدون پکیج
///
/// • اعداد مختلط، توابع مثلثاتی و هیپربولیک (حقیقی و مختلط)
/// • nCr ، nPr ، ب.م.م ، ک.م.م ، باقی‌مانده، نمایش علمی و مهندسی
/// • معادلات درجه ۲ تا ۴ و دستگاه خطی ۲ تا ۴ مجهول
/// • ماتریس تا ۴×۴، بردار، مبناهای ۲/۸/۱۰/۱۶ و عملیات بیتی
/// • مشتق و انتگرال عددی، آمار، رگرسیون و توزیع‌ها
/// ===============================================================

class CalcError implements Exception {
  const CalcError(this.syntax);

  /// true = عبارت ناقص/نادرست ، false = خطای ریاضی (تقسیم بر صفر و ...)
  final bool syntax;
}

// ---------------------------------------------------------------- عدد مختلط

class Cx {
  const Cx(this.re, [this.im = 0.0]);

  final double re;
  final double im;

  static const Cx zero = Cx(0.0);
  static const Cx one = Cx(1.0);
  static const Cx imag = Cx(0.0, 1.0);

  bool get isReal => im.abs() <= 1e-12 * (re.abs() > 1.0 ? re.abs() : 1.0);
  bool get isFin => re.isFinite && im.isFinite;
  double get abs => math.sqrt(re * re + im * im);
  double get arg => math.atan2(im, re);
  Cx get conj => Cx(re, -im);

  Cx operator +(Cx o) => Cx(re + o.re, im + o.im);
  Cx operator -(Cx o) => Cx(re - o.re, im - o.im);
  Cx operator *(Cx o) => Cx(re * o.re - im * o.im, re * o.im + im * o.re);
  Cx operator /(Cx o) {
    final d = o.re * o.re + o.im * o.im;
    if (d == 0) throw const CalcError(false);
    return Cx((re * o.re + im * o.im) / d, (im * o.re - re * o.im) / d);
  }

  Cx operator -() => Cx(-re, -im);

  Cx scale(double k) => Cx(re * k, im * k);
}

double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;

Cx cxExp(Cx z) {
  final m = math.exp(z.re);
  return Cx(m * math.cos(z.im), m * math.sin(z.im));
}

Cx cxLn(Cx z) {
  if (z.re == 0 && z.im == 0) throw const CalcError(false);
  return Cx(math.log(z.abs), z.arg);
}

Cx cxSqrt(Cx z) {
  if (z.im == 0) {
    return z.re >= 0 ? Cx(math.sqrt(z.re)) : Cx(0.0, math.sqrt(-z.re));
  }
  final r = z.abs;
  final a = math.sqrt((r + z.re) / 2);
  final b = math.sqrt((r - z.re) / 2);
  return Cx(a, z.im < 0 ? -b : b);
}

Cx cxPow(Cx a, Cx b) {
  if (a.re == 0 && a.im == 0) {
    if (b.re == 0 && b.im == 0) return Cx.one;
    if (b.re > 0) return Cx.zero;
    throw const CalcError(false);
  }
  if (a.isReal && b.isReal) {
    final x = a.re;
    final y = b.re;
    if (x > 0 || y == y.roundToDouble()) {
      final p = math.pow(x, y).toDouble();
      if (p.isNaN || p.isInfinite) throw const CalcError(false);
      return Cx(p);
    }
  }
  return cxExp(b * cxLn(a));
}

Cx cxSin(Cx z) => Cx(math.sin(z.re) * _cosh(z.im), math.cos(z.re) * _sinh(z.im));
Cx cxCos(Cx z) => Cx(math.cos(z.re) * _cosh(z.im), -math.sin(z.re) * _sinh(z.im));
Cx cxTan(Cx z) => cxSin(z) / cxCos(z);
Cx cxSinh(Cx z) => Cx(_sinh(z.re) * math.cos(z.im), _cosh(z.re) * math.sin(z.im));
Cx cxCosh(Cx z) => Cx(_cosh(z.re) * math.cos(z.im), _sinh(z.re) * math.sin(z.im));
Cx cxTanh(Cx z) => cxSinh(z) / cxCosh(z);

Cx cxAsin(Cx z) {
  final w = cxLn(Cx.imag * z + cxSqrt(Cx.one - z * z));
  return Cx(w.im, -w.re);
}

Cx cxAcos(Cx z) {
  final a = cxAsin(z);
  return Cx(math.pi / 2 - a.re, -a.im);
}

Cx cxAtan(Cx z) {
  final iz = Cx.imag * z;
  final w = cxLn((Cx.one + iz) / (Cx.one - iz));
  return Cx(w.im / 2, -w.re / 2);
}

Cx cxAsinh(Cx z) => cxLn(z + cxSqrt(z * z + Cx.one));
Cx cxAcosh(Cx z) => cxLn(z + cxSqrt(z + Cx.one) * cxSqrt(z - Cx.one));
Cx cxAtanh(Cx z) => cxLn((Cx.one + z) / (Cx.one - z)).scale(0.5);

// ---------------------------------------------------------------- قالب‌بندی عدد

double round12(double v) => double.parse(v.toStringAsPrecision(12));

String trimZeros(String s) {
  if (!s.contains('.')) return s;
  var r = s;
  while (r.endsWith('0')) {
    r = r.substring(0, r.length - 1);
  }
  if (r.endsWith('.')) r = r.substring(0, r.length - 1);
  return r;
}

String _sciText(double r) {
  final parts = r.toStringAsExponential(9).split('e');
  final exp = parts[1].startsWith('+') ? parts[1].substring(1) : parts[1];
  return '${trimZeros(parts[0])}e$exp';
}

String _engText(double r) {
  final parts = r.toStringAsExponential(9).split('e');
  final e = int.parse(parts[1]);
  final eng = (e / 3).floor() * 3;
  final shift = e - eng;
  final mant = double.parse(parts[0]) * math.pow(10, shift).toDouble();
  final ms = trimZeros(mant.toStringAsFixed(9));
  return eng == 0 ? ms : '${ms}e$eng';
}

/// mode: 0 خودکار ، 1 علمی (SCI) ، 2 مهندسی (ENG)
String fmtNum(double v, {int mode = 0, bool group = true}) {
  if (v.isNaN || v.isInfinite) return 'خطا';
  final r = round12(v);
  if (r == 0) return '0';
  final a = r.abs();
  if (mode == 1) return _sciText(r);
  if (mode == 2) return _engText(r);
  if (a >= 1e15 || a < 1e-9) return _sciText(r);
  var s = r.toString();
  if (s.contains('e')) s = r.toStringAsFixed(12);
  s = trimZeros(s);
  if (!group) return s;
  final parts = s.split('.');
  parts[0] = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return parts.join('.');
}

/// نمایش عدد مختلط: a + bi یا r∠θ
String fmtCx(Cx z, {int mode = 0, bool polar = false, bool deg = true, bool group = true}) {
  if (!z.isFin) return 'خطا';
  if (z.isReal) return fmtNum(z.re, mode: mode, group: group);
  if (polar) {
    final ang = deg ? z.arg * 180 / math.pi : z.arg;
    return '${fmtNum(z.abs, mode: mode, group: group)}∠${fmtNum(ang, mode: mode, group: group)}${deg ? '°' : ''}';
  }
  final scale = math.max(1.0, z.im.abs());
  final re = z.re.abs() < 1e-12 * scale ? 0.0 : z.re;
  final bi = z.im.abs();
  final imText = (bi - 1).abs() < 1e-12 ? 'i' : '${fmtNum(bi, mode: mode, group: group)}i';
  if (re == 0) return z.im < 0 ? '-$imText' : imText;
  return '${fmtNum(re, mode: mode, group: group)} ${z.im < 0 ? '−' : '+'} $imText';
}

/// برای درج در عبارت (بدون نماد علمی)
String plainNum(double v) {
  final r = round12(v);
  if (r == 0) return '0';
  if (r.abs() >= 1e15 || r.abs() < 1e-9) {
    // نماد توانی قابل‌خواندن برای تحلیل‌گر: 6.62E-34
    final parts = r.toStringAsExponential(11).split('e');
    final ex = parts[1].startsWith('+') ? parts[1].substring(1) : parts[1];
    return '${trimZeros(parts[0])}E$ex';
  }
  final s = r.toString();
  if (!s.contains('e')) return trimZeros(s);
  final a = r.abs();
  if (a >= 1) return r.toStringAsFixed(0);
  final digits = (12 - (math.log(a) / math.ln10).floor() - 1).clamp(1, 20).toInt();
  return trimZeros(r.toStringAsFixed(digits));
}

String plainCx(Cx z) {
  if (z.isReal) return plainNum(z.re);
  final b = plainNum(z.im.abs());
  final sign = z.im < 0 ? '-' : '+';
  final re = plainNum(z.re);
  return '($re$sign${b}i)';
}

/// کسر تقریبی (مخرج تا ۹۹۹۹) یا null
String? toFraction(double v) {
  if (v.isNaN || v.isInfinite) return null;
  final a = v.abs();
  if (a >= 1e9 || a < 1e-6) return null;
  if (a == a.roundToDouble()) return null;
  var h0 = 0;
  var h1 = 1;
  var k0 = 1;
  var k1 = 0;
  var x = a;
  for (var i = 0; i < 30; i++) {
    final ai = x.floor();
    final h2 = ai * h1 + h0;
    final k2 = ai * k1 + k0;
    if (k2 > 9999) return null;
    h0 = h1;
    h1 = h2;
    k0 = k1;
    k1 = k2;
    if (((h1 / k1) - a).abs() < 1e-11 * math.max(1.0, a)) {
      if (k1 == 1) return null;
      return '${v < 0 ? '-' : ''}$h1/$k1';
    }
    final fr = x - ai;
    if (fr < 1e-13) return null;
    x = 1 / fr;
  }
  return null;
}

String normDigits(String s) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var out = s;
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  return out.replaceAll('٫', '.').replaceAll('−', '-');
}

String closeParens(String e) {
  var open = 0;
  for (final c in e.split('')) {
    if (c == '(') open++;
    if (c == ')') open--;
  }
  return open > 0 ? e + (')' * open) : e;
}

// ---------------------------------------------------------------- تحلیل‌گر عبارت

class _Val {
  const _Val(this.v, [this.pct = false]);

  final Cx v;
  final bool pct;
}

class CalcParser {
  CalcParser(this.src, {required this.deg, this.ans = Cx.zero, this.vars = const <String, Cx>{}}) {
    _tokenize();
  }

  final String src;
  final bool deg;
  final Cx ans;

  /// متغیرها (مثل x برای مشتق و انتگرال) — بین فراخوانی‌های parse قابل تغییر است
  final Map<String, Cx> vars;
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
    const ops = '+-×÷^!%()π√,';
    final n = src.length;
    var i = 0;
    while (i < n) {
      final c = src[i];
      if (c == ' ') {
        i++;
        continue;
      }
      if (_isDigit(c) || c == '.') {
        var j = i;
        var dots = 0;
        while (j < n && (_isDigit(src[j]) || src[j] == '.')) {
          if (src[j] == '.') dots++;
          j++;
        }
        if (dots > 1) throw const CalcError(true);
        var tok = src.substring(i, j);
        if (j < n && src[j] == 'E') {
          var k = j + 1;
          var sign = '';
          if (k < n && (src[k] == '+' || src[k] == '-' || src[k] == '−')) {
            sign = src[k] == '+' ? '' : '-';
            k++;
          }
          final s0 = k;
          while (k < n && _isDigit(src[k])) {
            k++;
          }
          if (k > s0) {
            tok = '${tok}e$sign${src.substring(s0, k)}';
            j = k;
          }
        }
        _t.add(tok);
        i = j;
        continue;
      }
      if (_isLetter(c)) {
        var j = i;
        while (j < n && _isLetter(src[j])) {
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
        throw const CalcError(true);
      }
      i++;
    }
  }

  String? get _peek => _i < _t.length ? _t[_i] : null;

  String? _next() => _i < _t.length ? _t[_i++] : null;

  Cx parse() {
    _i = 0;
    if (_t.isEmpty) throw const CalcError(true);
    final r = _expr();
    if (_i != _t.length) throw const CalcError(true);
    if (!r.v.isFin) throw const CalcError(false);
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
        l = _Val(p == '÷' ? l.v / r.v : l.v * r.v);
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
      return _Val(cxPow(base.v, ex.v));
    }
    return base;
  }

  _Val _postfix() {
    var v = _primary();
    while (_peek == '!' || _peek == '%') {
      if (_next() == '!') {
        v = _Val(Cx(_fact(v.v)));
      } else {
        v = _Val(v.v.scale(0.01), true);
      }
    }
    return v;
  }

  double _fact(Cx c) {
    if (!c.isReal) throw const CalcError(false);
    final x = c.re;
    if (x < 0 || x != x.roundToDouble() || x > 170) {
      throw const CalcError(false);
    }
    var r = 1.0;
    final n = x.toInt();
    for (var k = 2; k <= n; k++) {
      r *= k;
    }
    return r;
  }

  Cx _arg() {
    if (_peek == '(') {
      _i++;
      final v = _expr();
      if (_peek == ')') {
        _i++;
      } else {
        throw const CalcError(true);
      }
      return v.v;
    }
    return _postfix().v;
  }

  static const Set<String> _funcs = <String>{
    'sin', 'cos', 'tan', 'asin', 'acos', 'atan', //
    'sinh', 'cosh', 'tanh', 'asinh', 'acosh', 'atanh', //
    'ln', 'log', 'sqrt', 'cbrt', 'abs', 'exp', //
    're', 'im', 'arg', 'conj', 'floor', 'ceil', 'round',
  };

  static const Set<String> _multi = <String>{
    'ncr', 'npr', 'gcd', 'lcm', 'mod', 'atan2', 'logb',
  };

  _Val _primary() {
    final t = _next();
    if (t == null) throw const CalcError(true);
    if (_isNum(t)) {
      var s = t;
      if (s.startsWith('.')) s = '0$s';
      s = s.replaceFirst('.e', '.0e');
      if (s.endsWith('.')) s = '${s}0';
      final d = double.tryParse(s);
      if (d == null) throw const CalcError(true);
      return _Val(Cx(d));
    }
    if (t == '(') {
      final v = _expr();
      if (_peek == ')') {
        _i++;
      } else {
        throw const CalcError(true);
      }
      return _Val(v.v);
    }
    if (t == 'π' || t == 'pi') return const _Val(Cx(math.pi));
    if (t == 'e') return const _Val(Cx(math.e));
    if (t == 'i' || t == 'j') return const _Val(Cx.imag);
    if (t == 'ans') return _Val(ans);
    final vv = vars[t];
    if (vv != null) return _Val(vv);
    if (t == '√') return _Val(_apply('sqrt', _arg()));
    if (_funcs.contains(t)) return _Val(_apply(t, _arg()));
    if (_multi.contains(t)) return _Val(_call(t));
    throw const CalcError(true);
  }

  Cx _call(String name) {
    if (_peek != '(') throw const CalcError(true);
    _i++;
    final args = <Cx>[_expr().v];
    while (_peek == ',') {
      _i++;
      args.add(_expr().v);
    }
    if (_peek == ')') {
      _i++;
    } else {
      throw const CalcError(true);
    }
    return _apply2(name, args);
  }

  static double _tiny(double v) => v.abs() < 1e-12 ? 0.0 : v;

  double _d2r(double v) => deg ? v * math.pi / 180 : v;
  double _r2d(double v) => deg ? v * 180 / math.pi : v;

  Cx _apply(String n, Cx z) {
    final real = z.isReal;
    final x = z.re;
    switch (n) {
      case 'sin':
        return real ? Cx(_tiny(math.sin(_d2r(x)))) : cxSin(z);
      case 'cos':
        return real ? Cx(_tiny(math.cos(_d2r(x)))) : cxCos(z);
      case 'tan':
        if (real) {
          final d = deg ? x : x * 180 / math.pi;
          final k = (d - 90) / 180;
          if ((k - k.roundToDouble()).abs() < 1e-12) {
            throw const CalcError(false);
          }
          return Cx(_tiny(math.tan(_d2r(x))));
        }
        return cxTan(z);
      case 'asin':
        if (real && x >= -1 && x <= 1) return Cx(_r2d(math.asin(x)));
        return cxAsin(z);
      case 'acos':
        if (real && x >= -1 && x <= 1) return Cx(_r2d(math.acos(x)));
        return cxAcos(z);
      case 'atan':
        if (real) return Cx(_r2d(math.atan(x)));
        return cxAtan(z);
      case 'sinh':
        return real ? Cx(_sinh(x)) : cxSinh(z);
      case 'cosh':
        return real ? Cx(_cosh(x)) : cxCosh(z);
      case 'tanh':
        if (real) {
          if (x > 20) return const Cx(1.0);
          if (x < -20) return const Cx(-1.0);
          return Cx(_sinh(x) / _cosh(x));
        }
        return cxTanh(z);
      case 'asinh':
        return cxAsinh(z);
      case 'acosh':
        return cxAcosh(z);
      case 'atanh':
        return cxAtanh(z);
      case 'ln':
        if (real && x > 0) return Cx(math.log(x));
        return cxLn(z);
      case 'log':
        if (real && x > 0) return Cx(math.log(x) / math.ln10);
        return cxLn(z).scale(1 / math.ln10);
      case 'sqrt':
        return cxSqrt(z);
      case 'cbrt':
        if (real) {
          final r = math.pow(x.abs(), 1 / 3).toDouble();
          final rr = r.roundToDouble();
          final fixed = (rr * rr * rr - x.abs()).abs() < 1e-9 ? rr : r;
          return Cx(x < 0 ? -fixed : fixed);
        }
        return cxExp(cxLn(z).scale(1 / 3));
      case 'abs':
        return Cx(z.abs);
      case 're':
        return Cx(z.re);
      case 'im':
        return Cx(z.im);
      case 'arg':
        if (z.re == 0 && z.im == 0) throw const CalcError(false);
        return Cx(deg ? z.arg * 180 / math.pi : z.arg);
      case 'conj':
        return z.conj;
      case 'exp':
        if (real) {
          final e = math.exp(x);
          if (e.isInfinite) throw const CalcError(false);
          return Cx(e);
        }
        return cxExp(z);
      case 'floor':
        if (!real) throw const CalcError(false);
        return Cx(x.floorToDouble());
      case 'ceil':
        if (!real) throw const CalcError(false);
        return Cx(x.ceilToDouble());
      case 'round':
        if (!real) throw const CalcError(false);
        return Cx(x.roundToDouble());
    }
    throw const CalcError(true);
  }

  double _int(Cx c) {
    if (!c.isReal) throw const CalcError(false);
    final x = c.re;
    if (x != x.roundToDouble() || x.abs() > 9e15) throw const CalcError(false);
    return x;
  }

  Cx _apply2(String n, List<Cx> a) {
    if (a.length != 2) throw const CalcError(true);
    switch (n) {
      case 'ncr':
      case 'npr':
        final nn = _int(a[0]);
        final kk = _int(a[1]);
        if (nn < 0 || kk < 0 || kk > nn || nn > 100000) {
          throw const CalcError(false);
        }
        if (n == 'npr') {
          var r = 1.0;
          for (var k = 0; k < kk; k++) {
            r *= nn - k;
          }
          return Cx(r);
        }
        final m = math.min(kk, nn - kk);
        var r = 1.0;
        for (var k = 1; k <= m; k++) {
          r = r * (nn - m + k) / k;
        }
        return Cx(r.roundToDouble());
      case 'gcd':
      case 'lcm':
        var x = _int(a[0]).abs().toInt();
        var y = _int(a[1]).abs().toInt();
        final x0 = x;
        final y0 = y;
        while (y != 0) {
          final t = x % y;
          x = y;
          y = t;
        }
        if (n == 'gcd') return Cx(x.toDouble());
        if (x == 0) return Cx.zero;
        return Cx((x0 ~/ x * y0).toDouble());
      case 'mod':
        if (!a[0].isReal || !a[1].isReal) throw const CalcError(false);
        final b = a[1].re;
        if (b == 0) throw const CalcError(false);
        return Cx(a[0].re - b * (a[0].re / b).floorToDouble());
      case 'atan2':
        if (!a[0].isReal || !a[1].isReal) throw const CalcError(false);
        return Cx(_r2d(math.atan2(a[0].re, a[1].re)));
      case 'logb':
        if (!a[0].isReal || !a[1].isReal) throw const CalcError(false);
        if (a[0].re <= 0 || a[1].re <= 0 || a[1].re == 1) {
          throw const CalcError(false);
        }
        return Cx(math.log(a[0].re) / math.log(a[1].re));
    }
    throw const CalcError(true);
  }
}

/// محاسبهٔ عبارتی که باید عدد حقیقی بدهد (برای فیلدهای پنل‌ها)؛ در خطا null
double? evalRealExpr(String text, {bool deg = false}) {
  final t = normDigits(text).trim();
  if (t.isEmpty) return null;
  try {
    final r = CalcParser(closeParens(t), deg: deg).parse();
    if (!r.isReal) return null;
    return r.re;
  } on CalcError {
    return null;
  }
}

// ---------------------------------------------------------------- مشتق و انتگرال عددی

/// مشتق اول با برون‌یابی ریچاردسون (روش Ridders)
double numDerivative(double Function(double) f, double x) {
  var h = math.min(0.5, x.abs() >= 0.01 ? 0.1 * x.abs() : 0.001);
  for (var t = 0; t < 8; t++) {
    if (f(x + h).isFinite && f(x - h).isFinite) break;
    h /= 10;
  }
  const n = 10;
  const con = 1.4;
  const con2 = con * con;
  final a = List<List<double>>.generate(n, (_) => List<double>.filled(n, 0.0));
  a[0][0] = (f(x + h) - f(x - h)) / (2 * h);
  var best = a[0][0];
  var err = double.infinity;
  for (var i = 1; i < n; i++) {
    h /= con;
    a[0][i] = (f(x + h) - f(x - h)) / (2 * h);
    var fac = con2;
    for (var j = 1; j <= i; j++) {
      a[j][i] = (a[j - 1][i] * fac - a[j - 1][i - 1]) / (fac - 1);
      fac *= con2;
      final e = math.max((a[j][i] - a[j - 1][i]).abs(), (a[j][i] - a[j - 1][i - 1]).abs());
      if (e <= err) {
        err = e;
        best = a[j][i];
      }
    }
    if ((a[i][i] - a[i - 1][i - 1]).abs() >= 2 * err) break;
  }
  if (best.isNaN || best.isInfinite) throw const CalcError(false);
  return best;
}

class _Integrator {
  _Integrator(this.f);

  final double Function(double) f;
  int evals = 0;

  double _f(double x) {
    evals++;
    if (evals > 600000) throw const CalcError(false);
    final v = f(x);
    if (v.isNaN || v.isInfinite) throw const CalcError(false);
    return v;
  }

  double _simpson(double fa, double fm, double fb, double h) => h / 6 * (fa + 4 * fm + fb);

  double _adapt(double a, double b, double fa, double fm, double fb, double whole, double eps, int depth) {
    final m = (a + b) / 2;
    final lm = (a + m) / 2;
    final rm = (m + b) / 2;
    final flm = _f(lm);
    final frm = _f(rm);
    final left = _simpson(fa, flm, fm, m - a);
    final right = _simpson(fm, frm, fb, b - m);
    final delta = left + right - whole;
    if (depth <= 0 || delta.abs() <= 15 * eps) {
      return left + right + delta / 15;
    }
    return _adapt(a, m, fa, flm, fm, left, eps / 2, depth - 1) + _adapt(m, b, fm, frm, fb, right, eps / 2, depth - 1);
  }

  double run(double a, double b) {
    const panels = 16;
    final w = (b - a) / panels;
    var total = 0.0;
    for (var k = 0; k < panels; k++) {
      final lo = a + w * k;
      final hi = k == panels - 1 ? b : lo + w;
      final fa = _f(lo);
      final fb = _f(hi);
      final fm = _f((lo + hi) / 2);
      total += _adapt(lo, hi, fa, fm, fb, _simpson(fa, fm, fb, hi - lo), 1e-11 / panels, 22);
    }
    return total;
  }
}

double numIntegrate(double Function(double) f, double a, double b) {
  if (a == b) return 0.0;
  var lo = a;
  var hi = b;
  var sign = 1.0;
  if (lo > hi) {
    final t = lo;
    lo = hi;
    hi = t;
    sign = -1.0;
  }
  return sign * _Integrator(f).run(lo, hi);
}

// ---------------------------------------------------------------- معادلات

/// ضرایب از بالاترین توان؛ ریشه‌های حقیقی و مختلط
List<Cx> polyRoots(List<double> coeffs) {
  final c = List<double>.from(coeffs);
  while (c.isNotEmpty && c.first == 0) {
    c.removeAt(0);
  }
  if (c.length < 2) throw const CalcError(true);
  var zeros = 0;
  while (c.length > 1 && c.last == 0) {
    c.removeLast();
    zeros++;
  }
  final out = <Cx>[];
  for (var k = 0; k < zeros; k++) {
    out.add(Cx.zero);
  }
  final n = c.length - 1;
  if (n == 1) {
    out.add(Cx(-c[1] / c[0]));
  } else if (n == 2) {
    final a = c[0];
    final b = c[1];
    final cc = c[2];
    final disc = b * b - 4 * a * cc;
    if (disc >= 0) {
      final sq = math.sqrt(disc);
      final q = -0.5 * (b + (b >= 0 ? sq : -sq));
      out.add(Cx(q / a));
      out.add(Cx(q == 0 ? 0.0 : cc / q));
    } else {
      final re = -b / (2 * a);
      final im = (math.sqrt(-disc) / (2 * a)).abs();
      out.add(Cx(re, im));
      out.add(Cx(re, -im));
    }
  } else if (n >= 3) {
    final a = c.map((v) => v / c[0]).toList();
    var radius = 0.0;
    for (var k = 1; k <= n; k++) {
      radius = math.max(radius, math.pow(a[k].abs(), 1.0 / k).toDouble());
    }
    if (radius == 0) radius = 1;
    final z = List<Cx>.generate(n, (k) {
      final ang = 2 * math.pi * k / n + 0.4;
      return Cx(radius * math.cos(ang), radius * math.sin(ang));
    });
    for (var iter = 0; iter < 3000; iter++) {
      var maxd = 0.0;
      for (var k = 0; k < n; k++) {
        var p = Cx.one;
        for (var j = 1; j <= n; j++) {
          p = p * z[k] + Cx(a[j]);
        }
        var den = Cx.one;
        for (var j = 0; j < n; j++) {
          if (j != k) den = den * (z[k] - z[j]);
        }
        if (den.abs == 0) {
          z[k] = z[k] + const Cx(1e-6, 1e-6);
          maxd = 1.0;
          continue;
        }
        final d = p / den;
        z[k] = z[k] - d;
        maxd = math.max(maxd, d.abs);
      }
      if (maxd < 1e-13 * (1 + radius)) break;
    }
    // ریشه‌های چندگانه: میانگین خوشه‌های بسیار نزدیک (دقت روش در ریشهٔ چندگانه کم است)
    final used = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      if (used[i]) continue;
      used[i] = true;
      var sum = z[i];
      var cnt = 1;
      for (var j = i + 1; j < n; j++) {
        if (!used[j] && (z[j] - z[i]).abs < 2e-5 * math.max(1.0, z[i].abs)) {
          sum = sum + z[j];
          cnt++;
          used[j] = true;
        }
      }
      final mean = sum.scale(1.0 / cnt);
      final scale = math.max(1.0, mean.re.abs());
      final cleaned = mean.im.abs() < 1e-9 * scale ? Cx(mean.re) : mean;
      for (var k = 0; k < cnt; k++) {
        out.add(cleaned);
      }
    }
  }
  out.sort((p, q) {
    final pr = p.isReal ? 0 : 1;
    final qr = q.isReal ? 0 : 1;
    if (pr != qr) return pr - qr;
    final d = p.re.compareTo(q.re);
    if (d != 0) return d;
    return q.im.compareTo(p.im);
  });
  return out;
}

/// ماتریس افزوده n×(n+1)؛ اگر جواب یکتا نباشد null
List<double>? solveLinear(List<List<double>> aug) {
  final n = aug.length;
  final m = aug.map((r) => List<double>.from(r)).toList();
  var scale = 0.0;
  for (final r in m) {
    for (final v in r) {
      scale = math.max(scale, v.abs());
    }
  }
  if (scale == 0) return null;
  for (var col = 0; col < n; col++) {
    var piv = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[piv][col].abs()) piv = r;
    }
    if (m[piv][col].abs() < 1e-12 * scale) return null;
    final t = m[col];
    m[col] = m[piv];
    m[piv] = t;
    for (var r = col + 1; r < n; r++) {
      final f = m[r][col] / m[col][col];
      for (var k = col; k <= n; k++) {
        m[r][k] -= f * m[col][k];
      }
    }
  }
  final x = List<double>.filled(n, 0.0);
  for (var r = n - 1; r >= 0; r--) {
    var s = m[r][n];
    for (var k = r + 1; k < n; k++) {
      s -= m[r][k] * x[k];
    }
    x[r] = s / m[r][r];
  }
  return x;
}

// ---------------------------------------------------------------- ماتریس و بردار

typedef Mat = List<List<double>>;

Mat matZeros(int r, int c) => List<List<double>>.generate(r, (_) => List<double>.filled(c, 0.0));

Mat matCopy(Mat a) => a.map((r) => List<double>.from(r)).toList();

Mat matAdd(Mat a, Mat b, {double sign = 1.0}) {
  if (a.length != b.length || a[0].length != b[0].length) throw const CalcError(false);
  final r = matZeros(a.length, a[0].length);
  for (var i = 0; i < a.length; i++) {
    for (var j = 0; j < a[0].length; j++) {
      r[i][j] = a[i][j] + sign * b[i][j];
    }
  }
  return r;
}

Mat matMul(Mat a, Mat b) {
  if (a[0].length != b.length) throw const CalcError(false);
  final r = matZeros(a.length, b[0].length);
  for (var i = 0; i < a.length; i++) {
    for (var j = 0; j < b[0].length; j++) {
      var s = 0.0;
      for (var k = 0; k < b.length; k++) {
        s += a[i][k] * b[k][j];
      }
      r[i][j] = s;
    }
  }
  return r;
}

Mat matScale(Mat a, double k) => a.map((r) => r.map((v) => v * k).toList()).toList();

Mat matTranspose(Mat a) {
  final r = matZeros(a[0].length, a.length);
  for (var i = 0; i < a.length; i++) {
    for (var j = 0; j < a[0].length; j++) {
      r[j][i] = a[i][j];
    }
  }
  return r;
}

double matTrace(Mat a) {
  if (a.length != a[0].length) throw const CalcError(false);
  var s = 0.0;
  for (var i = 0; i < a.length; i++) {
    s += a[i][i];
  }
  return s;
}

double matDet(Mat a) {
  final n = a.length;
  if (n != a[0].length) throw const CalcError(false);
  final m = matCopy(a);
  var det = 1.0;
  for (var col = 0; col < n; col++) {
    var piv = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[piv][col].abs()) piv = r;
    }
    if (m[piv][col] == 0) return 0.0;
    if (piv != col) {
      final t = m[col];
      m[col] = m[piv];
      m[piv] = t;
      det = -det;
    }
    det *= m[col][col];
    for (var r = col + 1; r < n; r++) {
      final f = m[r][col] / m[col][col];
      for (var k = col; k < n; k++) {
        m[r][k] -= f * m[col][k];
      }
    }
  }
  return det;
}

/// وارون ماتریس؛ اگر وارون‌ناپذیر باشد null
Mat? matInverse(Mat a) {
  final n = a.length;
  if (n != a[0].length) throw const CalcError(false);
  var scale = 0.0;
  for (final r in a) {
    for (final v in r) {
      scale = math.max(scale, v.abs());
    }
  }
  if (scale == 0) return null;
  final m = List<List<double>>.generate(n, (i) {
    final row = List<double>.filled(2 * n, 0.0);
    for (var j = 0; j < n; j++) {
      row[j] = a[i][j];
    }
    row[n + i] = 1.0;
    return row;
  });
  for (var col = 0; col < n; col++) {
    var piv = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[piv][col].abs()) piv = r;
    }
    if (m[piv][col].abs() < 1e-12 * scale) return null;
    final t = m[col];
    m[col] = m[piv];
    m[piv] = t;
    final d = m[col][col];
    for (var k = 0; k < 2 * n; k++) {
      m[col][k] /= d;
    }
    for (var r = 0; r < n; r++) {
      if (r == col) continue;
      final f = m[r][col];
      if (f == 0) continue;
      for (var k = 0; k < 2 * n; k++) {
        m[r][k] -= f * m[col][k];
      }
    }
  }
  return List<List<double>>.generate(n, (i) => m[i].sublist(n));
}

int matRank(Mat a) {
  final m = matCopy(a);
  final rows = m.length;
  final cols = m[0].length;
  var scale = 0.0;
  for (final r in m) {
    for (final v in r) {
      scale = math.max(scale, v.abs());
    }
  }
  if (scale == 0) return 0;
  var rank = 0;
  for (var col = 0; col < cols && rank < rows; col++) {
    var piv = rank;
    for (var r = rank + 1; r < rows; r++) {
      if (m[r][col].abs() > m[piv][col].abs()) piv = r;
    }
    if (m[piv][col].abs() < 1e-10 * scale) continue;
    final t = m[rank];
    m[rank] = m[piv];
    m[piv] = t;
    for (var r = rank + 1; r < rows; r++) {
      final f = m[r][col] / m[rank][col];
      for (var k = col; k < cols; k++) {
        m[r][k] -= f * m[rank][k];
      }
    }
    rank++;
  }
  return rank;
}

double vecDot(List<double> a, List<double> b) {
  var s = 0.0;
  for (var i = 0; i < a.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

List<double> vecCross(List<double> a, List<double> b) => <double>[
      a[1] * b[2] - a[2] * b[1],
      a[2] * b[0] - a[0] * b[2],
      a[0] * b[1] - a[1] * b[0],
    ];

double vecNorm(List<double> a) => math.sqrt(vecDot(a, a));

// ---------------------------------------------------------------- مبناها و عملیات بیتی

int wrapBits(int v, int bits) => BigInt.from(v).toSigned(bits).toInt();

/// نمایش در مبنا؛ اعداد منفی به‌صورت مکمل ۲ با عرض bits
String toBase(int v, int base, int bits) {
  if (v >= 0) return v.toRadixString(base).toUpperCase();
  return BigInt.from(v).toUnsigned(bits).toRadixString(base).toUpperCase();
}

int? parseInBase(String s, int base, int bits) {
  final t = s.trim().replaceAll(' ', '');
  if (t.isEmpty) return null;
  final b = BigInt.tryParse(t, radix: base);
  if (b == null) return null;
  if (base == 10) {
    final lim = BigInt.one << (bits - 1);
    if (b >= lim || b < -lim) return null;
    return b.toInt();
  }
  // مقدار بدون علامت هم پذیرفته می‌شود (مثلاً FF در ۸ بیت = −۱)
  final signed = b.toSigned(bits);
  if (b.abs() >= (BigInt.one << bits)) return null;
  return signed.toInt();
}

// ---------------------------------------------------------------- آمار

class StatItem {
  const StatItem(this.label, this.value);

  final String label;
  final double value;
}

List<double>? parseNumberList(String s) {
  final t = normDigits(s).replaceAll('،', ' ').replaceAll('٬', ' ');
  final parts = t.split(RegExp(r'[\s,;]+')).where((e) => e.isNotEmpty).toList();
  final out = <double>[];
  for (final p in parts) {
    final v = double.tryParse(p);
    if (v == null || v.isNaN || v.isInfinite) return null;
    out.add(v);
  }
  return out;
}

double _median(List<double> a) {
  final m = a.length;
  return m.isOdd ? a[m ~/ 2] : (a[m ~/ 2 - 1] + a[m ~/ 2]) / 2;
}

List<StatItem> describeData(List<double> d) {
  final n = d.length;
  if (n == 0) throw const CalcError(true);
  final s = List<double>.from(d)..sort();
  var sum = 0.0;
  var sum2 = 0.0;
  for (final v in d) {
    sum += v;
    sum2 += v * v;
  }
  final mean = sum / n;
  var ss = 0.0;
  for (final v in d) {
    ss += (v - mean) * (v - mean);
  }
  final varP = ss / n;
  final varS = n > 1 ? ss / (n - 1) : double.nan;
  final lower = s.sublist(0, n ~/ 2);
  final upper = s.sublist(n.isOdd ? n ~/ 2 + 1 : n ~/ 2);
  final q1 = lower.isEmpty ? s.first : _median(lower);
  final q3 = upper.isEmpty ? s.last : _median(upper);
  final counts = <double, int>{};
  for (final v in d) {
    counts[v] = (counts[v] ?? 0) + 1;
  }
  var bestC = 0;
  var mode = double.nan;
  for (final k in (counts.keys.toList()..sort())) {
    final c = counts[k] ?? 0;
    if (c > bestC) {
      bestC = c;
      mode = k;
    }
  }
  if (bestC < 2) mode = double.nan;
  return <StatItem>[
    StatItem('تعداد (n)', n.toDouble()),
    StatItem('مجموع (Σx)', sum),
    StatItem('مجموع مربعات (Σx²)', sum2),
    StatItem('میانگین (x̄)', mean),
    StatItem('میانه', _median(s)),
    StatItem('نما', mode),
    StatItem('کمینه', s.first),
    StatItem('بیشینه', s.last),
    StatItem('دامنه', s.last - s.first),
    StatItem('چارک اول (Q1)', q1),
    StatItem('چارک سوم (Q3)', q3),
    StatItem('دامنه میان‌چارکی', q3 - q1),
    StatItem('واریانس جامعه (σ²)', varP),
    StatItem('انحراف معیار جامعه (σ)', math.sqrt(varP)),
    StatItem('واریانس نمونه (s²)', varS),
    StatItem('انحراف معیار نمونه (s)', math.sqrt(varS)),
    StatItem('خطای معیار میانگین', math.sqrt(varS) / math.sqrt(n)),
  ];
}

class RegResult {
  const RegResult(this.formula, this.coef, this.r, this.r2, this.predict);

  final String formula;
  final List<double> coef;
  final double r;
  final double r2;
  final double Function(double) predict;
}

/// model: 0 خطی ، 1 درجه ۲ ، 2 نمایی a·e^(bx) ، 3 توانی a·x^b ، 4 لگاریتمی a+b·ln x
RegResult regress(List<double> x, List<double> y, int model) {
  final n = x.length;
  if (n != y.length || n < 2) throw const CalcError(true);
  if (model == 1) {
    if (n < 3) throw const CalcError(true);
    final sx = List<double>.filled(5, 0.0);
    for (final v in x) {
      var p = 1.0;
      for (var k = 0; k < 5; k++) {
        sx[k] += p;
        p *= v;
      }
    }
    var sy = 0.0;
    var sxy = 0.0;
    var sx2y = 0.0;
    for (var i = 0; i < n; i++) {
      sy += y[i];
      sxy += x[i] * y[i];
      sx2y += x[i] * x[i] * y[i];
    }
    final sol = solveLinear(<List<double>>[
      <double>[sx[0], sx[1], sx[2], sy],
      <double>[sx[1], sx[2], sx[3], sxy],
      <double>[sx[2], sx[3], sx[4], sx2y],
    ]);
    if (sol == null) throw const CalcError(false);
    final a = sol[0];
    final b = sol[1];
    final c = sol[2];
    double pred(double t) => a + b * t + c * t * t;
    final r2 = _r2(y, x.map(pred).toList());
    return RegResult(
      'y = ${fmtNum(a)} + ${fmtNum(b)}x + ${fmtNum(c)}x²',
      <double>[a, b, c],
      math.sqrt(r2),
      r2,
      pred,
    );
  }
  final xs = <double>[];
  final ys = <double>[];
  for (var i = 0; i < n; i++) {
    var xv = x[i];
    var yv = y[i];
    if (model == 2 || model == 3) {
      if (yv <= 0) throw const CalcError(false);
      yv = math.log(yv);
    }
    if (model == 3 || model == 4) {
      if (xv <= 0) throw const CalcError(false);
      xv = math.log(xv);
    }
    xs.add(xv);
    ys.add(yv);
  }
  var mx = 0.0;
  var my = 0.0;
  for (var i = 0; i < n; i++) {
    mx += xs[i];
    my += ys[i];
  }
  mx /= n;
  my /= n;
  var sxx = 0.0;
  var syy = 0.0;
  var sxy = 0.0;
  for (var i = 0; i < n; i++) {
    sxx += (xs[i] - mx) * (xs[i] - mx);
    syy += (ys[i] - my) * (ys[i] - my);
    sxy += (xs[i] - mx) * (ys[i] - my);
  }
  if (sxx == 0) throw const CalcError(false);
  final b = sxy / sxx;
  final a0 = my - b * mx;
  final r = syy == 0 ? 1.0 : sxy / math.sqrt(sxx * syy);
  double Function(double) pred;
  String formula;
  double a = a0;
  if (model == 0) {
    pred = (double t) => a0 + b * t;
    formula = 'y = ${fmtNum(a0)} + ${fmtNum(b)}x';
  } else if (model == 2) {
    a = math.exp(a0);
    pred = (double t) => a * math.exp(b * t);
    formula = 'y = ${fmtNum(a)}·e^(${fmtNum(b)}x)';
  } else if (model == 3) {
    a = math.exp(a0);
    pred = (double t) => a * math.pow(t, b).toDouble();
    formula = 'y = ${fmtNum(a)}·x^${fmtNum(b)}';
  } else {
    pred = (double t) => a0 + b * math.log(t);
    formula = 'y = ${fmtNum(a0)} + ${fmtNum(b)}·ln x';
  }
  final r2 = _r2(y, x.map(pred).toList());
  return RegResult(formula, <double>[a, b], r, r2, pred);
}

double _r2(List<double> y, List<double> yh) {
  var m = 0.0;
  for (final v in y) {
    m += v;
  }
  m /= y.length;
  var res = 0.0;
  var tot = 0.0;
  for (var i = 0; i < y.length; i++) {
    res += (y[i] - yh[i]) * (y[i] - yh[i]);
    tot += (y[i] - m) * (y[i] - m);
  }
  return tot == 0 ? 1.0 : 1 - res / tot;
}

// ---------------------------------------------------------------- توزیع‌ها

const List<double> _lanczos = <double>[
  0.99999999999980993,
  676.5203681218851,
  -1259.1392167224028,
  771.32342877765313,
  -176.61502916214059,
  12.507343278686905,
  -0.13857109526572012,
  9.9843695780195716e-6,
  1.5056327351493116e-7,
];

double lgamma(double x) {
  if (x < 0.5) {
    return math.log(math.pi / math.sin(math.pi * x).abs()) - lgamma(1 - x);
  }
  final y = x - 1;
  var a = _lanczos[0];
  final t = y + 7.5;
  for (var i = 1; i < 9; i++) {
    a += _lanczos[i] / (y + i);
  }
  return 0.5 * math.log(2 * math.pi) + (y + 0.5) * math.log(t) - t + math.log(a);
}

double _erfcPos(double x) {
  var t = x;
  for (var k = 60; k >= 1; k--) {
    t = x + (k / 2) / t;
  }
  return math.exp(-x * x) / (math.sqrt(math.pi) * t);
}

double erf(double x) {
  final ax = x.abs();
  double r;
  if (ax >= 3) {
    r = 1 - _erfcPos(ax);
  } else {
    var sum = ax;
    var term = ax;
    final x2 = ax * ax;
    for (var n = 1; n < 200; n++) {
      term *= -x2 / n;
      final add = term / (2 * n + 1);
      sum += add;
      if (add.abs() < 1e-17 * sum.abs()) break;
    }
    r = 2 / math.sqrt(math.pi) * sum;
  }
  return x < 0 ? -r : r;
}

double erfc(double x) {
  if (x >= 3) return _erfcPos(x);
  if (x <= -3) return 2 - _erfcPos(-x);
  return 1 - erf(x);
}

double normalPdf(double x, double mu, double sigma) {
  final z = (x - mu) / sigma;
  return math.exp(-0.5 * z * z) / (sigma * math.sqrt(2 * math.pi));
}

double normalCdf(double x, double mu, double sigma) => 0.5 * erfc(-(x - mu) / (sigma * math.sqrt2));

double binomPmf(int n, double p, int k) {
  if (k < 0 || k > n) return 0.0;
  if (p <= 0) return k == 0 ? 1.0 : 0.0;
  if (p >= 1) return k == n ? 1.0 : 0.0;
  final lc = lgamma(n + 1.0) - lgamma(k + 1.0) - lgamma(n - k + 1.0);
  return math.exp(lc + k * math.log(p) + (n - k) * math.log(1 - p));
}

double binomCdf(int n, double p, int k) {
  if (k < 0) return 0.0;
  if (k >= n) return 1.0;
  var s = 0.0;
  for (var i = 0; i <= k; i++) {
    s += binomPmf(n, p, i);
  }
  return math.min(1.0, s);
}

double poissonPmf(double lambda, int k) {
  if (k < 0) return 0.0;
  if (lambda <= 0) return k == 0 ? 1.0 : 0.0;
  return math.exp(-lambda + k * math.log(lambda) - lgamma(k + 1.0));
}

double poissonCdf(double lambda, int k) {
  if (k < 0) return 0.0;
  var s = 0.0;
  for (var i = 0; i <= k; i++) {
    s += poissonPmf(lambda, i);
  }
  return math.min(1.0, s);
}
