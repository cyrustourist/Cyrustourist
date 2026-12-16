import 'dart:math' as math;

/// اندیکاتورها: میانگین متحرک، RSI و MACD (محاسبه روی گوشی، بدون کتابخانه‌ی اضافه).
List<double?> sma(List<double> v, int n) {
  final out = List<double?>.filled(v.length, null);
  double sum = 0;
  for (var i = 0; i < v.length; i++) {
    sum += v[i];
    if (i >= n) sum -= v[i - n];
    if (i >= n - 1) out[i] = sum / n;
  }
  return out;
}

List<double> ema(List<double> v, int n) {
  final out = <double>[];
  final k = 2 / (n + 1);
  for (var i = 0; i < v.length; i++) {
    out.add(i == 0 ? v[0] : v[i] * k + out[i - 1] * (1 - k));
  }
  return out;
}

List<double?> rsi(List<double> c, [int n = 14]) {
  final out = List<double?>.filled(c.length, null);
  if (c.length <= n) return out;
  double gain = 0, loss = 0;
  for (var i = 1; i <= n; i++) {
    final d = c[i] - c[i - 1];
    if (d >= 0) {
      gain += d;
    } else {
      loss -= d;
    }
  }
  gain /= n;
  loss /= n;
  out[n] = loss == 0 ? 100 : 100 - 100 / (1 + gain / loss);
  for (var i = n + 1; i < c.length; i++) {
    final d = c[i] - c[i - 1];
    gain = (gain * (n - 1) + (d > 0 ? d : 0)) / n;
    loss = (loss * (n - 1) + (d < 0 ? -d : 0)) / n;
    out[i] = loss == 0 ? 100 : 100 - 100 / (1 + gain / loss);
  }
  return out;
}

class MacdResult {
  MacdResult(this.macd, this.signal, this.hist);
  final List<double> macd, signal, hist;
}

MacdResult macd(List<double> c) {
  if (c.isEmpty) return MacdResult(<double>[], <double>[], <double>[]);
  final fast = ema(c, 12);
  final slow = ema(c, 26);
  final m = <double>[for (var i = 0; i < c.length; i++) fast[i] - slow[i]];
  final s = ema(m, 9);
  final h = <double>[for (var i = 0; i < c.length; i++) m[i] - s[i]];
  return MacdResult(m, s, h);
}

class BollResult {
  BollResult(this.up, this.mid, this.lo);
  final List<double?> up, mid, lo;
}

/// باند بولینگر: میانگین ساده‌ی n کندل ± k برابر انحراف معیار
BollResult bollinger(List<double> c, [int n = 20, double k = 2]) {
  final up = List<double?>.filled(c.length, null);
  final mid = List<double?>.filled(c.length, null);
  final lo = List<double?>.filled(c.length, null);
  for (var i = n - 1; i < c.length; i++) {
    var sum = 0.0;
    for (var j = i - n + 1; j <= i; j++) {
      sum += c[j];
    }
    final m = sum / n;
    var v = 0.0;
    for (var j = i - n + 1; j <= i; j++) {
      v += (c[j] - m) * (c[j] - m);
    }
    final sd = math.sqrt(v / n);
    mid[i] = m;
    up[i] = m + k * sd;
    lo[i] = m - k * sd;
  }
  return BollResult(up, mid, lo);
}

/// EMA با نادیده گرفتن n-1 مقدار اول (که هنوز پایدار نیستند)
List<double?> emaLine(List<double> c, int n) {
  final e = ema(c, n);
  return <double?>[for (var i = 0; i < e.length; i++) i < n - 1 ? null : e[i]];
}
